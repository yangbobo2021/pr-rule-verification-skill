#!/usr/bin/env python3
"""Check a serial rerun against archived evidence before reporting its TLC cost."""
import argparse
import json
from pathlib import Path

from prepare import RUN, registry, read
from verify import verify_evidence, require


def same_run(before, replay, original, repeated):
    require({k:v for k,v in before.items() if k != 'seconds'} ==
            {k:v for k,v in replay.items() if k != 'seconds'}, f'Different TLC result at {repeated}')
    if before['status'] == 'violation':
        require(read(original/'trace.json') == read(repeated/'trace.json'), f'Trace changed at {repeated}')


def measure(base, folder):
    model = base / 'model'
    before = verify_evidence(model, base / 'evidence')
    replay = verify_evidence(model, folder)
    for key in ('java','tlc_sha256','inputs','command','timeout','checks'):
        require(before[key] == replay[key], f'Changed {key} in {folder}')
    for pred, rec in before['runs'].items():
        same_run(rec, replay['runs'][pred], base/'evidence'/pred, folder/pred)
    return {'calls':len(before['runs']), 'lines':before['tla_lines'], 'states':before['graph']['distinct'],
            'first_seconds':before['total_seconds'], 'serial_seconds':replay['total_seconds'],
            'serial_graph_seconds':replay['graph']['seconds']}


def measure_controls(args, case):
    from controls import inputs, check_focus, diagnostics, focus_predicates
    before, after, match = inputs(args.version, case)
    relative = Path('controls') / args.version / case
    main = measure(after, args.replay_dir / relative / 'evidence')
    result = {'model_calls': main['calls'], 'scenario_calls': 0, 'diagnostic_calls': 0}
    groups = [('scenario_calls', args.replay_dir, focus_predicates(before, after, match))]
    if (after/'focus/diagnostics.json').exists():
        groups.append(('diagnostic_calls', args.extra_dir or args.replay_dir, diagnostics(after)))
    for key, root, probes in groups:
        for name, mod, pred, files in probes:
            for side, model in [('before', before), ('after', after)]:
                path = Path('focus') / side / name
                original, repeated = after/path, root/relative/path
                same_run(check_focus(model, original, mod, pred, files),
                         check_focus(model, repeated, mod, pred, files), original, repeated)
                result[key] += 1
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('version', choices=['v0','v1','v2','v3'])
    parser.add_argument('replay_dir', type=Path)
    parser.add_argument('--controls', action='store_true', help='Compare all repair and focused runs, including diagnostics')
    parser.add_argument('--extra-dir', type=Path, help='Separate --extra replay root if used with --controls')
    args = parser.parse_args()
    if args.controls:
        hits = read(RUN/args.version/'RESULTS.json')['hits']
        cases = {k:measure_controls(args, k) for k in hits}
    else:
        if args.extra_dir:
            parser.error('--extra-dir requires --controls')
        cases = {k:measure(RUN/args.version/k, args.replay_dir/args.version/k) for k in registry()}
    total = {k:round(sum(case[k] for case in cases.values()),3) for k in next(iter(cases.values()), {})}
    print(json.dumps({'version':args.version,'cases':cases,'total':total}, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    main()
