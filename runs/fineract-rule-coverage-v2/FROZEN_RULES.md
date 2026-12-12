# Frozen core rules

Selected candidate text is reproduced verbatim below. See selection.json for reasons.


### E3-05-R04
Owning PR: #1933

**Applicability and trigger.** Run ordinary Post Interest on an eligible active savings account with a posting due, including a first posting and a subsequent later posting when the account already has a cutoff. Ordinary posting uses the account’s posting schedule and does not require the user to supply an explicit “post as of” date. The rule also applies when the scheduled posting job performs the operation. Eligibility and transaction dates follow the product’s posting timing, including the existing savings interest posting-at-current-period-end setting.

**Expected result.** After posting, a fresh read of the savings account summary returns a non-null `interestPostedTillDate` equal to the transaction date of its latest non-reversed savings interest posting. A later eligible posting advances this date to the new posting date. The summary date follows the posted transaction date across both history settings.

**Evidence.** Direct non-null assertions after posting and rereading both newly activated account summaries (lines 3715–3719 and 3759–3763). The PR title (`PR-1933.commits.txt`, line 2), stated use of a cutoff and account summary (`PR-1933-feature-description.txt`, line 1), summary field comment/mapping and account summary reads support the inference about its meaning and successive postings (lines 2126–2129, 2238–2246, 2297–2303 and 2721–2742). The command checks an explicit business date within the “post as of” branch and otherwise uses ordinary posting. The shared service reads the current-period-end setting, uses the tenant’s date and passes posting timing to the domain calculation. The scheduler invokes the same service with `postInterestAsOn=false` and a null transaction date (lines 2921–2972, 2983–3016, 815–821 and 3598–3616).

**Implementation observation.** The direct command applies the cutoff validator to the extracted transaction date before checking the “post as of” flag. With a stored cutoff in restricted mode, the validator’s comparison requires a date. The scheduled route calls the shared posting method directly (lines 485–500, 2921–2935 and 3607–3613).

### E3-05-R06
Owning PR: #1933

**Applicability and trigger.** An account with a posted-through date has earlier savings activity contributing to its balance. Run Calculate Interest or Post Interest using the same eligible transaction history, calculation date, rates and posting settings under restricted mode and full-history mode. Compare only cases in which the activity is eligible under both settings.

**Expected result.** The interest earned for each applicable period and the newly posted interest amount and date agree across the two settings. Earlier activity contributes to the balance at the start of the retained calculation window. Independently read the posted transaction and the savings summary after posting. The credited transaction carries the correct amount, the summary’s `totalInterestPosted` includes that new credit exactly once and the account balance includes the same credit exactly once, with any applicable deductions applied separately.

**Evidence.** Inference from the feature description’s promise to iterate over fewer transactions using the existing summary (`PR-1933-feature-description.txt`, line 1). The retained transactions include the cutoff day, and the calculation uses the saved history to establish the starting balance before updating period and summary totals (lines 1000–1040, 1078–1095, 1716–1749 and 2329–2335). The diff distinguishes the posted transaction, aggregate interest and balance (lines 842–875, 2137–2146, 2216–2256 and 2986–3016). The default-mode summary tests observe the aggregate map, with no assertion for opt-in numerical parity.

**Implementation observation.** The restricted assembly branch loads the date slice or full history when the cutoff is absent. The full-history calculation uses the transaction collection, and the restricted branch initializes a balance from a loaded transaction and updates summary values incrementally (lines 1005–1040, 1716–1749 and 2216–2256).

### E3-07-R03
Owning PR: #1933

On a regular savings account with a stored interest-posting cutoff and the global `allow-backdated-transaction-before-interest-posting` option disabled, an otherwise valid deposit or withdrawal dated strictly before the effective cutoff must be rejected with HTTP 403 and code `error.msg.savings.transaction.is.not.allowed`. The effective cutoff is the stored interest-posting date when the relaxation option is disabled. A date equal to or after the effective cutoff passes this date check. Enabling the global allow option, or having no stored cutoff, removes this particular date restriction. Ordinary eligibility checks continue to apply.

