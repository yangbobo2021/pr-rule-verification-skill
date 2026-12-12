#!/usr/bin/env python3
"""Check one control model against a previously adjudicated historical scenario."""
import argparse
import difflib
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import tempfile

from prepare import RUN, digest, read, registry
from verify import require, verify_manifest, verify_evidence, replay, stack_setting, META
from observe import observer_predicate
from check import run_one, write, parse


def inputs(version, case):
    before = RUN / version / case
    after = RUN / 'controls' / version / case
    verify_manifest(before / 'FROZEN_SHA256SUMS', before)
    verify_manifest(after / 'FROZEN_SHA256SUMS', after)
    require((after/'baseline.txt').read_text().strip() == version, 'Wrong baseline')
    require((after/'revision.txt').read_text().strip() == META[case]['control_revision'], 'Wrong revision')
    for f in ('Model.cfg', 'checks.json'):
        require(digest(before/'model'/f) == digest(after/'model'/f), f'Changed {f}')
    delta = []
    old = sorted(p.name for p in (before/'model').glob('*.tla'))
    require(old == sorted(p.name for p in (after/'model').glob('*.tla')), 'Module list changed')
    for f in old:
        left,right = [(root/'model'/f).read_text().splitlines(True) for root in (before,after)]
        delta.extend(difflib.unified_diff(left,right,fromfile='a/'+f,tofile='b/'+f,n=3))
    require(delta and ''.join(delta) == (after/'model.patch').read_text(), 'Unexpected model delta')
    original = read(before/'assessment.json')
    require(original['status'] in ('settled','conditional'), 'This is not an adjudicated hit')
    return before,after,original


def focus_predicates(before,after,original):
    focus = after/'focus'
    trig = (focus/'Trigger.tla').read_text()
    inv = original['invariant']
    yield 'trigger', 'Trigger.tla', 'TriggerAbsent', {'Trigger.tla':trig}
    joined = ('---- MODULE Focus ----\nEXTENDS Trigger\n'
              f'WhenTriggered == TriggerAbsent \\/ {inv}\n====\n')
    yield 'property', 'Focus.tla', 'WhenTriggered', {'Trigger.tla':trig,'Focus.tla':joined}
    if original['trace'].startswith('observer/'):
        spec = before/'observer'
        yield 'observer', 'Observer.tla', observer_predicate(spec/'Observer.cfg'), {
            'Observer.tla':(spec/'Observer.tla').read_text()}


def run_focus(root, folder, module, predicate, additions, args):
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        for f in (root / 'model').iterdir():
            if f.suffix in ('.tla','.cfg'):
                shutil.copyfile(f,work/f.name)
        for name, body in additions.items():
            require(not (work/name).exists(), 'Module name collision')
            (work/name).write_text(body)
        folder.parent.mkdir(parents=True,exist_ok=True)
        execution=argparse.Namespace(model=work, java=str(Path(shutil.which(args.java)).absolute()),
                                     jar=args.jar.resolve(),timeout=120,stack_mb=getattr(args, 'stack_mb', None))
        outcome,cmd=run_one(execution,folder,predicate,module)
        write(folder/'outcome.json',dict(command=cmd, outcome=outcome, tlc_sha256=digest(execution.jar),
                                        modules={p.name:digest(p) for p in sorted(work.glob('*.tla'))}))
        return outcome


def check_focus(root, folder, module, pred, additions):
    raw=read(folder/'outcome.json')
    expected = {p.name:digest(p) for p in (root/'model').glob('*.tla')}
    expected.update({name:hashlib.sha256(body.encode()).hexdigest() for name,body in additions.items()})
    require(raw['modules']==expected and raw['command'][-1]==module, f'Changed input for {folder}')
    require(observer_predicate(folder/'run.cfg')==pred, 'Unexpected predicate')
    outcome=raw['outcome']
    require(raw['tlc_sha256']==read(root/'evidence/results.json')['tlc_sha256'], 'Different TLC')
    require(outcome['predicate']==pred, f'Wrong probe in {folder}')
    require(outcome['status'] in ('complete','violation'), f'Incomplete check in {folder}')
    parsed=parse((folder/'tlc.log').read_text(),outcome['exit_code'],pred)
    require(all(outcome[k]==v for k,v in parsed.items()), f'Log mismatch for {folder}')
    if outcome['status']=='violation':
        require(len(read(folder/'trace.json')['counterexample']['state'])==outcome['trace_states']>0, 'Trace missing')
    if outcome['status']=='complete':
        require(outcome['distinct']==read(root/'evidence/results.json')['graph']['distinct'], 'Graph changed')
    return outcome


