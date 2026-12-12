#!/usr/bin/env python3
"""Recheck the frozen files, TLC evidence and adjudications, optionally rerun TLC."""
import argparse
from collections import Counter
import json
from pathlib import Path
import re
import subprocess
import sys

from prepare import ROOT, RUN, digest, read, selected, feature_files
sys.path.insert(0, str(ROOT / 'rule-to-tla/scripts'))
from check import parse, read_checks

HERE = Path(__file__).resolve().parent
META = read(HERE / 'inputs.json')


def require(ok, problem):
    if not ok:
        raise ValueError(problem)


def stack_setting(command):
    if len(command) > 5 and re.fullmatch(r'-Xss[1-9][0-9]*m', command[5]):
        return int(command[5][4:-1])
    return None


def verify_manifest(path, root):
    for row in path.read_text(encoding='utf-8').splitlines():
        sha, f = row.split('  ', 1)
        require(digest(root / f) == sha, f'Digest mismatch in {root / f}')


def verify_evidence(model, evidence):
    obj = read(evidence / 'results.json')
    inputs = list(model.glob('*.tla')) + [model / 'Model.cfg', model / 'checks.json']
    require({p.name:digest(p) for p in inputs} == obj['inputs'], f'Model changed: {model}')
    checks = read_checks(model)
    require([{k:v for k,v in r.items() if k != 'result'} for r in obj['checks']] == checks, 'Checks changed')
    runs = obj['runs']
    require(runs['TypeOK'] == obj['graph'], 'Graph is not the type run')
    if obj['graph']['status'] == 'complete':
        required = {'TypeOK'} | {r[k] for r in checks for k in ['invariant', 'unreached']}
        require(set(runs) == required, f'Incomplete run set: {evidence}')
    require(round(sum(v['seconds'] for v in runs.values()), 3) == obj['total_seconds'], 'Unexpected timing total')
    command = obj['command']
    offset = 6 if stack_setting(command) else 5
    require(command[:5] == ['$JAVA','-Xmx768m','-XX:+UseParallelGC','-cp','$TLA2TOOLS_JAR']
            and command[offset:offset+7] == ['tlc2.TLC', '-workers', '1', '-seed', '0', '-fp', '0'],
            'Unexpected execution parameters')
    require(obj['tla_lines'] == sum(len(p.read_text().splitlines()) for p in model.glob('*.tla')), 'Unexpected size')
    for pred, outcome in runs.items():
        d = evidence / pred
        cfg = (model / 'Model.cfg').read_text().split()
        if pred != 'TypeOK':
            cfg += ['INVARIANT',pred]
        require(cfg == (d / 'run.cfg').read_text().split(), f'Unexpected configuration {d}')
        log = (d / 'tlc.log').read_text(encoding='utf-8')
        from_log = parse(log, outcome['exit_code'], pred)
        for key, val in from_log.items():
            require(outcome[key] == val, f'Inconsistent log: {d}/{key}')
        if outcome['status'] == 'violation':
            trace = read(d / 'trace.json')['counterexample']
            require(len(trace['state']) == outcome['trace_states'] > 0, f'No trace: {d}')
            require(len(trace['action'])+1 == len(trace['state']), f'Invalid trace: {d}')
        if outcome['status'] == 'complete':
            require(outcome['distinct'] == obj['graph']['distinct'], f'Different graph: {d}')
    for row in obj['checks']:
        inv, probe = (runs.get(row[key],{}).get('status') for key in ('invariant','unreached'))
        expected = {('complete','violation'):'pass', ('violation','violation'):'violation',
                    ('complete','complete'):'unreached', ('violation','complete'):'inconsistent'}.get((inv,probe),'error')
        require(row['result'] == expected, f'Unexpected verdict {row}')
    return obj


def replay(model, output, baseline, args):
    cmd = [sys.executable, '-B', str(ROOT / 'rule-to-tla/scripts/check.py'), str(model), str(output)]
    stack = stack_setting(baseline['command'])
    if stack:
        cmd.extend(['--stack-mb', str(stack)])
    for arg in ('java','jar'):
        if getattr(args,arg):
            cmd.extend(['--'+arg,str(getattr(args,arg))])
    rc = subprocess.call(cmd,stdout=sys.stderr)
    require(rc in (0,1,2) and (output / 'results.json').is_file(), f'TLC adapter aborted: {rc}. See errors above.')
    new = verify_evidence(model,output)
    require(new['checks']==baseline['checks'],f'Different checks in {output}')
    require(new['graph']['distinct']==baseline['graph']['distinct'],f'Different graph size in {output}')
    if new['tlc_sha256'] != baseline['tlc_sha256']:
        print('Warning: different TLC JAR for',model,file=sys.stderr)


def verify_observer(path, args):
    from observe import observer, observer_predicate
    src = dest = path / 'observer'
    record = read(dest / 'outcome.json')
    result = record['outcome']
    require(record['observer_sha256'] == digest(src / 'Observer.tla'), 'Observer changed')
    require(observer_predicate(src / 'Observer.cfg') == observer_predicate(dest / 'run.cfg') == result['predicate'],
            'Observer config changed')
    actual = parse((dest / 'tlc.log').read_text(), result['exit_code'], result['predicate'])
    require(all(result[k] == v for k,v in actual.items()), 'Observer log mismatch')
    if result['status'] == 'violation':
        require(len(read(dest/'trace.json')['counterexample']['state']) == result['trace_states'] > 0,
                'Incomplete observation trace')
    if args.replay:
        import os
        java = args.java or os.environ.get('TLC_JAVA', 'java')
        jar = args.jar or Path(os.environ.get('TLA2TOOLS_JAR',''))
        new = observer(path, args.replay / path.parent.name / path.name / 'observer', record['invariant'], java, jar)
        require(new['status'] == result['status'], f'Observation changed: {path}')
    return record