**Evidence.** PR-1933-feature-description.txt line 1 explicitly describes the restriction and the global option that preserves backdating. `ClientSavingsIntegrationTest.testSavingsBackedDatedTransactionsNotAllowed` posts interest, disables configuration 38, submits a deposit dated one day before the returned cutoff and expects both the HTTP status and error code, in PR-1933.diff lines 3759–3784. The exact inclusive boundary, the absence of a stored cutoff and the extension to withdrawals are inferred from the shared validator and write entry points at lines 24–29, 485–500, 2430–2435, 2815–2846 and 2858–2884.

### E3-04-R06
Owning PR: #4885

**GL recognition of overdraft interest.** On an overdraft-enabled periodic-accrual product with a configured **Interest Receivable** asset GL account and an overdraft interest income GL account, after the job creates an overdraft-interest accrual, retrieving the journal entries for that transaction by its savings transaction reference must return entries containing both a debit to the configured **Interest Receivable** asset and a credit to the configured **Overdraft Interest Income** GL account. Each leg recognizes the same amount as the savings accrual.

**Evidence.** The description assigns negative accruals the new accounting account when configured (line 10). `SavingsAccrualAccountingIntegrationTest.testNegativeAccrualPostsCorrectJournalEntries` sets the named mappings and checks a nonempty journal result and both directions and account IDs for the first returned accrual by `S<id>` (diff lines 1014–1035, 1054–1076). `SavingsProductHelper.build` sends `interestReceivableAccountId` for periodic accrual (lines 1318–1329). The requirement applies at the transaction level per the description. The equal amounts are inferred from both calls using the accrual amount and reference in `AccrualBasedAccountingProcessorForSavings` (lines 78–84). The processor routes on signed interest supplied separately from the stored amount (lines 64–84, 443–451).

### E3-04-R07
Owning PR: #4885

**Default accounting when the dedicated mapping is absent.** For an otherwise qualifying ordinary savings account whose periodic-accrual product uses overdraft and has usable default accounting mappings but omits the dedicated Interest Receivable mapping, run the job for a period with earned overdraft interest. The job must still persist the accrual and recognize it in journal entries routed through the default accounting accounts. The optional mapping determines the destination for recognition. Its absence does not remove the accrual.

**Evidence.** Explicit fallback promise in `PR-4885-original-description.txt` lines 9–10. The configured overdraft test and product helper identify the optional destination as the Interest Receivable asset (diff lines 1014–1035, 1058–1076, 1318–1329). The description establishes posting via default accounts. The packet does not identify the exact fallback GL IDs. **Implementation observation:** The service skips ordinary savings deposit accounts when the product allows overdraft and the query found no Interest Receivable mapping, before examining the sign of the interest or constructing transactions (lines 355–370, 611–627). The visible overdraft journal branch directly requests Interest Receivable and Income from Interest (lines 78–84). No changed test exercises absence of the mapping on an overdraft-enabled product.

### E3-04-R08
Owning PR: #4885

**Catch-up and rerun without duplicate recognition.** When an eligible active account first receives accrual processing after it was already active and earning interest, the job must cover due periods from activation through the current cutoff. Rerun successfully on the same cutoff with unchanged inputs and existing unreversed accruals, or advance the cutoff and run again. Every newly due eligible period end must receive one accrual. For the same account and already recognized period end, the existing accrual must remain the only accrual and its journal recognition must not be repeated.

**Evidence.** Inference from the job's accrual-posting purpose (description lines 5–9), the test's first run after ten days with past accruals in transaction history (diff lines 1215–1249), and explicit date de-duplication and journal posting using existing transaction IDs (lines 364–370, 384–388, 437–457). The migration gives the per-account `accrued_till_date` a null default (lines 849–852). The job starts from activation when the stored date is null and otherwise uses the stored date. **Implementation observation:** Despite saving this marker, the new service assigns it `fromDate` and does not advance that variable as it processes periods (lines 437–457). The candidate concerns observable records and journals. No changed test establishes cursor-advance timing, behavior after failure, or concurrent runs.

