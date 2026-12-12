# Frozen core rules

Selected candidate text is reproduced verbatim below. See selection.json for reasons.


### E3-07-R06

Owning PR: #1933

With cutoff mode enabled, an existing posting date, and grace days disabled, an otherwise-valid direct savings deposit or withdrawal dated before the posting date is rejected. For direct deposits the rejection is HTTP 403 with `error.msg.savings.transaction.is.not.allowed`. A date equal to or after the posting date passes this particular date check.

**Evidence.** The date restriction in cutoff mode is explicit in `PR-1933-feature-description.txt:1`. `ClientSavingsIntegrationTest.testSavingsBackedDatedTransactionsNotAllowed` asserts status and code for a deposit dated one day before the returned posting date (`PR-1933.diff:3759–3784`). The strict comparison and withdrawal coverage follow from `SavingsAccountTransactionDataValidator.validateTransactionWithPivotDate`, `TransactionBeforePivotDateNotAllowed`, and both direct-write callers in `SavingsAccountWritePlatformServiceJpaRepositoryImpl` (`PR-1933.diff:485–500, 2430–2435, 2815–2846, 2858–2884`). The exception text says “after”; the validator enforces a strictly earlier rejection, which admits equality.

### E3-07-R11

Owning PR: #1933

When cutoff mode is enabled and an effective cutoff exists, savings interest calculation for an otherwise equivalent eligible history carries the existing balance into the date window and includes transactions effective on the cutoff. Interest earned and subsequent active interest postings for that history follow the same configured interest rules and amounts as calculation with the full history. The savings transaction read for this calculation can omit rows earlier than the effective cutoff because their balance effect is carried forward.

**Evidence.** Fewer transactions using a cutoff and the existing account summary is the explicit purpose of `PR-1933-feature-description.txt:1`. `SavingsAccountAssembler.loadTransactionsToSavingsAccount` and `SavingsAccountTransactionRepository.findTransactionsAfterPivotDate` define the window. `SavingsAccount.calculateInterestUsing` and `recalculateDailyBalances` use the carry-forward balance and filtered transaction list (`PR-1933.diff:1003–1028, 1044–1095, 1716–1749, 2325–2335`). Financial equivalence is an inference from the scope of the optimization plus the retained calculation and balance logic. The changed min-balance regression test checks a summary in its existing fixture and does not compare the two modes on the same history (`PR-1933.diff:3791–3799`).

### E3-07-R14

Owning PR: #1933

When a savings deposit or withdrawal dated before the last interest posting is otherwise valid and admitted by the global setting or its grace window, the successful write recalculates affected posted interest. If the revised amount for an already-posted period differs, the active posting for that period reflects the corrected amount, with the superseded posting reversed. This concerns posted interest in #1933, as distinct from the accrual transactions in #4904.

**Evidence.** `PR-1933-feature-description.txt:1` explicitly preserves situations requiring backdated transactions. `SavingsAccount.isBeforeLastPostingPeriod` and `SavingsAccountDomainServiceJpa.handleWithdrawal` and `handleDeposit` retain the repost path for accepted transactions before the last posting. `SavingsAccount.postInterest` retains the period-specific posting/replacement path and makes interest and withholding-related transactions available to it in cutoff mode (`PR-1933.diff:813–875, 925–939, 1240–1272, 1805–1835, 1884–1915`). The corrected active amount is inferred from preserving that existing repost behavior. The new rejection fixture does not exercise a permitted backdated write.

### E3-04-R04

Owning PR: #4885

**Calculate daily savings accrual from the configured savings rate and year basis.** For an eligible positive-balance account using daily-balance calculation, with a constant principal and a one-day accrual period, running the job records an accrual amount equal to the balance multiplied by the nominal annual savings rate as a fraction and divided by the configured days-in-year basis, rounded at the currency precision for the tested per-entry case.

