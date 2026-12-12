#!/usr/bin/env python3
"""Run a read-only observation of a narrower subset of an existing violated invariant."""
import argparse
import os
from pathlib import Path
import re
import shutil
import sys
import tempfile

from prepare import ROOT, digest, read
sys.path.insert(0, str(ROOT / 'rule-to-tla/scripts'))
from check import EXPECTED_CONFIG, run_one, write


def observer_predicate(path):
    cfg = path.read_text().split()
    prefixes = [EXPECTED_CONFIG + ['INVARIANT'], EXPECTED_CONFIG,
                EXPECTED_CONFIG[:4] + ['INVARIANTS', 'TypeOK']]
    if cfg[:-1] not in prefixes or not re.fullmatch('[a-zA-Z][a-zA-Z_0-9]*', cfg[-1]):
        raise ValueError('Use the unchanged configuration plus one observer invariant')
    return cfg[-1]


def observer(case, output, inv, java, jar):
    obs = case / 'observer'
    pred = observer_predicate(obs / 'Observer.cfg')
    baseline = read(case / 'evidence/results.json')
    if inv not in {r['invariant'] for r in baseline['checks'] if r['result'] == 'violation'}:
        raise ValueError('Observation must use a previously violated business invariant')
    source = (obs / 'Observer.tla').read_text()
    if not re.search(r'(?m)^\s*EXTENDS\s+Model\b', source) or not re.search(r'\b'+inv+r'\b', source):
        raise ValueError('The observer must extend Model and refer to the original property')
    if not jar or not jar.is_file() or not shutil.which(java):
        raise ValueError('Specify the path to TLC and Java')
    # Do not import unrelated modules or generated copies of the original model.
    with tempfile.TemporaryDirectory(prefix='readonly-') as scratch:
        work = Path(scratch)
        for f, h in baseline['inputs'].items():
            if digest(case / 'model' / f) != h:
                raise ValueError(f'Changed input {f}')
            shutil.copyfile(case / 'model' / f, work / f)
        if (work / 'Observer.tla').exists():
            raise ValueError('Name collision')
        shutil.copyfile(obs / 'Observer.tla', work / 'Observer.tla')
        args = argparse.Namespace(model=work, timeout=baseline['timeout'], java=str(Path(shutil.which(java)).absolute()),
                                  jar=jar.resolve())
        output.parent.mkdir(parents=True, exist_ok=True)
        outcome, cmd = run_one(args, output, pred, module='Observer.tla')
        write(output / 'outcome.json', dict(invariant=inv, command=cmd, observer_sha256=digest(work/'Observer.tla'),
                                            tlc_sha256=digest(jar), outcome=outcome))
        return outcome


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('case', type=Path, help='Directory with model/, observer/ and evidence/')
    parser.add_argument('invariant')
    parser.add_argument('output', type=Path)
    parser.add_argument('--java', default=os.environ.get('TLC_JAVA', 'java'))
    parser.add_argument('--jar', type=Path, default=os.environ.get('TLA2TOOLS_JAR'))
    args = parser.parse_args()
    outcome = observer(args.case, args.output, args.invariant, args.java, args.jar)
    print(outcome)
    return {'complete': 0, 'violation': 1}.get(outcome['status'], 2)


if __name__ == '__main__':
    raise SystemExit(main())
