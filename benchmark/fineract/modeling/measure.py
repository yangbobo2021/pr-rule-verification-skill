#!/usr/bin/env python3
"""Check a serial rerun against archived evidence before reporting its TLC cost."""
import argparse
import json
from pathlib import Path

from prepare import RUN, registry, read
from verify import verify_evidence, require


def measure(root, version, sample):
    base = RUN / version / sample
    model = base / 'model'
    before = verify_evidence(model, base / 'evidence')
    replay = verify_evidence(model, root / version / sample)
    for key in ('java','tlc_sha256','inputs','command','timeout','checks'):
        require(before[key] == replay[key], f'Changed {key} in {sample}')
    for pred, rec in before['runs'].items():
        other = replay['runs'][pred]
        require({k:v for k,v in rec.items() if k!='seconds'} == {k:v for k,v in other.items() if k!='seconds'},
                f'Different TLC result at {sample}/{pred}')
        if rec['status']=='violation':
            require(read(base/'evidence'/pred/'trace.json') == read(root/version/sample/pred/'trace.json'),
                    f'Trace changed at {sample}/{pred}')
    return {'calls':len(before['runs']), 'lines':before['tla_lines'], 'states':before['graph']['distinct'],
            'first_seconds':before['total_seconds'], 'serial_seconds':replay['total_seconds'],
            'serial_graph_seconds':replay['graph']['seconds']}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('version', choices=['v0','v1','v2','v3'])
    parser.add_argument('replay_dir', type=Path)
    args = parser.parse_args()
    cases = {k:measure(args.replay_dir, args.version, k) for k in registry()}
    total = {k:round(sum(case[k] for case in cases.values()),3) for k in next(iter(cases.values()))}
    print(json.dumps({'version':args.version,'cases':cases,'total':total}, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    main()