def diagnostics(after):
    """Additional observations, kept independent of the matched-change test."""
    focus = after / 'focus'
    for row in read(focus / 'diagnostics.json'):
        mod, deps = row['module'], row.get('uses', [])
        require(all(re.fullmatch('[a-zA-Z][a-zA-Z0-9_]*', m) for m in [mod, *deps]), 'Invalid module')
        modules = {m+'.tla':(focus/(m+'.tla')).read_text() for m in [mod, *deps] if m != 'Model'}
        for pred in row['predicates']:
            require(re.fullmatch('[a-zA-Z][a-zA-Z0-9_]*',pred), 'Invalid diagnostic')
            yield 'extra/'+mod+'/'+pred, mod+'.tla', pred, modules


def check_case(version,case,args):
    before,after,a=inputs(version,case)
    first,second=[verify_evidence(p/'model',p/'evidence') for p in (before,after)]
    args.stack_mb = stack_setting(second['command'])
    require(all(r['status'] in ('complete', 'violation') for r in second['runs'].values()),
            f'Incomplete control execution in {case}')
    inv=a['invariant']
    require(first['runs'][inv]['status']=='violation', 'No original violation')
    if args.replay:
        base=args.replay/'controls'/version/case
        if not args.extra:
            replay(after/'model',base/'evidence',second,args)
    result=dict(invariant=inv, full_graph=second['graph']['distinct'],
                full_property=[r['runs'][inv]['status'] for r in [first,second]])
    checks = diagnostics(after) if args.extra else focus_predicates(before,after,a)
    for name,module,pred,additions in checks:
        statuses=[]
        for side,d in [('before',before),('after',after)]:
            folder=after/'focus'/side/name
            if args.capture:
                run_focus(d,folder,module,pred,additions,args)
            raw=check_focus(d,folder,module,pred,additions)
            if args.replay:
                new=run_focus(d,base/'focus'/side/name,module,pred,additions,args)
                require(new['status']==raw['status'], f'Changed result in {folder}')
            statuses.append(raw['status'])
        result[name]=statuses
    if args.extra:
        return {k:v for k,v in result.items() if k.startswith('extra/')}
    result['matched_change']=(result['trigger']==['violation','violation']
                              and result['property']==['violation','complete']
                              and result.get('observer',['violation','complete'])==['violation','complete'])
    return result


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('version',choices=['v0','v1','v2','v3'])
    parser.add_argument('--case',choices=registry(),action='append')
    parser.add_argument('--extra',action='store_true',help='Only the separate observations in focus/diagnostics.json')
    modes=parser.add_mutually_exclusive_group()
    modes.add_argument('--capture',action='store_true',help='First capture of the probes in a new archive')
    modes.add_argument('--replay',type=Path)
    parser.add_argument('--java',default=os.environ.get('TLC_JAVA','java'))
    parser.add_argument('--jar',type=Path,default=os.environ.get('TLA2TOOLS_JAR'))
    args=parser.parse_args()
    if (args.capture or args.replay) and (not args.jar or not args.jar.is_file() or not shutil.which(args.java)):
        parser.error('Choose Java and TLC')
    cases=args.case or read(RUN/args.version/'RESULTS.json')['hits']
    if args.extra and not args.case:
        cases=[c for c in cases if (RUN/'controls'/args.version/c/'focus/diagnostics.json').is_file()]
    rows={case:check_case(args.version,case,args) for case in cases}
    print(json.dumps(rows,indent=2))


if __name__=='__main__':
    main()
