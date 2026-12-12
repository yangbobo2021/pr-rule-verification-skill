#!/usr/bin/env python3
"""Check a bounded TLA+ model and its non-vacuity probes. Python 3.10+."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time

STATS = re.compile(r'^([\d,]+) states? generated, ([\d,]+) distinct states? found, ([\d,]+) states? left on queue\.$', re.M)
DEPTH = re.compile(r'^The depth of the complete state graph search is ([\d,]+)\.$', re.M)
FAILED = re.compile(r'^Error: Invariant (\w+) is violated(?:\.| by the initial state:)', re.M)
EXPECTED_CONFIG = ['INIT', 'Init', 'NEXT', 'Next', 'INVARIANT', 'TypeOK']


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def write(path, obj):
    path.write_text(json.dumps(obj, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')


def read_checks(model):
    cfg = (model / 'Model.cfg').read_text(encoding='utf-8')
    if cfg.split() != EXPECTED_CONFIG:
        raise ValueError('Expected INIT Init, NEXT Next, INVARIANT TypeOK in Model.cfg')
    rows = json.loads((model / 'checks.json').read_text(encoding='utf-8'))
    if not isinstance(rows, list) or not rows:
        raise ValueError('Supply a nonempty checks.json array')
    invs, probes, pairs = {}, set(), set()
    for row in rows:
        inv, probe = row['invariant'], row['unreached']
        if not all(re.fullmatch(r'[A-Za-z][A-Za-z0-9_]*', s) for s in (inv, probe)):
            raise ValueError('Invalid operator name')
        if (inv, probe) in pairs or not row['claim'].strip() or type(row['option']) is not int or row['option'] < 0:
            raise ValueError(f'Invalid or duplicate claim {inv}')
        if invs.setdefault(inv, row['option']) != row['option']:
            raise ValueError(f'Cannot reuse {inv} across alternatives')
        pairs.add((inv, probe))
        probes.add(probe)
    if invs.keys() & probes or 'TypeOK' in invs.keys() | probes:
        raise ValueError('Use distinct business, type and reachability predicates')
    names = invs.keys() | probes | {'TypeOK'}
    if len({s.casefold() for s in names}) != len(names):
        raise ValueError('Use operator names that also differ on case-insensitive filesystems')
    return rows


def parse(log, rc, predicate):
    stats, depth, failed = STATS.findall(log), DEPTH.search(log), FAILED.findall(log)
    generated, distinct, queue = (int(s.replace(',', '')) for s in stats[-1]) if stats else (None, None, None)
    status = 'error'
    if rc == 0 and queue == 0 and distinct and not failed and 'Model checking completed. No error has been found.' in log:
        status = 'complete'
    elif rc == 12 and failed == [predicate] and (re.search(r'^State 1:', log, re.M)
                                                   or 'is violated by the initial state:' in log):
        status = 'violation'
    elif rc is None:
        status = 'timeout'
    return dict(status=status, exit_code=rc, generated=generated, distinct=distinct, queue=queue,
                depth=int(depth[1].replace(',', '')) if depth else None, failed=failed)


def run_one(args, dest, predicate, module='Model.tla'):
    dest.mkdir()
    with tempfile.TemporaryDirectory(prefix='tlc-check-') as scratch:
        work = Path(scratch)
        for f in args.model.glob('*.tla'):
            shutil.copyfile(f, work / f.name)
        cfg = (args.model / 'Model.cfg').read_text(encoding='utf-8').rstrip() + '\n'
        if predicate != 'TypeOK':
            cfg += f'INVARIANT {predicate}\n'
        (work / 'run.cfg').write_text(cfg, encoding='utf-8')
        shutil.copyfile(work / 'run.cfg', dest / 'run.cfg')
        cmd = [args.java, '-Xmx768m', '-XX:+UseParallelGC', '-cp', str(args.jar), 'tlc2.TLC',
               '-workers', '1', '-seed', '0', '-fp', '0', '-noGenerateSpecTE',
               '-metadir', 'states', '-config', 'run.cfg', '-dumpTrace', 'json', 'trace.json', module]
        if getattr(args, 'stack_mb', None) is not None:
            cmd.insert(5, f'-Xss{args.stack_mb}m')
        start = time.monotonic()
        try:
            result = subprocess.run(cmd, cwd=work, timeout=args.timeout, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            rc, raw = result.returncode, result.stdout
        except subprocess.TimeoutExpired as exc:
            rc, raw = None, exc.stdout or b''
        elapsed = round(time.monotonic() - start, 3)
        log = raw.decode('utf-8', errors='replace')
        # Omit machine-specific absolute paths without changing the state trace.
        for token, value in [(str(work.resolve()), '<WORK>'), (str(work), '<WORK>'),
                             (str(args.jar), '<TLA2TOOLS>'), (str(Path.home()), '<HOME>')]:
            log = log.replace(token, value)
        log = re.sub(r'/(?:private/)?var/folders/[^\s]+?/T/tlc-\d+/', '<TLC_TMP>/', log)
        (dest / 'tlc.log').write_text(log, encoding='utf-8')
        info = parse(log, rc, predicate)
        info.update(seconds=elapsed, predicate=predicate)
        trace = work / 'trace.json'
        if trace.is_file():
            data = json.loads(trace.read_text(encoding='utf-8'))
            write(dest / 'trace.json', data)
            info['trace_states'] = len(data['counterexample']['state'])
        if info['status'] == 'violation' and not info.get('trace_states'):
            info['status'] = 'error'
        return info, ['$JAVA', *cmd[1:4], '$TLA2TOOLS_JAR', *cmd[5:]]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('model', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--java', default=os.environ.get('TLC_JAVA', 'java'))
    parser.add_argument('--jar', type=Path, default=os.environ.get('TLA2TOOLS_JAR'))
    parser.add_argument('--timeout', type=int, default=120)
    parser.add_argument('--stack-mb', type=int, help='Explicit JVM stack in MiB for deep, bounded recursion')
    args = parser.parse_args()
    if args.stack_mb is not None and args.stack_mb < 1:
        parser.error('--stack-mb must be positive')
    if not args.jar or not args.jar.is_file() or not shutil.which(args.java) or args.timeout < 1:
        parser.error('Specify a valid Java command, tla2tools.jar and positive timeout')
    args.java = str(Path(shutil.which(args.java)).absolute())
    args.jar = args.jar.resolve()
    if not (args.model / 'Model.tla').is_file() or args.output.exists():
        parser.error('Specify a model directory and a new output directory')
    checks = read_checks(args.model)
    inputs = sorted(args.model.glob('*.tla')) + [args.model / x for x in ('checks.json', 'Model.cfg')]
    hashes = {p.name:sha(p) for p in inputs}
    args.output.mkdir(parents=True)
    version = subprocess.check_output([args.java, '-version'], stderr=subprocess.STDOUT, text=True).splitlines()[0]
    runs = {}
    for pred in dict.fromkeys(['TypeOK'] + [row[k] for row in checks for k in ('unreached', 'invariant')]):
        result, command = run_one(args, args.output / pred, pred)
        runs[pred] = result
        print(pred, result['status'], result['distinct'], result['seconds'], flush=True)
        if pred == 'TypeOK' and result['status'] != 'complete':
            break
    graph = runs['TypeOK']
    verdicts = []
    for row in checks:
        probe, inv = [runs.get(row[k], {}).get('status') for k in ('unreached', 'invariant')]
        status = 'error'
        if probe == 'violation':
            status = {'violation':'violation', 'complete':'pass'}.get(inv, 'error')
        elif probe == 'complete' and inv == 'complete':
            status = 'unreached'
        elif probe == 'complete' and inv == 'violation':
            status = 'inconsistent'
        verdicts.append(dict(row, result=status))
    if hashes != {p.name:sha(p) for p in inputs}:
        raise RuntimeError('Inputs changed during execution')
    summary = dict(inputs=hashes, java=version, tlc_sha256=sha(args.jar), command=command, timeout=args.timeout,
                   tla_lines=sum(len(p.read_text(encoding='utf-8').splitlines()) for p in inputs if p.suffix=='.tla'),
                   total_seconds=round(sum(r['seconds'] for r in runs.values()),3), graph=graph, checks=verdicts, runs=runs)
    write(args.output / 'results.json', summary)
    codes = {row['result'] for row in verdicts}
    if codes & {'error', 'inconsistent', 'unreached'}:
        return 2
    return 1 if 'violation' in codes else 0


if __name__ == '__main__':
    raise SystemExit(main())