def verify_case(path, case, args):
    verify_manifest(path / 'FROZEN_SHA256SUMS',path)
    if path.parent.name == 'v3':
        require(read(path/'features.json') == feature_files(case)[1], f'PR input changed for {case}')
    rule = read(path / 'rule.json')
    require(rule == selected(case) and digest(path/'rule.json') == META[case]['rule_sha256'], f'Rule changed: {case}')
    require((path / 'revision.txt').read_text().strip()==META[case]['revision'], 'Revision mismatch')
    evidence = verify_evidence(path / 'model',path / 'evidence')
    names = {r['invariant'] for r in evidence['checks']}
    opts = {r['option'] for r in evidence['checks']} - {0}
    require(opts == set(range(1,1+len(rule.get('options',[])))), f'Missing option: {case}')
    if args.replay:
        replay(path/'model',args.replay / path.parent.name / case,evidence,args)
    observer = verify_observer(path, args) if (path / 'observer').is_dir() else None
    counts = Counter(r['result'] for r in evidence['checks'])
    result = dict(rule=rule['id'], lines=evidence['tla_lines'], states=evidence['graph']['distinct'],
                  complete=evidence['graph']['status']=='complete', seconds=evidence['total_seconds'],
                  checks=len(evidence['checks']), unique_invariants=len(names), results=dict(counts))
    if args.evidence_only:
        return result
    review = read(path/'review.json')
    require(set(review['checks']) - {'TypeOK'} == names,f'Incomplete review: {case}')
    require(review['scope'] in {'accepted','qualified','revise'}, f'Invalid review scope: {case}')
    require(all(x['support'] in {'supported','conditional','contradicted','unknown'} and x['reason']
                for x in review['checks'].values()), f'Invalid source check: {case}')
    a = read(path/'assessment.json')
    require(a['status'] in {'settled','conditional','insufficient','missed','error'},'Unknown adjudication')
    failed = {r['invariant']:r for r in evidence['checks'] if r['result']=='violation'}
    require(set(a['other']) <= failed.keys() and set(a['other']) | {a['invariant']} >= failed.keys(),
            f'Unclassified violations in {case}')
    require(set(a['other'].values()) <= {'alternative','false_positive','unresolved','same_case'},
            f'Invalid violation classification: {case}')
    if a['status'] in {'settled','conditional'}:
        inv = a['invariant']
        require(result['complete'], 'Incomplete graph')
        require(inv in failed, f'No violation of {inv}')
        require(failed[inv]['option']==a['option'], 'Wrong option')
        require((a['option']==0)==(a['status']=='settled'), 'Wrong classification')
        require(a['trace'] and (path / a['trace']).is_file(), f'Missing matched trace {case}')
        if a['trace'].startswith('observer/'):
            require(observer and observer['invariant'] == inv and observer['outcome']['status'] == 'violation',
                    'Missing read-only observer evidence')
        else:
            require(a['trace'] in (f'evidence/{inv}/trace.json', f'evidence/{inv}/tlc.log'), 'Trace not from matched check')
    result.update(scope=review['scope'],status=a['status'],invariant=a['invariant'],option=a['option'])
    result['other'] = dict(Counter(a['other'].values()))
    result['review_failed'] = dict(Counter(review['checks'][k]['support'] for k in sorted(failed)))
    passed = {r['invariant'] for r in evidence['checks'] if r['result']=='pass'}
    result['review_passed'] = dict(Counter(review['checks'][k]['support'] for k in sorted(passed)))
    return result


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('version',choices=['v0','v1','v2','v3'])
    parser.add_argument('--case',choices=list(META),action='append')
    parser.add_argument('--evidence-only',action='store_true')
    parser.add_argument('--replay',type=Path,help='New output root for TLC replay')
    parser.add_argument('--java')
    parser.add_argument('--jar',type=Path)
    args=parser.parse_args()
    verify_manifest(HERE/'FROZEN_SHA256SUMS',ROOT)
    root=RUN/args.version
    if args.version != 'v0':
        verify_manifest(root/'FROZEN_SHA256SUMS',ROOT)
    rows={k:verify_case(root/k,k,args) for k in (args.case or META)}
    summary={'version':args.version,'cases':rows,
             'total_states':sum(x['states'] or 0 for x in rows.values() if x['complete']),
             'total_seconds':round(sum(x['seconds'] for x in rows.values()),3),
             'total_lines':sum(x['lines'] for x in rows.values()),
             'unique_invariants':sum(x['unique_invariants'] for x in rows.values()),
             'checks':dict(sum((Counter(x['results']) for x in rows.values()),Counter()))}
    if not args.evidence_only:
        summary['status']=dict(Counter(x['status'] for x in rows.values()))
        summary['hits']=[c for c,x in rows.items() if x['status'] in {'settled','conditional'}]
        for group in ('other','review_failed','review_passed'):
            summary[group] = dict(sorted(sum((Counter(x[group]) for x in rows.values()),Counter()).items()))
    print(json.dumps(summary,indent=2,ensure_ascii=False))


if __name__=='__main__':
    main()
