# Frozen core rules

Selected candidate text is reproduced verbatim below. See selection.json for reasons.


### E3-05-R01
Owning PR: #1933

**Global configuration and compatibility.** On an installation with the migration defaults, global configuration exposes `allow-backdated-transaction-before-interest-posting` enabled with value `0` and `allow-backdated-transaction-before-interest-posting-date-for-days` disabled with value `0`. In the changed default-configuration fixture their IDs are 38 and 39 respectively, both have `trapDoor=false`, and both the expected and retrieved configuration lists contain 35 entries. With the first option enabled, a direct savings deposit or withdrawal that would have been valid under the prior business rules can still be placed before the last interest posting date and processed against the account's full history. Disabling that option enables the cutoff mode.

Evidence — Explicit compatibility promise in `PR-1933-feature-description.txt` line 1. The setting direction and full-history service branch are inferred from diff lines 24–46, 1709–1743, 1884–1915 and 2066–2076. The defaults are migration and test-fixture evidence at lines 3658–3662 and 3814–3846.

### E3-05-R02
Owning PR: #1933

**Deposit and withdrawal date eligibility.** For an otherwise valid direct savings deposit or withdrawal in cutoff mode on an account with a posted-through date, reject a transaction dated strictly before the effective cutoff. For the tested deposit, independently observe HTTP 403 and first error code `error.msg.savings.transaction.is.not.allowed`. A date equal to the effective cutoff or later passes this date gate. If the summary lacks a posted-through date, this gate imposes no date restriction. A rejected transaction produces no deposit or withdrawal in the account history and no corresponding balance change.

Evidence — Explicit backdating restriction in `PR-1933-feature-description.txt` line 1. Test lines 3759–3784 cover a deposit of 3000 one calendar day before the retrieved posting date after disabling configuration 38. The strict comparison, tenant-local date, absence of a cutoff, and validation before the deposit or withdrawal itself come from diff lines 485–500, 2430–2434 and 2815–2884. The withdrawal has the same domain rejection in the diff and no dedicated HTTP assertion in the packet.

### E3-07-R16
Owning PR: #1933

**Carry historical balances and interest through the cutoff.** Given the same account history and posting choices with no writes disallowed by the cutoff, run an eligible calculation or interest posting in cutoff and full-history modes. The balance brought forward includes the cumulative effects of transactions before the loaded range. The running and ending balances, earned interest and posted amounts agree for that history. Prior effective entries remain represented exactly once in account and cumulative posting totals. An effect already included in the brought-forward balance must not be added again as a cutoff-day transaction.

**Evidence**

Inference from the feature's promise to use the existing summary to calculate over fewer transactions, PR-1933-feature-description.txt:1. PR-1933.diff:823–827, 876–903, 1003–1025, 1078–1120, 1716–1748, 2141–2165, 2216–2261 and 2329–2332 describe summary inputs, balance replay and the inclusive history window. No changed assertion compares a nontrivial balance across modes. See G7.

### E3-04-R06
Owning PR: #4885  
Evidence: Explicit accounting requirement and test assertions

