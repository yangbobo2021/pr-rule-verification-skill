#!/usr/bin/env python3
"""Read-only comparison of complete archived rounds. No Java or network required."""
import argparse
import json
from pathlib import Path
import subprocess
import sys

from prepare import RUN, read, registry
from verify import require, verify_manifest
from review_packet import documents

HERE = Path(__file__).resolve().parent


def checked(path, program, *args):
    result = json.loads(subprocess.check_output([sys.executable, '-B', str(HERE/program), *args]))
    require(read(path) == result, f'Saved summary differs from its underlying evidence: {path}')
    return result


def compare(version, previous):
    base = RUN/version
    paired = RUN/'controls'/version
    result = checked(base/'RESULTS.json', 'verify.py', version)
    controls = checked(paired/'RESULTS.json', 'controls.py', version)
    overlap = checked(base/'SCOPE.json', 'scope.py', version, '--inspect', str(base/'scope'))
    scoped = [row for rows in overlap.values() for row in rows]
    require(len(scoped) == result['checks'].get('violation', 0), 'Missing trigger checks')
    diagnostics = checked(paired/'DIAGNOSTICS.json', 'controls.py', version, '--extra') if (
        paired/'DIAGNOSTICS.json').exists() else {}
    require(set(diagnostics) == {c for c in controls if (paired/c/'focus/diagnostics.json').is_file()},
            'Missing focused diagnostics')
    repeat = read(paired/'REPLAY.json')
    require(repeat['version'] == version and set(repeat['cases']) == set(controls), 'Control replay set changed')
    for case, row in controls.items():
        expected = dict(model_calls=len(read(paired/case/'evidence/results.json')['runs']),
                        scenario_calls=4 + 2 * ('observer' in row),
                        diagnostic_calls=2 * len(diagnostics.get(case, {})))
        require(repeat['cases'][case] == expected, f'Control replay count mismatch for {version} {case}')
    require(repeat['total'] == {k:sum(x[k] for x in repeat['cases'].values())
                              for k in next(iter(repeat['cases'].values()), {})}, 'Control totals mismatch')
    measurement = read(base/'MEASUREMENT.json')
    require(set(result['cases']) == set(measurement['cases']) == set(registry()), 'Incomplete round')
    require(measurement['version'] == version, 'Wrong measurement version')
    facts = {}
    hits = set(result['hits'])
    require(hits == set(controls), 'Unmatched control set')
    first, observations = [], []
    for case, row in result['cases'].items():
        folder = base/case
        documents(folder, 'assess')
        if case in hits:
            documents(folder, 'control')
        if version == 'v2':
            verify_manifest(folder/'MAP_SHA256SUMS', folder)
        original = read(folder/'evidence/results.json')
        metrics = measurement['cases'][case]
        require(metrics['states'] == row['states'] and metrics['lines'] == row['lines']
                and metrics['first_seconds'] == row['seconds'] and metrics['calls'] == len(original['runs']),
                f'Different execution totals for {version} {case}')
        assessment = read(folder/'assessment.json')
        if case in hits:
            via_observer = assessment['trace'].startswith('observer/')
            (observations if via_observer else first).append(case)
        facts[case] = row['status']
    totals = measurement['total']
    for key, value in totals.items():
        require(value == round(sum(x[key] for x in measurement['cases'].values()),3), f'Sum mismatch: {key}')
    return {
        'cases':facts, 'status':result['status'], 'hits':sorted(hits),
        'first_trace':first, 'filtered_trace':observations,
        'new_hits':None if previous is None else sorted(hits-previous),
        'lost_hits':None if previous is None else sorted(previous-hits),
        'matched_change':[c for c, r in controls.items() if r['matched_change']],
        'full_property_cleared':[c for c, r in controls.items() if r['full_property']==['violation','complete']],
        'control_replay_calls':repeat['total'],
        'checks':result['checks'], 'unique_invariants':result['unique_invariants'],
        'trigger_and_violation':len(scoped),
        'same_first_trace':sum(row['same_first_trace'] for row in scoped),
        'other':result['other'], 'tlc':totals,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('versions', nargs='*', help='Consecutive complete rounds, e.g. v0 v1')
    args = parser.parse_args()
    rounds, previous = {}, None
    for version in args.versions or ['v0','v1','v2','v3']:
        if version not in ('v0','v1','v2','v3') or version in rounds:
            parser.error('Use each of v0 v1 v2 v3 at most once')
        rounds[version] = compare(version, previous)
        previous = set(rounds[version]['hits'])
    print(json.dumps(rounds, indent=2, ensure_ascii=False))


if __name__ == '__main__':
    main()
