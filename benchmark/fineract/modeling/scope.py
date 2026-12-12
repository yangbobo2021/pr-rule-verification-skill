#!/usr/bin/env python3
"""Check whether a failed business predicate and its declared trigger overlap."""
import argparse
import json
import os
from pathlib import Path
import shutil
import tempfile

from controls import run_focus, check_focus
from prepare import RUN, read, registry
from verify import verify_evidence, verify_manifest, require


def check_case(root, output, args):
    verify_manifest(root/'FROZEN_SHA256SUMS', root)
    base = verify_evidence(root/'model', root/'evidence')
    rows = []
    for check in base['checks']:
        if check['result'] != 'violation':
            continue
        inv, probe = check['invariant'], check['unreached']
        folder = output/(inv+'--'+probe)
        # The probe is false at a declared trigger. The generated invariant can
        # only be false if the trigger and the failed check share a state.
        module = ('---- MODULE Intersection ----\nEXTENDS Model\n'
                  f'Separate == {probe} \\/ {inv}\n====\n')
        extra = {'Intersection.tla':module}
        if not args.inspect:
            run_focus(root, folder, 'Intersection.tla', 'Separate', extra, args)
        rec = check_focus(root, folder, 'Intersection.tla', 'Separate', extra)
        overlap = rec['status'] == 'violation'
        same = overlap and read(folder/'trace.json') == read(root/'evidence'/inv/'trace.json')
        rows.append(dict(inv=inv, probe=probe, status=rec['status'], same_first_trace=same))
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('version', choices=['v0','v1','v2','v3'])
    parser.add_argument('--case', choices=registry(), action='append')
    parser.add_argument('--java', default=os.environ.get('TLC_JAVA','java'))
    parser.add_argument('--jar', type=Path, default=os.environ.get('TLA2TOOLS_JAR'))
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument('--output', type=Path, help='Keep additional run files in this new directory')
    modes.add_argument('--inspect', type=Path, help='Inspect an existing output without starting TLC')
    args = parser.parse_args()
    if not args.inspect and (not args.jar or not args.jar.is_file() or not shutil.which(args.java)):
        parser.error('Specify a Java command and a TLC JAR')
    if args.output:
        args.output.mkdir(parents=True)
    with tempfile.TemporaryDirectory() as tmp:
        base = args.inspect or args.output or Path(tmp)
        rows = {c:check_case(RUN/args.version/c, base/c, args) for c in (args.case or registry())}
        print(json.dumps(rows, indent=2))
        require(all(item['status'] == 'violation' for case in rows.values() for item in case),
                'Some failing predicates do not fail when their assigned trigger is observed')


if __name__ == '__main__':
    main()