When the job recognizes interest owed on a positive savings balance, the posted accrual has linked journal entries, a debit to the product's standard Interest on Savings expense account and a credit to the product's standard Interest Payable liability account. An observer can check each leg independently by account ID and direction on the same savings transaction. The positive fixture checks entries returned for `S` plus the ID of the first returned accrual. The processor passes the transaction amount to both legs, supporting equal debit and credit amounts at the recognized interest amount. [PR description, lines 9–10](PR-4885-original-description.txt#L9-L10) · [Diff, processor account roles and amount, lines 64–77](PR-4885.diff#L64-L77) · [Diff, fixture account configuration, lines 941–958](PR-4885.diff#L941-L958) · [Diff, linked-journal and account assertions, lines 973–995](PR-4885.diff#L973-L995)

### E3-04-R07
Owning PR: #4885  
Evidence: Explicit accounting requirement and test assertions

When the job recognizes interest due from an overdraft on a periodic-accrual savings product with a configured Interest Receivable asset account and Overdraft Interest Income account, the posted accrual has linked journal entries. It debits the configured Interest Receivable account and credits the configured Overdraft Interest Income account. An observer can check each leg independently by account ID and direction on the same savings transaction. The overdraft fixture checks entries returned for `S` plus the ID of the first returned accrual. The processor passes the same positive transaction amount to both legs. [PR description, lines 9–10](PR-4885-original-description.txt#L9-L10) · [Diff, processor account roles and amount, lines 65–85](PR-4885.diff#L65-L85) · [Diff, product payload field, lines 1318–1329](PR-4885.diff#L1318-L1329) · [Diff, overdraft accounting fixture and assertions, lines 1014–1076](PR-4885.diff#L1014-L1076)

### E3-04-R11
Owning PR: #4885  
Evidence: Inference from periodic accrual and explicit source deduplication

After a successful run has posted an unreversed accrual on a savings account for a given period-end date, rerunning without changes must leave its accrual count, amounts and journal entries unchanged through that date. When the business date advances and a later eligible period ends, the next run can recognize the later period and leave prior accrued dates intact. This rule is scoped to sequential runs with unchanged prior history. [PR description, lines 7–9](PR-4885-original-description.txt#L7-L9) · [Diff, existing transaction IDs, lines 381–388](PR-4885.diff#L381-L388) · [Diff, dated accrual history, replay check and journal posting, lines 437–457](PR-4885.diff#L437-L457) · [Diff, accrual history accessor, lines 561–563](PR-4885.diff#L561-L563)

### E3-06-R01

Owning PR: #4886

**Conditions and trigger.** An active savings account allows overdraft and its product has an Interest Receivable mapping. Run `Post Interest For Savings` for a due monthly period. The tested product uses accrual accounting and daily balances, with annual compounding. Its business date is March 1 for February's posting.

**Expected result.** On the monthly posting date, show both a savings interest posting and an overdraft interest posting when the period had both an interest-earning positive balance and an interest-bearing negative balance. Each type occurs exactly once in the tested monthly period. This holds whether the last pre-posting balance is positive or negative. When February has only the interest-earning positive balance, the expected counts are one savings posting and zero overdraft postings. When it has only the interest-bearing negative balance, the counts are zero savings postings and one overdraft posting.

**Evidence.** The positive-ending mixed period is explicit in the description. All four count pairs are asserted. The calculation creates separately marked periods, and the posting loop checks the posting date against the requested cutoff. [Description, line 8](PR-4886-original-description.txt#L8), [test count pairs, lines 814–817, 869–872, 939–941 and 1007–1009](PR-4886.diff#L814), [calculation, lines 410–455](PR-4886.diff#L410), [date cutoff, lines 335–354](PR-4886.diff#L335)

### E3-06-R02

Owning PR: #4886

**Conditions and trigger.** Post interest for the configured monthly, daily-balance account in E3-06-R01. In the test fixtures, each nonzero balance is constant from its transaction date through the day before the next change or March 1, whichever comes first.

**Expected result.** The savings posting amount uses the positive balance, savings annual rate and elapsed days on that basis. The overdraft posting amount uses the magnitude of the negative balance, overdraft annual rate and elapsed days on that basis. Calculate each amount independently from its own eligible balance and duration. For the tested intervals, the amount equals principal × (configured annual percentage ÷ 100) × (elapsed days ÷ configured days-in-year), using the test helper's `DECIMAL64` intermediate precision and currency decimal scale with `HALF_EVEN` rounding.

| February balance history | Savings posting amount basis | Overdraft posting amount basis |
| --- | --- | --- |
| Deposit 10,000 on February 1 | 10,000 × days from February 1 to March 1 | No posting |
| Withdraw 10,000 from zero on February 1 | No posting | 10,000 × days from February 1 to March 1 |
| Deposit 10,000 on February 1, withdraw 20,000 on February 16 | 10,000 × days from February 1 to February 16 | 10,000 × days from February 16 to March 1 |
| Withdraw 10,000 from zero on February 1, deposit 20,000 on February 16 | 10,000 × days from February 16 to March 1 | 10,000 × days from February 1 to February 16 |

**Evidence.** The four amount examples are test assertions. The rate, day-count and rounding relationship comes from the test helpers. The helpers take the rates and day-count basis from the product fixture. [Positive-only, lines 773–811](PR-4886.diff#L773), [negative-only, lines 827–864](PR-4886.diff#L827), [positive to negative, lines 882–936](PR-4886.diff#L882), [negative to positive, lines 951–1004](PR-4886.diff#L951), [product and formula helpers, lines 1030–1060](PR-4886.diff#L1030), [product helper settings and accessors, lines 1133–1166](PR-4886.diff#L1133)

### E3-06-R04

Owning PR: #4886

**Conditions and trigger.** The scheduler posts a new overdraft-interest transaction for a savings product configured for accounting with Interest Receivable and the applicable debit accounts.

**Expected result.** The journal credits the product's Interest Receivable account for the overdraft-interest amount, including for an account that recovered to a positive balance in the month. The matching debit uses Savings Control when the posting transaction's running balance is positive, and Overdraft Portfolio when it is zero or negative. Both entries carry the posted amount and transaction date, and refer to that savings transaction.

**Evidence.** Using Interest Receivable for overdraft posting is explicit. The credit side, debit branches and linked entry pair come from the write and batch journal changes. The running balance source and exact zero boundary are implementation-derived. [Description, line 7](PR-4886-original-description.txt#L7), [product mapping, lines 535–578](PR-4886.diff#L535), [account selection, lines 584–610](PR-4886.diff#L584), [credit and debit entries, lines 650–674](PR-4886.diff#L650)

### E3-07-R01
Owning PR: #4904

**Immediately reverse affected accruals.** On an accrual-based savings account with posted accruals, when an accepted deposit or withdrawal changes the balance effective on date D within an already accrued interval, transaction history immediately marks each previously active accrual dated on or after D as reversed, including D. If eligible accruals existed, history shows at least one such reversed accrual. This is observable after the savings write and before a second accrual run. Eligibility of the savings write and reversal of accruals after acceptance are separate decisions.

**Evidence**

Explicit affected-period promise in PR-4904-original-description.txt:5–7. Direct withdrawal assertions and date comparison in PR-4904.diff:126–164. The deposit extension and type/date scope are supported by PR-4904.diff:40–74. Application to accepted deposits and withdrawals in either backdating mode is inferred from the unqualified balance-change promise and the purpose of accepted dates in PR-1933-feature-description.txt:1 and PR-1933.diff:485–499. See G1.

### E3-07-R02
Owning PR: #4904

**Preserve accruals before the balance change.** Given an active accrual earlier than D on the same account, after an accepted late deposit or withdrawal dated D the earlier accrual retains its active status. In transaction history, the set of affected accruals consists of accrual transactions dated on or after D.

**Evidence**

Direct assertion for the earlier-date arm of the withdrawal test, PR-4904.diff:146–160. The deposit and accrual-only generalization is supported by PR-4904-original-description.txt:7 and PR-4904.diff:40–74.

### E3-07-R03
Owning PR: #4904

**Reaccrue the corrected period.** When an affected period-end accrual has been reversed, the balance change is reflected in the account history, there is no active accrual for that end date, and the period otherwise qualifies, rerun savings accruals. The rerun records an active accrual at that period's end date for the absolute interest earned on the corrected history and retains the old row as reversed. An active accrual already covering the same period-end date prevents an additional active accrual there.

**Evidence**

Inference from the adjustment purpose in PR-4904-original-description.txt:5–7, the reversal in PR-4904.diff:68–74 and the period calculation, existing-date guard and accrual construction in PR-4904.diff:7–25. The integration test ends at immediate reversal, PR-4904.diff:141–165. See G2.

### E3-03-R02
Owning PR: #5102  
Basis: Test assertions and option semantics confirmed by the changed calculator.

**Payable interest to the effective date.** For an eligible interest-bearing loan using payable equal amortization, post re-age. The re-age principal is the pre-operation outstanding principal and the re-age interest is the unpaid interest payable through the transaction date, including amounts restored to those components by prior chargeback where applicable. At the new maturity the aggregate unpaid principal and interest separately equal their respective pre-operation values measured on the transaction date. The new term adds no ordinary time-based interest beyond the selected pool. In the basic EUR fixture the two moved components are 83.57 and 0.71 and the total is 84.28. [Diff 473–490, 544, 5307–5314, 5331–5359, 5503–5510, 5922–5943, 6064–6082, 6143–6161, 6216–6234, 6289–6307](PR-5102.diff#L5307).

### E3-03-R03
Owning PR: #5102  
Basis: Test assertions and option semantics confirmed by the changed calculator.

**Full interest to original maturity.** For an eligible interest-bearing loan using full equal amortization, post re-age. The re-age principal and interest equal the outstanding principal and all unpaid interest through the pre-re-age maturity, each measured separately. The new maturity preserves those two amounts and the new term adds no ordinary time-based interest beyond the selected pool. In the basic EUR fixture the moved components are 83.57 and 1.51 and the total is 85.08. A direct calculator test also asserts both balances with no preceding repayment and recalculation disabled in its fixture, while exercising the calculator directly. [Diff 2524–2549, 5307–5314, 5331–5359, 5503–5510, 5774–5799, 5838–5884, 5981–6003](PR-5102.diff#L5307).

### E3-03-R04
Owning PR: #5102  
Basis: Test assertions, with arithmetic and date relationships supported by the scheduler.

**Replacement installment count, dates and rounding.** When an accepted equal-amortization request supplies a start date, count and frequency, the replacement regular installments number exactly the requested count. The first replacement is due on the start date and later due dates advance at the requested frequency. Total due for the non-final replacements is equal at currency precision, accounting for the component split. The final row absorbs the currency residuals so the sum for each moved component equals the amount due for that component. Historical and preserved paid rows can add to the displayed count. The running principal balance falls by each row's principal and reaches zero at the end of the amortization. In the basic payable fixture six replacements are due monthly on April 1 through September 1, with five dues of 14.05 and one of 14.03. Full has six at 14.18 with different last principal and interest. The fixtures also exercise four and eight monthly replacements without interest. [Diff 159–178, 285–307, 328–348, 474–490, 2526–2542, 5024–5058, 5290–5304, 5363–5396, 5427–5449](PR-5102.diff#L5363).

### E3-01-R02
Owning PR: #5776

After a valid datatable is created, its column metadata exposes the generated parent column named `wc_loan_id` for `m_wc_loan` and `wc_product_loan_id` for `m_wc_loan_product`. In a single-row datatable the column exists and reports primary key true, unique true, and indexed true. In a multi-row datatable the column exists and reports primary key false, unique false, and indexed true.

**Evidence.** Test assertions C76716–C76719 at lines 803–829, with metadata looked up by the exact column name and checked for presence and flags at lines 291–325. The entity definitions specify the generated names at lines 96–101. The tests pass the strategy explicitly at lines 245–251 and 622–635. The create API separately documents the default single-row strategy at lines 1166–1168.

### E3-01-R10
Owning PR: #5776

When a caller updates an existing WC loan or WC loan product datatable, the reserved names `id` and the table’s generated parent column are protected against each of three requests. Adding a custom column under a reserved name, renaming an ordinary custom column to a reserved name, and dropping a reserved name each fail independently. For the tested PUT bodies that omit `apptableName`, each operation returns HTTP 400 for `id` and HTTP 403 for the applicable parent column. The intended status for the parent column remains an open contract decision.

**Evidence.** Assertions and the contemporaneous status comment in C76736–C76737 at lines 1013–1044. The separate operation requests are at lines 434–456, their bodies at lines 637–664, and the exact status assertion at lines 577–579. The deserializer checks the parent column only when it can resolve an entity from the request and otherwise builds a reserved-name list containing `id` at lines 39–88.

### E3-01-R17
Owning PR: #5776

Given an existing multi-row entry for either WC entity, updating the entry under its datatable, matching parent ID and entry ID succeeds. Reading the parent’s rows afterward includes the selected row with the replacement value. Selection by entry ID also implies that sibling rows keep their values.

**Evidence.** C76723 and C76725 update `col` from `10` to `77`, then assert a matching collection value at lines 862–865 and 895–898. The helpers use the returned entry ID for update and check a nonempty collection with a matching value at lines 520–548. Selection of the identified row follows from the one-to-many update API at lines 1297–1305. The tests contain one row per parent and check presence of the replacement value, with no sibling or subsequent by-ID update observation.

### E3-02-R08
Owning PR: #6078

**Page through a shrinking due set without missing a transfer.** In a worker partition, the first read opens at the beginning of the active candidate set in its inclusive account range. Subsequent pages start strictly after the last `(priority, instruction id)` pair returned, so a prior page's committed transfers dropping out of the query do not cause the next page's instructions to be lost or repeated. The reader holds one page sized by the configured chunk size. An empty page returns end of input. Once a short page is consumed, repeated reads return end of input without another fetch. Across page boundaries each payable instruction that remains eligible has its own transfer and history outcome.

Evidence — explicit keyset promise, reader and query, the page-size-2 test returning urgent IDs 1 and 2 then low ID 3 before exhaustion, and the three same-source transfers across two pages. [C 26–30](PR-6078.commits.txt#L26), [D 750–755](PR-6078.diff#L750), [D 1138–1170](PR-6078.diff#L1138), [D 1723–1745](PR-6078.diff#L1723), [D 2453–2509](PR-6078.diff#L2453), [D 3456–3459](PR-6078.diff#L3456), [D 3549–3581](PR-6078.diff#L3549).

### E3-02-R10
Owning PR: #6078

**Transfer failures leave successful siblings committed.** At scheduler execution, a worker attempts each payable and claimable mandate in a healthy chunk, with claims, transfers and corresponding successful history committed together. If a write raises a skippable instruction exception, the writer propagates it and stops the original chunk at the failure. The chunk rolls back and failed work is isolated through single-instruction transactions, with no retry inside the failed chunk. Payable siblings that succeed on replay commit once, including those before and after the failure, and unaffected chunks and partitions can complete. At the end of a run with only skippable failures, a failed transfer leaves its source and destination unchanged by that transfer. Successful sources are debited once per completed transfer and a shared destination receives exactly the sum of completed credits. The job reads its chunk size from the partitioned-job properties, with default 100. A deployment can configure size 1 for per-instruction transactions. Worker concurrency is across partitions.

Evidence — explicit atomicity, replay and configuration promises, writer assertions for all healthy entries and early exit on exception, and scheduler tests for balances and completion. The same-chunk integration fixture requires partition size 1, chunk size 2 and funds that cover the first 300 payment from its source but leave too little for the next 200 payment. [C 32–59](PR-6078.commits.txt#L32), [C 75–84](PR-6078.commits.txt#L75), [D 720–745](PR-6078.diff#L720), [D 1612–1615](PR-6078.diff#L1612), [D 1757–1765](PR-6078.diff#L1757), [D 2613–2652](PR-6078.diff#L2613), [D 3402–3431](PR-6078.diff#L3402), [D 3456–3459](PR-6078.diff#L3456), [D 3512–3577](PR-6078.diff#L3512).

### E3-02-R15
Owning PR: #6078

**One committed execution per mandate and business date.** If the job is triggered again or runs overlap on the same business date, a mandate already successfully claimed and committed for that date does not debit, credit or append another outcome row. On a declined claim the execution reports false and the writer advances to the next instruction. If a previous attempt rolled back, its date claim rolls back too and a subsequent eligible attempt can claim it again.

Evidence — explicit idempotency promise, conditional date update, unit assertions for false with no funds/history calls and writer continuation after false. A scheduler-level concurrent claim is not asserted by these mocks. [C 61–66](PR-6078.commits.txt#L61), [D 1527–1541](PR-6078.diff#L1527), [D 1590–1615](PR-6078.diff#L1590), [D 2654–2667](PR-6078.diff#L2654), [D 3305–3321](PR-6078.diff#L3305).