- **Test assertion.** `SavingsAccrualAccountingIntegrationTest.testPositiveAccrualPostsCorrectJournalEntries` tests each transaction amount after a `10000` deposit at `10%`. Its `getCalculateAccrualsForDay` oracle divides by the product's days-in-year setting and uses HALF_EVEN at the currency scale (`PR-4885.diff:934–955, 964–971, 997–1002, 1099–1109`). `SavingsAccrualIntegrationTest.testAccrualsAreGeneratedForTenDayPeriod` also checks the aggregate with a 365-day basis, using higher precision before final rounding (`1251–1261`). See G04 for the unresolved rounding distinction.
- **Explicit intent and inference.** The PR promises postings according to product settings. The amount oracle reads those settings, supporting the same rule for other applicable nominal rates and year bases in this one-day scenario. The write service reads the account's rate and day-count inputs (`PR-4885-original-description.txt:7–9`; `PR-4885.diff:397–409, 421–425, 550–552`).

### E3-04-R07

Owning PR: #4885

**Recognize overdraft interest in the configured receivable and income accounts.** For an eligible overdraft interest accrual on a product with **Interest Receivable** (asset) and **Overdraft Interest Income** configured, the resulting accrual journal debits that receivable and credits that income account for the positive transaction amount.

- **Explicit intent and test assertion.** The PR assigns negative accrual to the new accounting account when configured (`PR-4885-original-description.txt:9–10`). `SavingsAccrualAccountingIntegrationTest.testNegativeAccrualPostsCorrectJournalEntries` configures the two accounts independently, withdraws into overdraft, runs the job, and verifies the directions and account IDs for the first accrual journal (`PR-4885.diff:1014–1052, 1054–1076`).
- **Inference and scope.** Each overdraft accrual journal uses this recognition pair according to the sign of the earned interest. The asserted instance is the first transaction. `AccrualBasedAccountingProcessorForSavings` supplies the same transaction amount for both sides, and `SavingsAccrualWritePlatformServiceImpl` preserves signed calculated interest for journal routing separately from the absolute transaction amount (`PR-4885.diff:64–85, 441–451`).

### E3-04-R09

Owning PR: #4885

**Avoid double recognition on a sequential rerun.** With an eligible account already carrying a successful, unreversed accrual and its journals for a date, rerunning the job at the same business date with identical account history and settings leaves the count and total of accruals and associated journals for that date unchanged.

- **Inference.** Each accrual represents interest already recognized for one date. The configured posting promise plus the date-based transactions and journal pairs in the tests support recognizing that amount once (`PR-4885-original-description.txt:7–10`; `PR-4885.diff:1234–1261, 974–1002, 1054–1083`).
- **Source and scope.** `SavingsAccount.retrieveOrderedAccrualTransactions` identifies existing accruals. `SavingsAccrualWritePlatformServiceImpl` snapshots the existing transaction IDs, checks existing accrual dates before creating entries, and passes the previous ID sets into journal posting (`PR-4885.diff:561–564, 384–388, 437–457`). The changed tests each run once. G05 and G07 cover modified history, retries after failure, and overlapping runs.

### E3-06-R02

Owning PR: #4886

**Calculate each amount from the daily balance for its own part of the month.** With the fixture settings, take a month with a single dated transaction that crosses between a constant positive balance and a constant negative balance. When the monthly job posts the period, the regular interest amount uses the positive running balance and the product's annual savings rate for the positive-balance days. The overdraft interest amount uses the magnitude of the negative running balance and the product's annual overdraft rate for the overdrawn days. Each amount uses the configured day-count denominator and currency scale with half-even rounding. In the tested next-period-start posting convention, the crossing date counts toward the new balance, and the March 1 posting date is outside the February calculation.

**Evidence.** The mixed-balance tests assert both amounts for February 1–16 and February 16–March 1 (diff 920–935 and 988–1003). A 10,000 deposit followed by a 20,000 withdrawal yields a 10,000 savings basis before the withdrawal and a 10,000 overdraft basis afterward. A 10,000 withdrawal followed by a 20,000 deposit yields a 10,000 overdraft basis before the deposit and a 10,000 savings basis afterward. `calcInterestPosting` and `calcOverdraftPosting` give the expected arithmetic (diff 1044–1060). `SavingsAccountInterestPostingServiceImpl.java` groups transactions by running-balance sign (diff 463–506), and `SavingsAccountTransactionData.java` uses the recorded running balance in changed end-of-day paths (diff 177–217).

### E3-06-R04

Owning PR: #4886