### E3-06-R01
Owning PR: #4886

For a savings account that allows overdraft and has Interest Receivable configured, the first successful run for a monthly posting period exposes one savings-interest transaction for any eligible nonzero savings interest and one overdraft-interest transaction for any eligible nonzero overdraft interest. When only savings interest is due, the counts are one savings and zero overdraft. When only overdraft interest is due, the counts are zero savings and one overdraft. When both are due from the month's positive and negative balances, the counts are one of each with either a positive or negative ending balance. Count each type in the account's transaction history on the scheduled posting date. For the tested February period posted by `Post Interest For Savings` at the start of the next period, both counts are for March 1.

**Evidence.** [Original description](PR-4886-original-description.txt) lines 7–8 explicitly promises both types for an overdrawn month that ends positive. `SavingsInterestPostingTest` adds transaction-history counts for positive only, negative only, positive to negative and negative to positive at diff lines 814–817, 869–872, 939–941 and 1007–1009. The fixture uses accrual-based accounting with monthly posting, daily-balance calculation, annual compounding and an overdraft rate (lines 1030–1041). The posting-date setting is passed through both calculation paths in `SavingsAccountInterestPostingServiceImpl.calculateInterestUsing` (lines 410–455). The tests establish the next-period date, and the promise of distinct types concerns the posting on the applicable date.

### E3-06-R05
Owning PR: #4886

For an existing savings product without an Interest Receivable mapping, an eligible scheduled interest posting continues to succeed with its prior transaction dates, types and amounts for equivalent account history and product settings. It continues to use its prior accounting treatment. Where the previous scheduler used the configured Savings Control and Interest on Savings pair, the posting yields a credit to Savings Control and a debit to Interest on Savings for the posted amount.

**Evidence.** [Original description](PR-4886-original-description.txt) line 7 explicitly preserves behavior for products without Interest Receivable. The removed scheduler code at diff lines 624–648 shows the prior paired entries when both legacy accounts were mapped. The intended calculation fallback is visible in `SavingsAccountInterestPostingServiceImpl.calculateInterestUsing` at lines 420 and 448–454. No changed test uses an unmapped product. The diff still changes shared calculation helpers and calls the new journal selection for new transactions without a visible check for the receivable mapping (lines 177–217, 235–258, 584–611 and 650–674). Those shared paths are implementation observations relevant to the compatibility promise.

### E3-06-R06
Owning PR: #4886

For the overdraft-enabled savings account in R01, repeat a successful monthly posting for the same date with no intervening balance, rate, eligibility or posting-date changes. If each due type already has an active posting at the expected amount, the account history must still contain one active posting of each due type on that date with the same amounts. If a mixed period already has a correct active posting of just one type, a successful posting must leave one active posting of each type at its expected amount. An existing posting of one type does not satisfy the other type.

**Evidence.** This is an inference from the promise to show both types for the same period in the [original description](PR-4886-original-description.txt) line 8 and the tests requiring exactly one of each on the date (diff lines 939–941 and 1007–1009). The changed lookup in `SavingsAccountInterestPostingServiceImpl.postInterest` selects the type for overdraft-enabled savings, and `findInterestPostingTransactionForInterest` matches that type and date while excluding reversed and reversal transactions (lines 335–354 and 512–526). The tests do not exercise an existing posting or a rerun.

### E3-07-R01
Owning PR: #4904

For an accrual-based savings account with previously posted accruals, when an accepted backdated deposit or withdrawal changes the account balance effective on date D within the accrued interval, rereading the savings transaction list immediately after the transaction must show every previously active accrual dated D or later in that interval as reversed. At least one reversed accrual must be visible if at least one was affected. Previously active accruals dated before D must still be unreversed. This applies to accepted transactions under both the full-history and cutoff processing modes, including transactions accepted within any configured cutoff relaxation window.

