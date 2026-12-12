# Reference merge for PRs #1933 and #4904

PR #1933 has **8 rules and 7 pending questions**. PR #4904 has **1 rule and 3 pending questions**. The PR #1933 diff, feature description and commit file are byte-identical across E3-05 and E3-07. Each merged rule has one owner. Evidence points to physical lines in the named sample's local source file. The duplicate sample supplies independent draft interpretations of the same source.

## Draft traceability

| Draft | Decision and destination |
| --- | --- |
| E3-05-D01 | Merged the tenant's default and mode selection into PR-1933-R01. Moved the full-history and no-date calculation fallback to PR-1933-R02. |
| E3-05-D02 | Merged the covered command dates, rejection, and cutoff boundary into PR-1933-R01. Moved the disagreement about equal-day wording to PR-1933-Q01. |
| E3-05-D03 | Grouped default, positive days, zero days and disabled allowance in PR-1933-R01. Put the matching inclusive history window in PR-1933-R02 and the allowance lifecycle in PR-1933-Q02. |
| E3-05-D04 | Retained in PR-1933-R03. Added the shared deposit mapper's DTO behavior and narrowed customer-visible coverage to the supported savings response. Moved migration, reversal-only and term-deposit endpoint gaps to PR-1933-Q04. |
| E3-05-D05 | Split across PR-1933-R03 for the date and PR-1933-R04 for calculation versus posting and the minimum-balance assertion. The fixture does not establish whole-summary equality for every calculation. |
| E3-05-D06 | Split persisted balances and history into PR-1933-R02, monetary posting effects into PR-1933-R04, and charge outcomes into PR-1933-R06. Moved exact once-only tallying and numeric parity at the boundaries to PR-1933-Q06. |
| E3-05-D07 | Folded active status, blocking, as-of chronology and transfer-undo restrictions into PR-1933-R01. Retained held funds, minimum required balance, hold chronology and release effects in PR-1933-R05. |
| E3-05-D08 | Merged with E3-07-D06 as PR-1933-R07. |
| E3-05-D09 | Merged with E3-07-D09 as PR-1933-R08. This covers explicit full-history routing. The date policy beyond the shown gate remains PR-1933-Q03. |
| E3-07-D01 | Retained as PR-4904-R01. Grouped the withdrawal and deposit variants, the three sides of the date boundary and immediate observation in one rule. Included the narrow effect of excluding accruals from a daily-balance copy. |
| E3-07-D02 | Merged with E3-05-D01 through D03 and the gate-related portions of D07 as PR-1933-R01. |
| E3-07-D03 | Merged the cutoff computation with E3-05-D06 as PR-1933-R02. Retained revisiting prior periods as a monetary check in PR-1933-R04. Moved exact numeric outcomes at overlapping and empty boundaries to PR-1933-Q06. |
| E3-07-D04 | Merged with E3-05-D04 and the timing portion of E3-05-D05 as PR-1933-R03. PR-1933-Q04 captures public coverage beyond the shared mapper and unclear marker transitions. |
| E3-07-D05 | Retained applicable credit, overdraft debit, withholding and the minimum-balance fixture in PR-1933-R04. Moved scheduled and undated posting to PR-1933-Q05 and the exact results of an unchanged rerun to PR-1933-Q06. |
| E3-07-D06 | Merged with E3-05-D08 as PR-1933-R07. |
| E3-07-D07 | Split available funds constraints into PR-1933-R05 and charges and waivers into PR-1933-R06. |
| E3-07-D08 | Split the as-of chronology check into PR-1933-R01 and hold and release requirements into PR-1933-R05. The release date's derivation remains PR-1933-Q03. |
| E3-07-D09 | Merged with E3-05-D09 as PR-1933-R08. Left the universal exemption question in PR-1933-Q03. |

## Evidence decisions

- PR-1933-R01 combines a written requirement with configuration test expectations and a directly tested 403 deposit rejection. The action coverage and the comparison itself come from the call sites. The test does not establish successful acceptance of every equal-date command. The shared comparison is recorded in the rule and the public wording conflict stays in PR-1933-Q01. The same boundary supports transaction selection in PR-1933-R02, which is a different commitment from date eligibility.
- PR-1933-R02 is directly motivated by the feature description and supported by data selection, carried-balance and summary paths in the diff. The test named for running balance contains no balance assertion. The expectation that earlier activity still contributes follows from changing the calculation strategy while explicitly keeping the summary. Exact numeric parity, unchanged reruns and behavior for empty selections remain PR-1933-Q06.
- PR-1933-R03 is directly tested for a savings response after posting. The latest effective regular posting interpretation comes from the summary's date-selection code. PR-1933-R04 retains the directly asserted minimum-balance outcome at fixture scope, with credit, overdraft and withholding behavior supported by the preserved posting paths. The source does not demonstrate scheduled coverage or exact idempotence in cutoff mode.
- PR-1933-R05 through R08 are compatibility inferences from the business checks and calls preserved across changed transaction sources. Debit eligibility, linked charge records and the journal are separately observable. The established paths for the listed workflows support keeping their prior calculation behavior. The evidence does not settle a comprehensive date-gate policy for all transfers, adjustments, charges or administrative operations.
- PR-4904-R01 has direct requirement and withdrawal-test support. The withdrawal test reads history before another accrual run. Its predicate includes equality and its coverage assertion requires an affected record, but the test does not separately require an accrued record exactly on the transaction date. The shared helper supplies the deposit variant and the explicit equal-date comparison. The overdraft branch specifically excludes copying accruals, supporting that narrow check without assigning broader financial effects.
- PR-4904-Q01 preserves the gap between the broad balance-change wording and the full-history placement of the calls, including other pathways. PR-4904-Q02 preserves uncertainty about replacement accruals and zero closing balance because the two date sets in the new job condition have the same source. PR-4904-Q03 keeps ledger and numeric overdraft outcomes open. Immediate reversal belongs solely to PR #4904, while configuration and the savings posting cutoff belong to PR #1933.
- PR-1933-Q07 retains the unresolved change to the guarantor association argument. The packet does not establish its business meaning. Repository locks, lookup methods, fixture IDs, sample dates and amounts, changed scheduler helper waits and the global fixture's aggregate count do not supply distinct rule commitments. The limited-history undo helper and the interest-transfer lookup lack a shown call from the changed workflow. Unchanged adjacent event notifications and routine status or linkage lookups do not establish new business commitments.