**Use the product's configured Interest Receivable account for overdraft-interest journals.** For a scheduled overdraft-interest posting on an overdraft-enabled savings product with Interest Receivable and the supporting GL accounts mapped, the posted overdraft-interest transaction has a journal credit to that product's mapped Interest Receivable account for the overdraft-interest amount. This applies when the interest was earned on an overdrawn balance during the period, including a mixed period that ends positive.

**Evidence.** `PR-4886-original-description.txt` line 7 explicitly calls for using Interest Receivable for the overdrawn case, and line 8 extends the overdraft posting to a mixed period ending positive. The credit direction, amount and association with the persisted savings transaction are inferences from that accounting requirement and its concrete wiring: `SavingsAccountReadPlatformServiceImpl.java` reads product GL mappings (diff 535–575), `SavingsAccountWritePlatformServiceJpaRepositoryImpl.java` assigns the credit in both overdraft branches (diff 584–611), and `SavingsSchedularInterestPoster.java` writes the linked credit using the posting amount (diff 650–674). Integration fixtures configure Interest Receivable and assert overdraft transactions for both closing signs (diff 824–1014, 1030–1042). Their assertions cover savings transactions.

### E3-06-R06

Owning PR: #4886

**Keep each completed monthly posting distinct on an unchanged rerun.** For an eligible overdraft-enabled savings account with a mixed period already posted, if both nonreversed interest transactions exist for the scheduled posting date and effective transaction history, rates and settings are unchanged, a successful repeat posting leaves one active regular interest transaction and one active overdraft interest transaction for that date. Each type retains its amount.

**Evidence.** Inference from the integration tests' one-per-type invariant for the same date (diff 939–941 and 1007–1009), supported by `SavingsAccountInterestPostingServiceImpl.java` `postInterest` and `findInterestPostingTransactionForInterest` (diff 335–372, 512–526), which look for an existing transaction of the appropriate type on the posting date and exclude reversed entries and reversal transactions. The supplied tests each run the job once. This candidate concerns a repeat after completion with unchanged inputs.

### E3-07-R01

Owning PR: #4904

On an accrual-accounted savings account with existing accruals, a successful deposit or withdrawal that changes the balance on effective date D immediately marks previously active accrual transactions dated D or later as reversed. Accruals dated before D keep their prior reversal status. A transaction read immediately after the write shows this effect, before any subsequent accrual job. Applies to the deposit and withdrawal paths shown invoking the reversal helper with `backdatedTxnsAllowedTill == false`.

**Evidence.** `PR-4904-original-description.txt:5–7` explicitly promises reversal after an in-period balance change and names late deposits. `SavingsAccrualIntegrationTest.testAccrualsAreReversedImmediatelyAfterBackdatedTransaction` sets up ten days, a 10% accrual-accounted product with daily balance calculation and compounding, and monthly posting. After a 10,000 deposit and an accrual job, it withdraws 1,000 effective on day five and asserts the inclusive date boundary on returned accruals and the existence of at least one reversed accrual (`PR-4904.diff:93–164`). Deposit coverage and broader amounts are supported by the shared reversal code in `SavingsAccount.deposit`, `withdraw` and `accrualsForSavingsReverse` (`PR-4904.diff:40–75`).

### E3-07-R02

Owning PR: #4904

After a balance-changing transaction reverses accruals, a later accrual run that processes an affected period end can post a replacement for that date when no active accrual exists for it. The replacement amount is the absolute interest earned for the recalculated period. A prior reversed accrual makes the period eligible even when its recalculated closing balance is zero. With zero closing balance and no matching prior reversed accrual, the job skips the period under this rule.

**Evidence.** The reference to adjusting late deposits in `PR-4904-original-description.txt:5–7` supports the inference that a later accrual reflects the corrected balance. `SavingsAccrualWritePlatformServiceImpl.addAccrualTransactions` shows period-end matching, recalculation, a zero-closing-balance exception for a reversed match, and the replacement amount (`PR-4904.diff:5–25`). The changed integration test ends after immediate reversal and contains no rerun assertion (`PR-4904.diff:138–165`). See E3-07-G01 for the date-list discrepancy.

### E3-07-R03

Owning PR: #4904

If a period-end date already has an active accrual, running the accrual job again with the same balance history leaves a single active accrual for that account and date. This applies to an original accrual and to a replacement after an earlier reversal.