**Evidence.** The original description, lines 5–7, explicitly promises reversal of previously posted accruals after an in-period balance change and identifies late deposits. The test `SavingsAccrualIntegrationTest.testAccrualsAreReversedImmediatelyAfterBackdatedTransaction` exercises the immediate read after a withdrawal and checks both sides of D inclusive, plus the existence of a reversed record, in PR-4904.diff lines 93–164. The two-mode scope is inferred from the balance-change promise and the role of the setting in PR-1933-feature-description.txt line 1 and PR-1933.diff lines 24–46, 485–500 and 1716–1743. That setting controls transaction-date eligibility and the history loaded for processing.

**Implementation observation.** PR-4904.diff lines 40–75 calls the reversal routine for deposits and withdrawals on the full-history branch. The cutoff branch adds the transaction directly, although the reversal routine includes a way to inspect cutoff-mode history.

### E3-07-R02
Owning PR: #4904

After a prior savings accrual has been reversed because of an accepted late balance change, the next accrual job covering that accrual's period must restore one active accrual on the same period-end date, with an amount equal to the absolute value of the period's interest earned using the corrected balance history. A zero closing balance still permits the replacement on a date with a reversed accrual. An already active accrual for that period-end date satisfies the date's posting requirement, so an unchanged rerun must leave one active accrual there.

**Evidence.** Inference from the promised adjustment for late deposits in PR-4904-original-description.txt lines 5–7 and `SavingsAccrualWritePlatformServiceImpl.addAccrualTransactions` in PR-4904.diff lines 5–25. The changed job calculates period interest, uses its absolute amount on the period-end date, checks for an existing accrual date and introduces the exception for a matching reversed accrual at zero closing balance. The changed integration test establishes the reversal precondition but stops before the job is rerun.

**Implementation observation.** The existing-date list and the new reversed-date list are both sourced from `retrieveOrderedAccrualTransactions()`. If a reversed row is returned by that accessor, its date also appears in the existing-date list and blocks the replacement branch. The accessor body is outside the packet's hunks.

### E3-03-R03
Owning PR: #5102

**Payable-interest cutoff.** On accepted Payable re-aging, the interest moved is the unpaid interest payable as of the re-age effective date. The effective date controls this amount even when the first new installment is later. The live Re-age transaction records that interest, the sum of unpaid interest on the replacement schedule equals it, and interest outstanding through the new maturity equals the pre-re-age interest outstanding through the effective date. The new installments carry this fixed interest pool with the final rounding adjustment. In the UC1 fixture on 15 March, the record has 83.57 principal, 0.71 interest and 84.28 total. The schedule shows 0.12 interest in the first five new installments and 0.11 in the last, 1.29 interest due including previously paid interest, and 84.28 outstanding.

**Evidence.** Test assertions in Payable UC1, E2E lines 473–490 and 494–544. Unit lines 5921–5943, 6064–6082, 6143–6161, 6216–6234 and 6289–6307 check the post-operation maturity balance against the pre-operation effective-date balance with credited amounts, advance payments, two starts after a mid-period effective date, and effective dates on and after old maturity. Diff lines 5307–5314 and 5348–5359 explain the cutoff and fixed pool.

### E3-03-R04
Owning PR: #5102

**Full-interest cutoff.** On accepted Full re-aging, move the full unpaid interest through original maturity, including unpaid interest beyond the re-age effective date. The live Re-age transaction records that interest, the replacement installments sum to it, and interest outstanding through the new maturity equals interest outstanding through the original maturity immediately before the change. The new installments carry this fixed pool with the final rounding adjustment. In the Full UC1 E2E fixture, the record has 83.57 principal, 1.51 interest and 85.08 total. The schedule shows five installments with 0.25 interest and one with 0.26, 2.09 interest due including previously paid interest, and 85.08 outstanding.

**Evidence.** Test assertions in Full UC1, E2E lines 2525–2549 and unit lines 5750–5799, 5838–5884 and 5978–6003. The unit comparisons include a no-repayment fixture named `noInterestRecalc`, advance allocations and a partial chargeback. The Cucumber fixture's earlier schedule snapshot is at a different business date. The calculator evidence uses original maturity at the time of re-aging as the pre-operation reference, rather than the interest total from an earlier snapshot.

### E3-03-R16
Owning PR: #5102

