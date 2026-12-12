#!/usr/bin/env python3
"""Recreate isolated inputs from a local Fineract Git object database. No checkout."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[3]
RUN = ROOT / 'runs/fineract-modeling'
BASE = ROOT / 'runs/fineract-sol-check-scope/round-1'
REGISTRY = ROOT / 'benchmark/fineract/frozen-v0/review/CASES.md'


def read(path):
    return json.loads(path.read_text(encoding='utf-8'))


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def feature_files(case):
    """Only the materials from the frozen author packet, never the later review."""
    blind = REGISTRY.parents[1]/'blind'/case
    expected = {}
    for row in (blind.parents[1]/'SHA256SUMS').read_text().splitlines():
        sha, name = row.split('  ', 1)
        if (ROOT/name).parent == blind:
            expected[Path(name).name] = sha
    if not expected or {p.name:digest(p) for p in blind.iterdir() if p.is_file()} != expected:
        raise ValueError(f'Changed original PR material in {case}')
    return blind, expected


def registry():
    result = {}
    for row in REGISTRY.read_text(encoding='utf-8').splitlines():
        if row.startswith('| E3-'):
            before, after = re.findall(r'/commit/([0-9a-f]{40})', row)
            result[row.split('|')[1].strip()] = before, after
    if len(result) != 7:
        raise ValueError('Incomplete revision table')
    return result


def selected(case):
    [key] = read(BASE / 'coverage.json')[case]['rules']
    rules = read(BASE / 'rules' / (key.split('-R')[0] + '.json'))['rules']
    [rule] = [x for x in rules if x['id'] == key]
    return {k: rule[k] for k in ('id', 'applies', 'trigger', 'status', 'expected', 'question', 'options') if k in rule}


def git(repo, *args, data=None):
    return subprocess.check_output(['git', '-C', str(repo), *args], input=data)


def production(repo, rev):
    raw = git(repo, 'ls-tree', '-rz', rev)
    files = {}
    for row in raw.split(b'\0'):
        if row:
            info, path = row.decode().split('\t', 1)
            mode, kind, blob = info.split()
            if kind == 'blob' and mode.startswith('100') and '/src/main/' in path and path.endswith(('.java', '.xml', '.sql')):
                files[path] = blob
    if not files:
        raise ValueError(f'No production files in {rev}')
    return files


def paths_hash(files):
    lines = ''.join(f'{blob}  {path}\n' for path, blob in sorted(files.items()))
    return hashlib.sha256(lines.encode()).hexdigest()


def materialize(repo, files, dest):
    # Read complete production sources using Git's object IDs, ignoring local edits.
    paths = sorted(files)
    data = ''.join(files[path] + '\n' for path in paths).encode()
    raw = git(repo, 'cat-file', '--batch', data=data)
    pos = 0
    for path in paths:
        end = raw.index(b'\n', pos)
        header = raw[pos:end].decode()
        if header.endswith(' missing'):
            raise ValueError(f'Git blob missing for {path}. Use a complete checkout.')
        sha, kind, size = header.split()
        pos = end + 1
        body = raw[pos:pos + int(size)]
        pos += int(size) + 1
        actual = hashlib.sha1(b'blob ' + size.encode() + b'\0' + body).hexdigest()
        if kind != 'blob' or sha != files[path] or actual != sha:
            raise ValueError(f'Blob mismatch for {path}')
        target = dest / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(body)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('repo', type=Path, help='Fineract checkout containing the requested commits')
    parser.add_argument('case', choices=sorted(registry()))
    parser.add_argument('output', type=Path)
    parser.add_argument('--skill', default='v0', choices=['v0', 'v1', 'v2', 'v3'])
    parser.add_argument('--map-only', action='store_true', help='Prepare the v2 source reader input')
    parser.add_argument('--paths', type=Path, help='Use a newly written v2 path map instead of the archived one')
    args = parser.parse_args()
    if (args.map_only or args.paths) and args.skill != 'v2':
        parser.error('Only v2 uses an independent map')
    if args.map_only and args.paths:
        parser.error('A map reader cannot receive another map')
    if args.output.exists():
        parser.error('Choose a new output directory')
    case = args.case
    before, _ = registry()[case]
    files = production(args.repo, before)
    spec = read(Path(__file__).with_name('inputs.json'))[case]
    if before != spec['revision'] or paths_hash(files) != spec['source_index_sha256']:
        raise ValueError('The checkout does not match the frozen source manifest')
    args.output.mkdir(parents=True)
    if not args.map_only:
        (args.output / 'out').mkdir()
    rule_path = args.output / 'rule.json'
    rule_path.write_text(json.dumps(selected(case), ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    if digest(rule_path) != spec['rule_sha256']:
        raise ValueError('Frozen rule mismatch')
    (args.output / 'revision.txt').write_text(before + '\n', encoding='ascii')
    shutil.copyfile(RUN / args.skill / 'skill/SKILL.md', args.output / 'SKILL.md')
    task = Path(__file__).with_name('TASK.txt')
    if args.skill == 'v2':
        task = RUN / args.skill / ('MAP.txt' if args.map_only else 'TASK.txt')
        if not args.map_only:
            source = args.paths or RUN / args.skill / case / 'PATHS.md'
            shutil.copyfile(source, args.output / 'PATHS.md')
    if args.skill == 'v3':
        task = RUN / 'v3/TASK.txt'
        folder, frozen = feature_files(case)
        (args.output/'feature').mkdir()
        for name in frozen:
            shutil.copyfile(folder/name, args.output/'feature'/name)
    shutil.copyfile(task, args.output / 'TASK.txt')
    materialize(args.repo, files, args.output / 'src')
    print(case, before, len(files), 'files', args.output)


if __name__ == '__main__':
    main()
