# 候选重复、修订候选与证据缺口

重复按候选条数统计。每条可追溯到同版同 PR 的保留候选。参考集修订候选不进入本轮分母。

## PR #1933

| 版本和候选 | 判定 | 说明 |
| --- | --- | --- |
| V2 [E3-05-R10](../fineract-rule-coverage-v2/candidates/E3-05.md#L94) | 待确认 | Repeat-period account and transaction idempotence, including an unchanged scheduled rerun, is not established by a same-date lookup. The rollup initializes from stored totals before visiting retained entries (Q06), and scheduler behavior remains Q05. |
| V2 [E3-07-R05](../fineract-rule-coverage-v2/candidates/E3-07.md#L37) | 确认重复 | Same fixture scope and full-summary equality at Calculate Interest. 对应保留候选 [E3-05-R03](../fineract-rule-coverage-v2/candidates/E3-05.md#L25)。 |
| V2 [E3-07-R07](../fineract-rule-coverage-v2/candidates/E3-07.md#L51) | 确认重复 | Same summary comparison in the existing minimum-balance fixture. 对应保留候选 [E3-05-R05](../fineract-rule-coverage-v2/candidates/E3-05.md#L45)。 |
| V2 [E3-07-R08](../fineract-rule-coverage-v2/candidates/E3-07.md#L58) | 确认重复 | Both default flags/values, trapDoor flags and fixture count are already contained in the retained configuration candidate. 对应保留候选 [E3-05-R09](../fineract-rule-coverage-v2/candidates/E3-05.md#L85)。 |
| V2 [E3-07-R09](../fineract-rule-coverage-v2/candidates/E3-07.md#L65) | 确认重复 | Same stored cash movement, cumulative principal and balance continuity with no other posting, fee or tax. The retained both-settings rule assumes no required marker, covers prior history, and works with the retained absent-marker candidate. 对应保留候选 [E3-05-R07](../fineract-rule-coverage-v2/candidates/E3-05.md#L65), [E3-05-R02](../fineract-rule-coverage-v2/candidates/E3-05.md#L16)。 |
| V2 精简版 [E3-05-R15](../fineract-rule-coverage-v2-compact/candidates/E3-05.md#L103) | 待确认 | PR-1933.diff:3582–3615 shows passing the tenant mode to the shared posting service. Equivalent scheduled results, including same history, balance, tax, journals and date, remain Q05/Q06. |
| V2 精简版 [E3-07-R06](../fineract-rule-coverage-v2-compact/candidates/E3-07.md#L50) | 确认重复 | The compatibility default, exact fixture fields/count and permissive polarity are covered by the retained configuration candidate. 对应保留候选 [E3-05-R01](../fineract-rule-coverage-v2-compact/candidates/E3-05.md#L5)。 |
| V2 精简版 [E3-07-R07](../fineract-rule-coverage-v2-compact/candidates/E3-07.md#L59) | 确认重复 | The unrelaxed deposit/withdrawal boundary rejection, deposit HTTP status/error and absence of a write are contained in the retained rejection candidate, including the shared withdrawal exception. 对应保留候选 [E3-05-R02](../fineract-rule-coverage-v2-compact/candidates/E3-05.md#L12)。 |
| V2 精简版 [E3-07-R08](../fineract-rule-coverage-v2-compact/candidates/E3-07.md#L68) | 确认重复 | The exact boundary and later-date outcomes for both savings operations, including a relaxed boundary, are already covered. 对应保留候选 [E3-05-R02](../fineract-rule-coverage-v2-compact/candidates/E3-05.md#L12), [E3-05-R03](../fineract-rule-coverage-v2-compact/candidates/E3-05.md#L19)。 |
| V2 精简版 [E3-07-R09](../fineract-rule-coverage-v2-compact/candidates/E3-07.md#L77) | 确认重复 | Preservation of earlier otherwise eligible deposits and withdrawals and their full-history processing is already covered. 对应保留候选 [E3-05-R01](../fineract-rule-coverage-v2-compact/candidates/E3-05.md#L5), [E3-05-R10](../fineract-rule-coverage-v2-compact/candidates/E3-05.md#L68)。 |
| V2 精简版 [E3-07-R10](../fineract-rule-coverage-v2-compact/candidates/E3-07.md#L86) | 确认重复 | Same shifted/unshifted tenant boundary and calculation window with disabled, null or zero handling. 对应保留候选 [E3-05-R03](../fineract-rule-coverage-v2-compact/candidates/E3-05.md#L19)。 |
| V2 精简版 [E3-07-R13](../fineract-rule-coverage-v2-compact/candidates/E3-07.md#L113) | 确认重复 | The savings summary publishes the latest active posting's date after posting, including both cited fixture reads. 对应保留候选 [E3-05-R08](../fineract-rule-coverage-v2-compact/candidates/E3-05.md#L54)。 |
| V2 精简版 [E3-07-R14](../fineract-rule-coverage-v2-compact/candidates/E3-07.md#L122) | 确认重复 | Same whole-summary comparison in the newly activated account fixture. 对应保留候选 [E3-05-R07](../fineract-rule-coverage-v2-compact/candidates/E3-05.md#L47)。 |
| V2 精简版 [E3-07-R15](../fineract-rule-coverage-v2-compact/candidates/E3-07.md#L131) | 确认重复 | Same existing minimum-balance fixture and equality with the date field excluded. 对应保留候选 [E3-05-R09](../fineract-rule-coverage-v2-compact/candidates/E3-05.md#L61)。 |
| V2 精简版 [E3-07-R18](../fineract-rule-coverage-v2-compact/candidates/E3-07.md#L158) | 确认重复 | The retained withdrawal eligibility and incremental totals candidates already cover carried funds, holds, minimums and a fee as its own effective debit in the withdrawal balance. 对应保留候选 [E3-05-R11](../fineract-rule-coverage-v2-compact/candidates/E3-05.md#L75), [E3-05-R12](../fineract-rule-coverage-v2-compact/candidates/E3-05.md#L82)。 |
| V2 精简版 [E3-07-R19](../fineract-rule-coverage-v2-compact/candidates/E3-07.md#L167) | 确认重复 | The three named transactions, journaled reversals and no duplicate journals are a subset of the retained four-operation candidate. 对应保留候选 [E3-05-R14](../fineract-rule-coverage-v2-compact/candidates/E3-05.md#L96)。 |
| V2 精简版 [E3-07-R20](../fineract-rule-coverage-v2-compact/candidates/E3-07.md#L176) | 确认重复 | The same scheduled-versus-manual cutoff parity is already asserted by the retained candidate. The mode dispatch supports an intent, with successful parity still unresolved under Q05. 对应保留候选 [E3-05-R15](../fineract-rule-coverage-v2-compact/candidates/E3-05.md#L103)。 |
| V2 精简版 [E3-07-R21](../fineract-rule-coverage-v2-compact/candidates/E3-07.md#L185) | 待确认 | Specifically promises ordinary undated manual calculation and posting through the current tenant date under either setting after the marker is populated. PR-1933.diff:485–500,2921–2935 compares the absent date before the ordinary/as-of branch; the permissive test does not establish the proposed restricted behavior (Q05). |

## PR #4885

| 版本和候选 | 判定 | 说明 |
| --- | --- | --- |
| V2 [E3-04-R07](../fineract-rule-coverage-v2/candidates/E3-04.md#L47) | 待确认 | PR-4885-original-description.txt lines 9–10 promises default routing, but PR-4885.diff lines 355–361 and 611–625 show missing Interest Receivable causes the ordinary overdraft-enabled savings product to be skipped; lines 78–84 use the dedicated GL routing. The candidate explicitly notes the conflict. PR-4885-Q01 keeps the actual fallback outcomes open. |
| V2 精简版 [E3-04-R08](../fineract-rule-coverage-v2-compact/candidates/E3-04.md#L47) | 待确认 | PR-4885-original-description.txt lines 8–10 promises default GL fallback. PR-4885.diff lines 355–361 and 611–625 show the implemented gate skips an overdraft-enabled usual savings product lacking the receivable mapping before calculation. The tested fixture provides the mapping. PR-4885-Q01 retains this conflicting expected outcome and unknown default account IDs. |
| V2 精简版 [E3-04-R12](../fineract-rule-coverage-v2-compact/candidates/E3-04.md#L71) | 参考集修订候选 | Adds nonconstant balance accrual and balance carry between periods. The PR's product-configuration requirement and the dated history, rates, calculation and minimum-balance inputs and closing-balance carry in PR-4885.diff lines 397–442 and 577–587 support that narrower outcome. Precise behavior across alternative settings is unresolved under PR-4885-Q03, especially because lines 390–395 use calculation and posting getters for the interval and compounding types. |

## PR #4886

| 版本和候选 | 判定 | 说明 |
| --- | --- | --- |
| — | — | 该组候选均直接进入逐条映射。 |

## PR #4904

| 版本和候选 | 判定 | 说明 |
| --- | --- | --- |
| V2 [E3-07-R02](../fineract-rule-coverage-v2/candidates/E3-07.md#L14) | 待确认 | Same-date replacement with corrected interest, including at zero closing balance, and successful rerun uniqueness remain Q02. Both date sets are derived from the same accessor (PR-4904.diff:7–25), and the test ends before rerunning the job (lines 141–164). |
| V2 精简版 [E3-07-R03](../fineract-rule-coverage-v2-compact/candidates/E3-07.md#L23) | 待确认 | Replacement on the same date with corrected earned interest and active-row uniqueness remains Q02. PR-4904.diff:7–25 derives both date lists from the same accessor; a reversed row returned by it blocks the absence guard. |
| V2 精简版 [E3-07-R04](../fineract-rule-coverage-v2-compact/candidates/E3-07.md#L32) | 待确认 | The zero-balance condition mentions a same-date reversed match but that match must also clear the apparently conflicting earlier absence check (PR-4904.diff:7–25, Q02). |

## PR #5102

| 版本和候选 | 判定 | 说明 |
| --- | --- | --- |
| V2 [E3-03-R09](../fineract-rule-coverage-v2/candidates/E3-03.md#L65) | 待确认 | FINERACT-2354-feature-description.txt:20 requires waiver while PR-5102.diff:1344–1472, 1518–1550, 3348–3476 and 3524–3601 shows later charges collectable. PR-5102-Q01 leaves the policy open. |
| V2 精简版 [E3-03-R09](../fineract-rule-coverage-v2-compact/candidates/E3-03.md#L53) | 待确认 | Written waiver at FINERACT-2354-feature-description.txt:20 conflicts with both installment collection fixtures and the July fee fixture in PR-5102.diff:1344–1472, 1517–1547, 3348–3476 and 3524–3598. PR-5102-Q01 leaves the governing outcome open. |

## PR #5776

| 版本和候选 | 判定 | 说明 |
| --- | --- | --- |
| V2 精简版 [E3-01-R21](../fineract-rule-coverage-v2-compact/candidates/E3-01.md#L145) | 参考集修订候选 | Explicitly adds rejection of row creation for a nonexistent parent and explains namespace isolation where the product and loan identifiers differ. The attached-table contract and ID-specific lookups support the scope in PR-5776.diff lines 1089–1102 and 1333–1347. PR-5776-Q03 leaves the outward failed-lookup response open. |

## PR #6078

| 版本和候选 | 判定 | 说明 |
| --- | --- | --- |
| — | — | 该组候选均直接进入逐条映射。 |
