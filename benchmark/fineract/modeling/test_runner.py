#!/usr/bin/env python3
"""Exercise the real TLC adapter, including negative controls for adjudication."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile

CHECK = Path(__file__).resolve().parents[3] / 'rule-to-tla/scripts/check.py'
SPEC = r"""---- MODULE Model ----
EXTENDS Naturals
VARIABLE x
Init == x = 0
Next == x' = IF x < 3 THEN x+1 ELSE x
TypeOK == x \in 0..3
NotDone == x # 3
NotFour == x # 4
InRange == x <= 3
TooSmall == x < 3
BadInitial == x > 0
NotZero == x # 0
Vacuous == x = 4 => x = 5
====
"""


def main():
    with tempfile.TemporaryDirectory() as root:
        root = Path(root)
        (root / 'Model.tla').write_text(SPEC)
        (root / 'Model.cfg').write_text('INIT Init\nNEXT Next\nINVARIANT TypeOK\n')
        rows = [dict(invariant=k, unreached=v, claim=k, option=0)
                for k, v in [('InRange', 'NotDone'), ('TooSmall', 'NotDone'),
                             ('BadInitial', 'NotZero'), ('Vacuous', 'NotFour')]]
        (root / 'checks.json').write_text(json.dumps(rows))
        def check(folder, code, *extra):
            rc = subprocess.call([sys.executable, str(CHECK), str(root), str(root / folder), *sys.argv[1:], *extra])
            assert rc == code, rc
            return json.loads((root / folder / 'results.json').read_text())
        result = check('all', 2)
        assert [c['result'] for c in result['checks']] == ['pass', 'violation', 'violation', 'unreached']
        assert result['graph']['distinct'] == 4 and result['graph']['queue'] == 0
        assert result['runs']['TooSmall']['trace_states'] == 4
        assert result['runs']['BadInitial']['trace_states'] == 1
        (root / 'checks.json').write_text(json.dumps(rows[:2]))
        assert check('bad', 1)['checks'][1]['result'] == 'violation'
        (root / 'checks.json').write_text(json.dumps(rows[:1]))
        assert check('good', 0)['checks'][0]['result'] == 'pass'
        stack = check('expanded-stack', 0, '--stack-mb', '16')
        assert stack['command'][5:7] == ['-Xss16m', 'tlc2.TLC']
        assert stack['graph']['distinct'] == 4 and stack['checks'][0]['result'] == 'pass'
        # Multiple scenarios can exercise one property. Each probe must run, the property runs once.
        (root / 'checks.json').write_text(json.dumps(rows[:1] + [dict(rows[0], unreached='NotZero')]))
        combined = check('shared', 0)
        assert len(combined['checks']) == 2 and set(combined['runs']) == {'TypeOK', 'NotDone', 'NotZero', 'InRange'}
        sys.path.insert(0, str(CHECK.parent))
        from check import read_checks
        for extra in [rows[0], dict(rows[0], unreached='NotZero', option=1)]:
            (root / 'checks.json').write_text(json.dumps(rows[:1] + [extra]))
            try:
                read_checks(root)
            except ValueError:
                pass
            else:
                raise AssertionError('Expected duplicate or cross-option reuse to be rejected')
        (root / 'checks.json').write_text(json.dumps(rows[:1]))
        (root / 'Model.tla').write_text(SPEC.replace('x \\in 0..3', 'x \\in 0..2'))
        assert check('type', 2)['checks'][0]['result'] == 'error'
        print('TLC adapter checks passed')


if __name__ == '__main__':
    main()