**Chronological replay after backdated repayment or reversal.** When an otherwise allowed repayment or repayment reversal is entered with an effective date before an existing re-age, accept the underlying operation, reverse the previous effect of re-aging and replay the re-age on the resulting chronological loan history. The live schedule and live Re-age amounts correspond to the unpaid components at its effective date after that history change, and the repayment or reversal and re-age each contribute once. Apply the resulting schedule to subsequent transactions as they are replayed.

**Evidence.** Explicit reverse-and-replay requirement in `FINERACT-2354-feature-description.txt` line 16 and preservation requirement on line 28. Reapplying to the revised history, including the same interest mode, is an inference from replay and the independent amounts in R03–R06. The skipped older Default UC16.3 contains a same-day backdated re-age fixture with a live replayed 83.57 Re-age and a live replayed 17.01 later repayment allocated 16.70 principal and 0.31 interest. It illustrates replay flags only and uses the opposite entry order (E2E lines 419–424). Diff lines 6392–6401 show regeneration on a backdated re-age and on either equal-amortization mode even when submitted on its effective date.

### E3-01-R03
Owning PR: #5776

**Single-row cardinality.** When a working capital loan or product already has an entry in a single-row datatable, a second create for that same parent fails with an HTTP status of at least 400, including when the second request supplies a different custom value. The first entry remains the sole entry for that parent. A multi-row datatable permits multiple entries for the same parent, subject to its custom column constraints.

**Evidence.** C76726–C76727 write `test_nr=1` and attempt a second create with `test_nr=2` for the same parent (D902–923). The helper asserts status at least 400 (D469–482). Keeping the first entry is inferred from “adds a row” and the one-entry limit (D1166–1168, D1275–1284), with unique parent-key metadata in C76716 and C76718. Multi-row capacity is explicit in the option description, with non-unique parent-key metadata in C76717 and C76719. The single-row tests do not read the first entry again after rejection.

### E3-01-R04
Owning PR: #5776

**Exact application-table filtering.** Given permission to list datatables, a listing filtered by `apptable` includes a registered table under its exact registered entity. A datatable registered to `m_wc_loan` is absent from the `m_loan` listing, and a datatable registered to `m_loan` is absent from the `m_wc_loan` listing. A datatable registered to `m_wc_loan_product` is absent from the `m_product_loan` listing, and a datatable registered to `m_product_loan` is absent from the `m_wc_loan_product` listing. Each of the four is present in the listing for its own registration.

**Evidence.** The listing documentation identifies the optional filter as the application table and says the listing contains registrations (D1106–1127). C76720–C76721 and C76738–C76739 assert both paired directions (D831–842, D1046–1056). The helper checks inclusion and exclusion of the actual registered datatable name (D380–396).

### E3-01-R11
Owning PR: #5776

**Multi-row entry persistence.** With an eligible existing working capital loan or product and a multi-row datatable registered to its entity, creating an entry with a valid custom value succeeds and provides an entry ID usable for subsequent operations. Reading the parent’s rows includes a row with the submitted value. Updating with that parent ID and entry ID changes the target row to the new value, which is then returned among the parent’s rows. Deleting by parent ID and entry ID removes the target row, leaving an empty parent result when it was the only row. Other entries for that parent remain available after a targeted deletion. Deleting via the parent-only endpoint removes all entries for that parent, and its subsequent successful read returns an empty row set. In the tested sequence with one numeric `col` entry, the parent reads include `10` after creation and `77` after update, then return zero rows after deletion by entry ID.

**Evidence.** C76723 and C76725 assert these reads with one entry and use the create response’s `resourceId` for update and delete (D858–867, D887–900, D513–558, D700–721). Retaining sibling rows after delete by ID follows from the documented distinction between deleting the specific entry and deleting the parent’s collection. The API also describes the by-ID update as updating the row (D1297–1328). Behavior with multiple populated rows is outside the test fixtures.

### E3-02-R01
Owning PR: #6078