**Evidence.** `SavingsAccrualWritePlatformServiceImpl.addAccrualTransactions` uses an existing-date check before creating an accrual, including when there is a reversed match (`PR-4904.diff:7–25`). Duplicate prevention for a rerun is an inference from that guard and the feature’s correction intent. The changed test does not invoke the job a second time.

### E3-03-R03

Owning PR: #5102

**Payable-interest amount.** On an eligible interest-bearing loan with recalculation enabled, submitting `EQUAL_AMORTIZATION_PAYABLE_INTEREST` transfers its unpaid principal and unpaid interest payable through the effective transaction date. Interest projected beyond that date is excluded from the transferred interest component. The new schedule's unpaid principal and interest reconcile to those two transaction components immediately after posting.

**Evidence.** Test assertions, `LoanReAging.feature` C4158 lines 472–490 and 544–547, reschedules 83.57 principal and 0.71 interest effective 15 March. `ProgressiveEMICalculatorTest.java` `test_transactionInMiddleOfPeriod_EQUAL_EQUAL_AMORTIZATION_PAYABLE_INTEREST`, lines 6067–6083, compares pre-change outstanding through the transaction date with post-change outstanding through the new maturity. The cutoff is corroborated by `ProgressiveEMICalculator.java`, lines 5307–5314. See G03 for products with recalculation disabled.

### E3-03-R07

Owning PR: #5102

**Equal amounts and rounding.** For a successful equal-amortization re-age with multiple payable installments, the new installments have a common total due before the final installment. Round the allocated interest and eligible fee and penalty portions in the loan currency and put any residual on the final installment. The new principal, interest, fee and penalty portions each sum to their corresponding re-age transaction component, with the total remaining due exhausted by the final installment.

**Evidence.** Test assertions, `LoanReAging.feature` C4158 lines 482–490 and 544, and C4177 lines 2535–2549, demonstrate that the final due can differ, or component adjustments can offset. The outstanding past-due fee in C4160 and C4179, lines 714–735 and 2749–2772, exercises 10.00 spread as five 1.67 fee portions and a final 1.65. The rounding and principal-as-remainder logic are corroborated by `ProgressiveEMICalculator.java`, lines 5290–5304 and 5427–5449. See G08 for the single-installment and product rounding settings.

### E3-03-R18

Owning PR: #5102

**Backdated payment or reversal replay.** After re-aging, accept an otherwise valid repayment or repayment reversal whose effective processing order is before the posted re-age. Reverse and replay the re-age using its original requested terms against the corrected preceding transactions. The resulting schedule and active re-age balances should reflect the corrected history, with only one effective re-age for the original instruction.

**Evidence.** Explicit requirement, ticket line 16. The same terms and single effective transaction are inferred from reversal and replay of the original operation. `LoanReAgingService.java`, lines 6389–6400, shows schedule regeneration when posting a backdated re-age or either equal-amortization option. It does not show payment-triggered replay. `LoanReAging.feature` C4156, lines 419–424, is a related skipped scenario for backdating a default-mode re-age and lists replayed transaction rows. See G05.

### E3-01-R01

Owning PR: #5776

**Register and list by application table.** Creating a datatable with `apptableName=m_wc_loan` or `m_wc_loan_product` registers it to that application table and makes it visible under the matching `apptable` listing filter. The paired term-loan filters (`m_loan` or `m_product_loan`, respectively) exclude those datatables. Datatables registered to the term-loan tables likewise appear under their own filter and are excluded by the paired working capital filter.

**Evidence.** Explicit create and list contract in `DatatablesApiResource.java:84–101,112–126`. Direct paired assertions in `WorkingCapitalDatatables.feature:33–44,248–258` (C76720, C76721, C76738, C76739). `EntityTables.java:47–54` defines the separate working capital registrations.

### E3-01-R06

Owning PR: #5776

**Multi-row entry changes target the selected row.** A registered `multiRow=true` datatable for either working capital entity accepts multiple entries for an existing parent, and a parent-level read returns those entries. A successful update or delete addressed by the parent ID and an entry ID changes or removes that entry alone. A subsequent parent-level read returns the updated values or omits the deleted entry, preserving any other rows for the parent.

