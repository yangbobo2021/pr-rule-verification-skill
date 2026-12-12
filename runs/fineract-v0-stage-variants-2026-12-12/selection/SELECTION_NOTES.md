# Selection notes

The budget is three frozen candidates per owning PR. PR #1933 shares three slots across E3-05 and E3-07. The choices use the feature descriptions, changed code and contemporaneous tests in the packet.

## PR #5776 · Working capital datatables

**Selected** `E3-01-R01`, `E3-01-R06`, `E3-01-R14`. Creating and finding each registered entity, mutating a chosen entry while preserving siblings, and respecting the loan's office scope cover different outcomes. The sibling-row expectation and the out-of-office expectation extend the supplied assertions through the documented API contract.

Re-registration (`R09`) has strong direct evidence for listing visibility and shares the listing observation with `R01`. The tests leave preservation of populated tables across deregistration open. Single-row uniqueness and CRUD (`R04`–`R05`), row reads and bulk deletes (`R07`–`R08`), and schema metadata and protection (`R02`–`R03`, `R10`, `R12`–`R13`) warrant focused checks. Entry isolation and office boundaries took precedence because they protect existing records during reads and writes. The exact reserved foreign-key validation response remains open. Removing registration by deletion (`R11`) has a narrower listing outcome, and product addressing (`R15`) uses the same entry lifecycle selected for both entity types.

## PR #6078 · Partitioned standing instructions

**Selected** `E3-02-R01`, `E3-02-R06`, `E3-02-R03`. The selection covers transfer durability after a failure, completeness across pages after the due set changes, and duplicate prevention across repeat runs. The same-date claim contract covers overlap explicitly. The supplied tests exercise the no-claim outcome through stubs.

The failed attempt's durable diagnostic (`R02`) is a valuable audit check alongside balance isolation. Same-source sequencing and priority when funds are scarce (`R04`–`R05`) are important separate checks. The scheduler fixtures give stronger evidence for payment survival and page completeness than for comparing explicit priority levels. Lock replay, unlimited skips and visible infrastructure failure (`R07`–`R10`) extend the failure-path coverage. Empty runs, business-date and recurrence rules, amount resolution, partial transfers and timestamps (`R11`–`R18`) preserve important behavior. The material leaves the off-schedule catch-up policy and dues clock when tenant dates diverge open, along with percentage-fee optimization and recovery if failure-history persistence itself fails.

## PR #5102 · Equal-amortization re-aging

**Selected** `E3-03-R03`, `E3-03-R07`, `E3-03-R18`. The payable-interest cutoff and installment rounding use two slots because they detect different financial errors at posting. A wrong interest cutoff can still yield evenly split installments, and correct transferred balances can still be split incorrectly. Replay takes the third slot because the ticket requires an already-posted re-age to reflect a later correction to prior transactions. That requirement supplies the expected result, with no changed end-to-end assertion for payment-triggered replay in the packet.

Full-interest selection (`R04`) is a strong parallel check for the other option and would add a second cutoff at initial posting. The amounts and rounding rule `R07` already applies across both options. Eligibility, dates, term interest, historical payments, down payments, multiple disbursements, and chargebacks before or after re-aging (`R01`–`R02`, `R05`–`R06`, `R08`–`R13`, `R17`) are useful as separate cases. Later refunds, payoff, and Buy Down Fee (`R21`–`R24`) have direct scenario evidence. The replay requirement in the ticket specifically covers changes to the history used to create the original re-age. Undo and N+1 replay (`R19`–`R20`) need clearer ordering and amount expectations. Earlier charge allocation (`R14`) has direct installment assertions. Future-charge waiver and non-interest-bearing charge allocation (`R15`–`R16`) have conflicting or incomplete contemporary evidence and need a policy decision.

## PR #4885 · Savings accruals

**Selected** `E3-04-R04`, `E3-04-R07`, `E3-04-R09`. The three checks cover the daily amount, the new overdraft ledger treatment, and accounting continuity on an unchanged sequential rerun. The rerun expectation comes from the existing-date checks and journal ID tracking. The changed tests exercise one run per fixture.

Scheduler setup and eligibility (`R01`–`R02`) would add a job-entry and a filtering check. The catch-up test (`R03`) accepts two record counts and gives no date-by-date assertions, so the daily monetary oracle received priority. The overdraft amount example (`R05`) uses the same nominal rate for both rate settings. Positive-interest GL mapping (`R06`) is directly asserted and would be a useful complementary ledger check. Default-account fallback (`R08`) needs the default GL identities and a resolution of the conflict between the description and the visible missing-mapping guard. Exact accrual boundaries, rounding across periods, and correction and partial-failure recovery remain open.

## PR #1933 · Savings interest posting cutoff

**Selected** `E3-07-R06`, `E3-07-R11`, `E3-07-R14`. These jointly check the write-date gate, the effect of omitting older rows on calculated interest, and the later correction of an already-effective posting when a backdated write is allowed. The rejection is directly tested. Financial equivalence and correction rely on the feature's optimization and compatibility requirements together with the contemporaneous calculation and reposting paths.

`E3-05-R02`, `E3-05-R05` and `E3-05-R10` closely parallel the chosen promises. The E3-07 rules specify the direct deposit rejection, the financial result of the filtered calculation, and the effective posting and reversal after correction. The opt-out, grace boundary and null-date migration cases (`E3-05-R01`, `R03`–`R04` and `E3-07-R05`, `R07`–`R08`) are valuable entry and configuration checks. The posting-date field and standalone calculation (`E3-05-R06`–`R07`, `E3-07-R10`) are useful observable checks, with the fixture primarily asserting field presence and one unchanged summary. Funds, totals, ordinary repeat posting, journals, and cutoff checks on adjacent operations (`E3-05-R08`–`R09`, `R11`–`R17`, `E3-07-R09`, `R12`–`R13`, `R15`) need dedicated cases. Open boundaries include overdraft-only or reversed postings, when migrated accounts first acquire a cutoff, grace-setting lifetime, undated and scheduled posting with an existing cutoff, and the effect of a correction on previously transferred interest or tax.

## PR #4886 · Savings interest posting adjustments

**Selected** `E3-06-R02`, `E3-06-R04`, `E3-06-R06`. The checks cover mixed-period monetary amounts, the resulting receivable journal, and the distinct regular and overdraft transactions on a repeat run. The ledger outcome and the repeat behavior derive from the description and changed source. The integration assertions cover the booked transaction amounts.

The mixed-period first-run counts (`R01`) are directly tested and share the triggering operation with `R02`. Single-sign periods (`R03`) add useful coverage of one applicable posting type. Compatibility for products without an Interest Receivable mapping (`R05`) is an explicit promise. The changed fixtures all supply the mapping, and the selected mapped-account journal gives a concrete GL role and amount. The treatment of missing supporting mappings, actual account closure or manual posting, and changed histories or interrupted posting remains open.

## PR #4904 · Reversal of savings accruals

**Selected** `E3-07-R01`, `E3-07-R02`, `E3-07-R03`. The sequence checks invalidation at the balance-changing write, replacement when a later run processes an affected date, and single recognition after an active accrual exists again. Immediate reversal has direct test evidence. Later-run expectations come from the change's stated purpose and the period-end logic in the diff.

Preserving an accrual's identity when only its derived overdraft amount changes (`R04`) is useful for a narrower calculation path. The selected checks cover dates and amounts on active account history. The later-run evidence leaves open how affected periods are revisited, how the existing-date guard treats reversed rows, and whether a recalculated zero amount creates a row. The full scope across cutoff settings, other balance-changing operations and ledger reversal timing also remains open.
