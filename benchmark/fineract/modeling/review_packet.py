#!/usr/bin/env python3
"""Rebuild one stage-specific packet for a reviewer, assessor or repair control."""
import argparse
import difflib
from pathlib import Path
import shutil
import subprocess
import sys

from prepare import ROOT, RUN, REGISTRY, digest, materialize, production, read, registry
from verify import verify_manifest, verify_evidence

HERE = Path(__file__).resolve().parent


def documents(base, stage):
    """Use the exact files received by the historical assessor or repair modeler."""
    key = f'{base.parent.name}/{base.name}/{stage}'
    receipts = read(RUN / 'handoff/RECEIPTS.json')
    names = {'assess': {'REVIEW.md', 'review.json'},
             'control': {'REVIEW.md', 'ASSESS.md', 'assessment.json'}}[stage]
    if set(receipts.get(key, {})) != names:
        raise ValueError(f'Incomplete document handoff: {key}')
    sources = {}
    for name, expected in receipts[key].items():
        original = RUN / 'handoff' / key / (name + '.txt')
        source = original if original.exists() else base / name
        if digest(source) != expected:
            raise ValueError(f'Handoff mismatch: {source}')
        sources[name] = source
    return sources


def add_history(repo, case, target):
    before, after = registry()[case]
    if after != read(HERE / 'inputs.json')[case]['control_revision']:
        raise ValueError('Unexpected comparison revision')
    old, new = production(repo, before), production(repo, after)
    paths = [p for p in sorted(old.keys() | new.keys()) if old.get(p) != new.get(p)]
    materialize(repo, {p: new[p] for p in paths if p in new}, target / 'control')
    changes = []
    for p in paths:
        lhs = (target / 'src' / p).read_text().splitlines(True) if p in old else []
        rhs = (target / 'control' / p).read_text().splitlines(True) if p in new else []
        changes.extend(difflib.unified_diff(lhs, rhs, fromfile='a/'+p, tofile='b/'+p, n=5))
    (target / 'change.diff').write_text(''.join(changes), encoding='utf-8')
    (target / 'control-revision.txt').write_text(after+'\n')
    notes = [line for f in (REGISTRY, REGISTRY.with_name('CASE_DETAILS.md'))
             for line in f.read_text(encoding='utf-8').splitlines() if case in line]
    (target / 'case.md').write_text('\n'.join(notes)+'\n', encoding='utf-8')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('stage', choices=['review', 'assess', 'control'])
    parser.add_argument('repo', type=Path)
    parser.add_argument('case', choices=registry())
    parser.add_argument('output', type=Path)
    parser.add_argument('--skill', default='v0', choices=['v0', 'v1', 'v2', 'v3'])
    args = parser.parse_args()
    dest = args.output
    base = RUN / args.skill / args.case
    verify_manifest(HERE / 'FROZEN_SHA256SUMS', ROOT)
    verify_manifest(base / 'FROZEN_SHA256SUMS', base)
    verify_evidence(base / 'model', base / 'evidence')
    subprocess.run([sys.executable, '-B', str(HERE / 'prepare.py'), str(args.repo),
                    args.case, str(dest), '--skill', args.skill], check=True)
    (dest / 'out').rmdir()
    (dest / 'PATHS.md').unlink(missing_ok=True)
    if args.skill == 'v3':
        shutil.rmtree(dest/'feature')
    for name in ['rule.json', 'revision.txt']:
        if digest(dest / name) != digest(base / name):
            raise ValueError(f'Mismatched {name}')
    for name in ['model', 'evidence']:
        shutil.copytree(base / name, dest / name)
    if args.stage in ('assess','control'):
        for name, source in documents(base, args.stage).items():
            shutil.copyfile(source, dest / name)
        add_history(args.repo, args.case, dest)
    if args.stage == 'control':
        (dest / 'SKILL.md').unlink()
        if (base / 'observer').exists():
            shutil.copytree(base / 'observer', dest / 'observer')
        (dest / 'out').mkdir()
    shutil.copyfile(HERE / (args.stage.upper()+'.txt'), dest / 'TASK.txt')
    print(args.stage, args.case, 'ready')


if __name__ == '__main__':
    main()