**Evidence.** `WorkingCapitalDatatables.feature:60–69,89–102` (C76723, C76725) tests persisted create, update by entry ID, and delete by entry ID with one row at a time. `DatatablesStepDef.java:331–369` uses the entry ID returned by create. Multiple-row coexistence and preservation of sibling rows follow from the explicit one-to-many contract and single-row update and delete operations in `DatatablesApiResource.java:128–130,269–274,388–394,427–434`; the multi-row metadata tests assert a non-unique parent key.

### E3-01-R14

Owning PR: #5776

**Working capital loan entries follow the client's office scope.** An authorized caller with datatable permissions can manage entries for an existing working capital loan whose client's office is in the caller's office hierarchy, subject to normal row and schema conditions. Entry operations for a loan outside that hierarchy do not expose or change its rows.

**Evidence.** The permission and office-hierarchy rule is explicit for datatable entries in `DatatablesApiResource.java:66–71`. `DatatableUtil.java:209–214` applies the client-office join and hierarchy pattern to the working capital loan's ID. `WorkingCapitalDatatables.feature:72–102,267–276` verifies operations on a loan with a client from an admin context. The out-of-scope boundary is inferred from the documented office rule and the new join, while the changed tests cover allowed requests.

### E3-02-R01

Owning PR: #6078

When a job run contains a due instruction whose transfer fails with an instruction-specific exception and another transfer that can succeed, the successful instruction's debit, credit, and single success record survive. This applies even if both transfers were initially attempted in the same chunk, and also when they are in different partitions. A failed transfer leaves both sides without any movement attributable to it. If there are only instruction-specific failures and the job otherwise runs normally, the job completes.

Evidence. The commit explicitly promises that an instruction failure cannot leave a sibling reverted and that a failed chunk is replayed one instruction at a time (lines 32–44). `SchedulerJobsTestResults.testStandingInstructionsJobIsolatesFailureAndPersistsSuccesses` checks completion, balance changes, and history for a 500 transfer beside an underfunded transfer. `testStandingInstructionsJobAcrossPartitionsAndPages` also checks a shared source with 400 available, where the 300 transfer survives the failure of the following 200 transfer in the same chunk, and a funded third partition contributes to the shared destination. `StandingInstructionItemWriterTest.aFailingInstructionStopsTheChunk` tests propagation to the batch framework. Those funds examples exercise the broader promise for skippable transfer failures.

### E3-02-R03

Owning PR: #6078

When the same job business date is triggered twice, including overlapping runs, an instruction can commit at most one transfer for that date. Once a full or partial transfer commits, presenting that instruction again for the same date creates neither a second transfer nor an additional history row and does not disrupt other instructions. If the original transaction rolls back, the date stamp and transfer roll back together, so the instruction can still be executed on replay or by a later run for that date if it is still eligible.

Evidence. The commit and service contract state these outcomes explicitly (commit lines 61–66 and `StandingInstructionExecutionService.java` lines 36–54). The conditional date stamp, transfer and history write share a transaction (`StandingInstructionExecutionServiceImpl.java` lines 39–66). `StandingInstructionExecutionServiceImplTest.anInstructionThatHasAlreadyRunTodayTransfersNothing` asserts no transfer and no history write when the claim affects no rows. `StandingInstructionItemWriterTest.anInstructionThatHasAlreadyRunIsNotAFailure` asserts that another instruction is still executed. The tests stub the claim result. Actual concurrent scheduler launches and the repeat of a committed partial transfer are covered by the explicit date-based contract.

### E3-02-R06

Owning PR: #6078

When a partition contains more due instructions than fit on one page, committing one page and thereby removing paid instructions from the due set must not cause later eligible instructions to be omitted or paid twice. In a run with a stable set of mandates apart from its own updates, every payable instruction across the pages gets its own outcome, including instructions sharing the page-boundary priority.

Evidence. The commit describes the shrinking due set and using the last priority and ID to find the next page (lines 26–30). `StandingInstructionItemReaderTest.eachPageResumesFromTheLastInstructionOfThePreviousOne` asserts that the second query uses both components of the previous page's last key. `SchedulerJobsTestResults.testStandingInstructionsJobAcrossPartitionsAndPages` asserts three successful transfers and three history rows across two pages for one source. The same-priority boundary follows from the stated composite ordering and strict continuation predicate in `StandingInstructionReadPlatformServiceImpl.java` lines 365–383.