**Isolate a failed transfer from payable instructions.** When the scheduled job encounters an instruction-specific failure, payable siblings in the same chunk and payable instructions in other partitions still commit. The job completes when instruction-specific failures are the only failures. A failed transfer changes neither its source balance nor its destination balance through that instruction. For the fee-free savings-to-savings cases tested, each successful instruction debits its source by its transfer amount, and a shared destination receives the sum of the amounts that successfully moved, once each. In the two-source case, the funded source loses 500, the short source keeps its prior balance and the destination gains exactly 500. Each source returns one history row, `success` for funded and `failed` for short. In the same-source case, the source starting at 400 loses only the first 300, leaving 100, and the due instruction for 200 leaves a durable `failed` row alongside one `success` row. The separate funded source loses 250 and returns one `success` row. Together with three transfers of 100 from the third source, the destination gains exactly 850.

**Evidence.** Explicit isolation and replay commitment, including skipping item exceptions without a count limit. The tests separately assert source balances, destination balance and history cardinality and status. The writer test observes the first failure escaping and the second item waiting for replay. [Commit description, lines 32–59 and 105–111](PR-6078.commits.txt#L32), [SchedulerJobsTestResults.testStandingInstructionsJobIsolatesFailureAndPersistsSuccesses, diff lines 3374–3447](PR-6078.diff#L3374), [SchedulerJobsTestResults.testStandingInstructionsJobAcrossPartitionsAndPages and historyStatuses, diff lines 3456–3601](PR-6078.diff#L3456), [StandingInstructionItemWriterTest.aFailingInstructionStopsTheChunk, diff lines 2638–2652](PR-6078.diff#L2638).

### E3-02-R03
Owning PR: #6078

**Complete the due set across partitions and pages.** When an eligible instruction remains payable as the job works through its partition, it is reached once even as committed instructions disappear from the due set. Traversal continues past a full page from the last instruction's priority and ID. A short final page ends the partition after its returned instructions and an empty page yields no instruction. After a run with three payable fee-free instructions of 100 against a single source across two pages, the source is debited by 300 and independently returns three `success` history rows. If no instructions are due, the job completes with no transfers or new history.

**Evidence.** Page completion is explicit in the commit. The reader tests deliver urgent IDs 1 and 2, low ID 3 and then end-of-input. The short-page fixture reads one item then ends without another query. The empty case ends immediately. The partitioner test checks an empty run's sentinel range and its comment ties that range to normal completion. The integration test observes the three actual transfers through the total debit and independently reads three statuses. [Commit description, lines 26–30 and 105–111](PR-6078.commits.txt#L26), [StandingInstructionItemReaderTest, diff lines 2471–2509](PR-6078.diff#L2471), [StandingInstructionPartitioner and StandingInstructionPartitionerTest, diff lines 1354–1367 and 2835–2847](PR-6078.diff#L1354), [SchedulerJobsTestResults, diff lines 3549–3585 and 3596–3601](PR-6078.diff#L3549).

### E3-02-R04
Owning PR: #6078

**Commit at most one transfer per instruction and business date.** After a mandate's transfer has committed, presenting that mandate again for the same business date, including overlapping or repeated scheduler triggers, produces no second debit, credit or history row. A declined duplicate is a no-op and subsequent mandates continue. A rolled-back transfer leaves its date claim uncommitted, so replay can execute the mandate on that same date. Success and partial success count as committed transfers.

**Evidence.** The commit and execution-service contract explicitly scope the claim to the business date and include rollback and overlap. The claim test asserts a declined execution returns false and calls neither the transfer service nor the history repository. The writer test asserts it still executes the next item. [Commit description, lines 61–66](PR-6078.commits.txt#L61), [execution-service contract and implementation, diff lines 1527–1539 and 1590–1615](PR-6078.diff#L1527), [StandingInstructionExecutionServiceImplTest.anInstructionThatHasAlreadyRunTodayTransfersNothing, diff lines 3305–3321](PR-6078.diff#L3305), [StandingInstructionItemWriterTest.anInstructionThatHasAlreadyRunIsNotAFailure, diff lines 2654–2667](PR-6078.diff#L2654).
