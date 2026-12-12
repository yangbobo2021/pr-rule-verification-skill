# Selection notes

All seven candidate files matched the SHA-256 manifest. The selection uses three existing IDs per owning PR, including one shared budget for #1933 across E3-05 and E3-07.

## PR #5776

- E3-01-R03 and R04 would check that WC and term tables stay separate in listings, including after re-registration. Listing and definition deletion (R05) have direct scenario assertions. The budget went to the parent keys, schema protection and persisted entry updates.
- The single-row create, update and delete checks (R12 and R14) and the duplicate-create boundary (R13) are useful. The single-row key flags are already selected, and the entry-ID update adds behavior unique to the multi-row strategy. Multi-row insertion, retrieval and deletion (R15, R16, R18 and R19) cover other calls. The changed tests use one row per parent, leaving sibling and cross-parent outcomes with weaker fixture evidence.
- Ordinary schema changes (R06–R08), reserved names on create (R09) and diagnostic text presence (R11) have direct assertions. Reserved-column protection on a table already in use took priority. The intended PUT status for the generated parent column remains open given the 403 fixture and the contemporary comment about 400.
- Office scoping and parent isolation (R20 and R21) are important. The available tests use valid administrative fixtures. Exact behavior for out-of-hierarchy loans, nonexistent parents and a valid entry ID paired with another parent remains open.

## PR #6078

- R06 and R09 would check that a source stays in one partition and scarce funds reach urgent instructions first. The partitioner unit test supplies prebuilt account ranges and the reader fixture supplies presorted rows. The scheduler assertions for completed transfers across shrinking pages and rollback isolation carried more weight for this budget.
- R17 and R18 would check successful amounts and durable failed history independently of the transfer, including zero moved and diagnostic detail. The selected failure-isolation scenario already observes success and failure history multiplicity. The diagnostics and separate history-save failure (R19) remain useful additional checks.
- R11–R14 cover skip policy, fatal reader or infrastructure failures, and a second attempt after lock conflict. The unit policy checks are concrete, while a forced shared-destination race is absent. The same-date claim covers the distinct risk of executing a committed transfer a second time. Whether an unsuccessful periodic mandate can catch up after the business date changes remains open.
- R01–R05, R07 and R16 cover eligibility, worker date, recurrence, empty input and partial payments. Month-end recurrence and fee-aware partial transfers have direct fixtures. The refactor's main loss and duplication risks used the budget. The clock for as-per-dues loan installments when tenant date and business date differ, and fee headroom for percentage fees, remain open.

## PR #5102

- R05–R08, R11 and R17 cover earlier payments and credits, extra disbursements, fees, chargebacks and down payments. The selected cutoff checks cover the two modes and the selected schedule check covers how the new obligation is divided. Preserving an advance on a replaced row (R06) was a close additional check because totals alone can hide a lost payment allocation.
- R12–R16 and R18 follow the re-aged loan through chargebacks, refunds, accounting, buy-down fees and settlement. The post-re-age chargeback has direct evidence in both modes and adds a later lifecycle stage. The count, due dates and residuals of the replacement schedule took the third slot because they define the core result independently of the amount carried.
- R01 and R19–R22 cover cycle-date eligibility, reverse replay, N+1 adjustment, undo and charge-off. The requirements establish their importance. Exact replay and undo results and public-entry coverage at the maturity boundaries are limited in the packet.
- R09 and R10 conflict on future-due charges. The ticket calls for waiver and the fixtures collect them. The cutoff date for charge treatment and the intended disposition of those charges remain open, along with service behavior where interest recalculation is disabled.

## PR #4885

- R03–R05 and R09 would catch missing accrual transactions, incorrect daily counts and incorrect amounts. The direct assertions for positive savings and overdraft amounts are useful. The selected journal rules check both financial directions and the rerun check covers the separate risk of recognizing income or expense twice.
- R08 is an explicit fallback requirement for missing account mappings. The configured fixture establishes the mapped case, while the exact fallback accounts are unresolved and the diff shows a missing-mapping branch that skips processing. The evidence gives a clear purpose and leaves the precise journal outcome open.
- The job defaults and eligibility (R01 and R02), initial date range (R10), product calculation settings under a changing balance (R12) and failed-run behavior (R13) remain useful. Current-day inclusion, overdraft-only rate eligibility and persistence after a failed run are open. The due-date count accepts two outcomes and the changed tests use constant balances.

## PR #1933

- E3-05-R03 and E3-07-R10 would exercise the calendar-day relaxation. They are supported by the shared date computation and inclusive query. The changed test uses zero lookback, and valid bounds and the meaning of a one-time setting remain open. The default compatibility option, ordinary date gate and financial equivalence across modes used the shared budget.
- E3-05-R08 and E3-07-R13 would independently verify the exposed posting date. Presence is directly asserted, while which interest posting types count and what follows reversal remain open. E3-05-R07 and R09 and E3-07-R14 and R15 preserve exact summary comparisons in individual fixtures. The selected cross-mode check exercises a history with actual earlier balances and interest.
- E3-05-R10 covers the data loaded for calculation, and E3-05-R11 and E3-07-R18 check accepted writes and funds protection. The selected E3-07-R16 prioritizes running and ending balances and posted amounts over a query-window check alone. A new account with no history and an upgraded account with no stored date are still useful fixtures.
- Undo, holds, releases and dated posting (E3-05-R04–R06 and E3-07-R12), prior-period corrections (E3-05-R13 and E3-07-R17), journals and scheduler parity (E3-05-R14 and R15 and E3-07-R19 and R20) would check separate operations. Changed assertions do not exercise those modes. The intended scope for transfers and adjustments and the behavior of an undated ordinary post with an existing cutoff (E3-07-R21) remain open.

## PR #4886

- E3-06-R06 directly reflects the promise to preserve products without Interest Receivable. It was a close alternative to the mapped journal check. The new account selector and existing journal gate leave the exact unmapped debit and credit unresolved, and every changed fixture uses a mapped product.
- E3-06-R05 would check the ordinary savings ledger even in a mixed month. The selected journal rule directly addresses the new Interest Receivable routing. The exact debit at a zero or sign-changing posting balance still rests on the source branch.
- E3-06-R03 would check the overdraft row's running-balance sign, and R07 would check reprocessing with an existing posting of one type. The first is confined to one fixture. The second has code support for looking up postings by type and date, but no repeat run or correction fixture. Calendar boundaries, balance carried into a month and more than one sign change also remain open.

## PR #4904

- E3-07-R04 would target a replacement when the corrected period closes at zero. The diff gives an exact date match for the reversed accrual, but the selected general rerun check first verifies the amount and the replacement rule for a corrected period. Both depend on which accrual rows the existing-date guard considers. The integration test does not rerun the job.
- E3-07-R05 would check that recalculation does not copy an accrual when a derived overdraft amount differs. The domain change supports it and the fixture does not exercise it. The reversal boundary and the later accrual outcome took priority.
- The immediate reversal test uses a withdrawal under baseline configuration. The intended result for an eligible late deposit or withdrawal in cutoff mode, a fixture with an accrual exactly on the transaction date, and the matching ledger reversal and replacement remain open.
