# Frozen core rules

Selected candidate text is reproduced verbatim below. See selection.json for reasons.


### E3-05-R01

Owning PR: #1933

**Global backdating opt-out.** With `allow-backdated-transaction-before-interest-posting` enabled, an otherwise valid savings deposit or withdrawal can be dated before the last interest posting. The cutoff date and the relaxation setting do not bar the transaction in this mode. The migration enables the opt-out flag by default and disables the separate relaxation flag at value zero.

**Evidence.** Explicit compatibility intent in `PR-1933-feature-description.txt` line 1. `GlobalConfigurationHelper.getAllDefaultGlobalConfigurations` expects both defaults (3831–3846). The rejecting deposit test switches the opt-out flag off (3765–3784), so acceptance with the flag on is inferred from the intent and supported by `ConfigurationDomainServiceJpa.retrievePivotDateConfig` and the validator gate (24–46, 485–500).

### E3-05-R05

Owning PR: #1933

**Bounded transaction history for savings calculation.** In cutoff mode with a recorded posting date, an ordinary savings interest calculation reads the calculation window beginning on that date, or on the relaxed boundary when applicable. The boundary day is included. Older transactions still contribute through the carried-forward account state. The same calculation in the backdating opt-out mode can use the full history.

**Evidence.** Reducing the transactions iterated by using the existing summary is explicit in `PR-1933-feature-description.txt` line 1. `SavingsAccountAssembler.loadTransactionsToSavingsAccount` chooses the date and `SavingsAccountTransactionRepository.findTransactionsAfterPivotDate` queries transaction dates greater than or equal to it (1716–1748, 2325–2335). `SavingsAccount.calculateInterestUsing` uses the carried balance in cutoff mode (1003–1025). The inclusive calculation window is supported by the query and validator, independently of the deposit rejection example.

### E3-07-R06

Owning PR: #1933

With cutoff mode enabled, an existing posting date, and grace days disabled, an otherwise-valid direct savings deposit or withdrawal dated before the posting date is rejected. For direct deposits the rejection is HTTP 403 with `error.msg.savings.transaction.is.not.allowed`. A date equal to or after the posting date passes this particular date check.

**Evidence.** The date restriction in cutoff mode is explicit in `PR-1933-feature-description.txt:1`. `ClientSavingsIntegrationTest.testSavingsBackedDatedTransactionsNotAllowed` asserts status and code for a deposit dated one day before the returned posting date (`PR-1933.diff:3759–3784`). The strict comparison and withdrawal coverage follow from `SavingsAccountTransactionDataValidator.validateTransactionWithPivotDate`, `TransactionBeforePivotDateNotAllowed`, and both direct-write callers in `SavingsAccountWritePlatformServiceJpaRepositoryImpl` (`PR-1933.diff:485–500, 2430–2435, 2815–2846, 2858–2884`). The exception text says “after”; the validator enforces a strictly earlier rejection, which admits equality.

### E3-04-R04

Owning PR: #4885

**Calculate daily savings accrual from the configured savings rate and year basis.** For an eligible positive-balance account using daily-balance calculation, with a constant principal and a one-day accrual period, running the job records an accrual amount equal to the balance multiplied by the nominal annual savings rate as a fraction and divided by the configured days-in-year basis, rounded at the currency precision for the tested per-entry case.

- **Test assertion.** `SavingsAccrualAccountingIntegrationTest.testPositiveAccrualPostsCorrectJournalEntries` tests each transaction amount after a `10000` deposit at `10%`. Its `getCalculateAccrualsForDay` oracle divides by the product's days-in-year setting and uses HALF_EVEN at the currency scale (`PR-4885.diff:934–955, 964–971, 997–1002, 1099–1109`). `SavingsAccrualIntegrationTest.testAccrualsAreGeneratedForTenDayPeriod` also checks the aggregate with a 365-day basis, using higher precision before final rounding (`1251–1261`). See G04 for the unresolved rounding distinction.
- **Explicit intent and inference.** The PR promises postings according to product settings. The amount oracle reads those settings, supporting the same rule for other applicable nominal rates and year bases in this one-day scenario. The write service reads the account's rate and day-count inputs (`PR-4885-original-description.txt:7–9`; `PR-4885.diff:397–409, 421–425, 550–552`).

### E3-04-R06

Owning PR: #4885

**Recognize positive savings interest in the expense and payable accounts.** For an eligible accrual of interest owed to the saver, with the applicable product accounts configured, the resulting accrual journal debits **Interest on Savings** (expense) and credits **Interest Payable** (liability) for the transaction amount.

- **Explicit intent and test assertion.** The PR refers to default accounting accounts for positive accrual (`PR-4885-original-description.txt:9–10`). `SavingsAccrualAccountingIntegrationTest.testPositiveAccrualPostsCorrectJournalEntries` supplies the two accounts, deposits a positive balance, runs the job, and checks for both directions and account IDs on the journal for the first accrual transaction (`PR-4885.diff:934–971, 974–995`).
- **Inference and scope.** The tested journal pair expresses recognition of the amount of each positive savings accrual. The assertion checks the pair on the first transaction. `AccrualBasedAccountingProcessorForSavings` passes the same amount to both journal calls (`PR-4885.diff:64–85`).

### E3-04-R07

Owning PR: #4885

**Recognize overdraft interest in the configured receivable and income accounts.** For an eligible overdraft interest accrual on a product with **Interest Receivable** (asset) and **Overdraft Interest Income** configured, the resulting accrual journal debits that receivable and credits that income account for the positive transaction amount.

- **Explicit intent and test assertion.** The PR assigns negative accrual to the new accounting account when configured (`PR-4885-original-description.txt:9–10`). `SavingsAccrualAccountingIntegrationTest.testNegativeAccrualPostsCorrectJournalEntries` configures the two accounts independently, withdraws into overdraft, runs the job, and verifies the directions and account IDs for the first accrual journal (`PR-4885.diff:1014–1052, 1054–1076`).
- **Inference and scope.** Each overdraft accrual journal uses this recognition pair according to the sign of the earned interest. The asserted instance is the first transaction. `AccrualBasedAccountingProcessorForSavings` supplies the same transaction amount for both sides, and `SavingsAccrualWritePlatformServiceImpl` preserves signed calculated interest for journal routing separately from the absolute transaction amount (`PR-4885.diff:64–85, 441–451`).

### E3-06-R01

Owning PR: #4886

**Separate monthly postings when both kinds of interest accrue.** For an overdraft-enabled savings account on a product with an Interest Receivable mapping, when the monthly savings-interest job posts a period with both interest-bearing positive and overdrawn balances and a nonzero closing balance, the savings transaction list shows one regular interest posting and one overdraft interest posting for that period on the same scheduled posting date. The two types remain visible whether the period ends positive or overdrawn.

**Evidence.** Explicit requirement in `PR-4886-original-description.txt` lines 7–8 for mixed monthly balances ending positive. `testOverdraftAndInterestPosting_WithOverdraftProduct_WhitBalanceGreaterZero` asserts one of each on March 1 (diff 948–1014, counts at 1007–1009). The corresponding `testOverdraftAndInterestPosting_WithOverdraftProduct_WhitBalanceLessZero` asserts the same counts with the opposite sequence (diff 879–946, counts at 939–941). Applying the visibility requirement to a monthly period with both kinds of earned interest is an inference from the two balance directions and the description. `SavingsAccountInterestPostingServiceImpl.java` splits eligible periods in `calculateInterestUsing` (diff 410–455).

### E3-06-R04

Owning PR: #4886

**Use the product's configured Interest Receivable account for overdraft-interest journals.** For a scheduled overdraft-interest posting on an overdraft-enabled savings product with Interest Receivable and the supporting GL accounts mapped, the posted overdraft-interest transaction has a journal credit to that product's mapped Interest Receivable account for the overdraft-interest amount. This applies when the interest was earned on an overdrawn balance during the period, including a mixed period that ends positive.

**Evidence.** `PR-4886-original-description.txt` line 7 explicitly calls for using Interest Receivable for the overdrawn case, and line 8 extends the overdraft posting to a mixed period ending positive. The credit direction, amount and association with the persisted savings transaction are inferences from that accounting requirement and its concrete wiring: `SavingsAccountReadPlatformServiceImpl.java` reads product GL mappings (diff 535–575), `SavingsAccountWritePlatformServiceJpaRepositoryImpl.java` assigns the credit in both overdraft branches (diff 584–611), and `SavingsSchedularInterestPoster.java` writes the linked credit using the posting amount (diff 650–674). Integration fixtures configure Interest Receivable and assert overdraft transactions for both closing signs (diff 824–1014, 1030–1042). Their assertions cover savings transactions.

### E3-06-R05

Owning PR: #4886

**Preserve posting for products without Interest Receivable.** When the scheduled interest job runs for an otherwise eligible savings account whose product has no Interest Receivable mapping, it preserves that product's pre-change savings interest transactions and journal behavior for the same balances and settings. The same non-receivable GL mappings support that posting.

**Evidence.** Explicit compatibility requirement in `PR-4886-original-description.txt` line 7. `SavingsAccountInterestPostingServiceImpl.java` gates the adjusted split on overdraft eligibility and a mapped Interest Receivable account and shows the pre-change unpartitioned posting calculation (diff 410–455). The former scheduled journal code shows Savings Control credited and Interest on Savings debited when those two mappings exist (removed lines at diff 620–649). All new integration fixtures supply an Interest Receivable mapping (diff 784–786, 838–840, 894–896 and 963–965). The new posting code assigns account IDs by type and consumes those IDs in the scheduler (diff 584–611, 650–674). This implementation detail warrants checking the stated compatibility against the pre-change journal behavior.

### E3-07-R01

Owning PR: #4904

On an accrual-accounted savings account with existing accruals, a successful deposit or withdrawal that changes the balance on effective date D immediately marks previously active accrual transactions dated D or later as reversed. Accruals dated before D keep their prior reversal status. A transaction read immediately after the write shows this effect, before any subsequent accrual job. Applies to the deposit and withdrawal paths shown invoking the reversal helper with `backdatedTxnsAllowedTill == false`.

**Evidence.** `PR-4904-original-description.txt:5–7` explicitly promises reversal after an in-period balance change and names late deposits. `SavingsAccrualIntegrationTest.testAccrualsAreReversedImmediatelyAfterBackdatedTransaction` sets up ten days, a 10% accrual-accounted product with daily balance calculation and compounding, and monthly posting. After a 10,000 deposit and an accrual job, it withdraws 1,000 effective on day five and asserts the inclusive date boundary on returned accruals and the existence of at least one reversed accrual (`PR-4904.diff:93–164`). Deposit coverage and broader amounts are supported by the shared reversal code in `SavingsAccount.deposit`, `withdraw` and `accrualsForSavingsReverse` (`PR-4904.diff:40–75`).

### E3-07-R03

Owning PR: #4904

If a period-end date already has an active accrual, running the accrual job again with the same balance history leaves a single active accrual for that account and date. This applies to an original accrual and to a replacement after an earlier reversal.

**Evidence.** `SavingsAccrualWritePlatformServiceImpl.addAccrualTransactions` uses an existing-date check before creating an accrual, including when there is a reversed match (`PR-4904.diff:7–25`). Duplicate prevention for a rerun is an inference from that guard and the feature’s correction intent. The changed test does not invoke the job a second time.

### E3-07-R04

Owning PR: #4904

During interest calculation, a change in the derived overdraft amount of an existing accrual transaction by itself leaves the accrual’s transaction identity and reversal status intact. A balance-changing write covered by R01 can still reverse it.

**Evidence.** `SavingsAccount.recalculateDailyBalances` excludes accruals from the overdraft-change transaction-copy branch for existing records (`PR-4904.diff:26–39`). The withdrawal test asserts preservation of earlier accruals during its scenario (`PR-4904.diff:142–164`). The overdraft-specific outcome is an inference from the explicit exclusion and the test’s scope of reversal. The fixture does not exercise a changed overdraft amount.

### E3-03-R03

Owning PR: #5102

**Payable-interest amount.** On an eligible interest-bearing loan with recalculation enabled, submitting `EQUAL_AMORTIZATION_PAYABLE_INTEREST` transfers its unpaid principal and unpaid interest payable through the effective transaction date. Interest projected beyond that date is excluded from the transferred interest component. The new schedule's unpaid principal and interest reconcile to those two transaction components immediately after posting.

**Evidence.** Test assertions, `LoanReAging.feature` C4158 lines 472–490 and 544–547, reschedules 83.57 principal and 0.71 interest effective 15 March. `ProgressiveEMICalculatorTest.java` `test_transactionInMiddleOfPeriod_EQUAL_EQUAL_AMORTIZATION_PAYABLE_INTEREST`, lines 6067–6083, compares pre-change outstanding through the transaction date with post-change outstanding through the new maturity. The cutoff is corroborated by `ProgressiveEMICalculator.java`, lines 5307–5314. See G03 for products with recalculation disabled.

### E3-03-R04

Owning PR: #5102

**Full-interest amount.** On an eligible interest-bearing loan with recalculation enabled, submitting `EQUAL_AMORTIZATION_FULL_INTEREST` transfers unpaid principal and all unpaid scheduled interest calculated through maturity of the schedule in effect before re-aging. The new schedule's unpaid principal and interest reconcile to those transaction components immediately after posting.

**Evidence.** Test assertions, `LoanReAging.feature` C4177 lines 2517–2549, uses the same 83.57 principal as payable UC1 and has 1.51 of full unpaid interest. `ProgressiveEMICalculatorTest.java` `test_transactionInMiddleOfPeriod_EQUAL_AMORTIZATION_FULL_INTEREST_noTransactionTilDate_noInterestRecalc`, lines 5774–5799, compares outstanding interest and principal at maturity before and after calling the calculator. `ProgressiveEMICalculator.java`, lines 5307–5314, corroborates the maturity basis. See G03 for products with recalculation disabled.

### E3-03-R07

Owning PR: #5102

**Equal amounts and rounding.** For a successful equal-amortization re-age with multiple payable installments, the new installments have a common total due before the final installment. Round the allocated interest and eligible fee and penalty portions in the loan currency and put any residual on the final installment. The new principal, interest, fee and penalty portions each sum to their corresponding re-age transaction component, with the total remaining due exhausted by the final installment.

**Evidence.** Test assertions, `LoanReAging.feature` C4158 lines 482–490 and 544, and C4177 lines 2535–2549, demonstrate that the final due can differ, or component adjustments can offset. The outstanding past-due fee in C4160 and C4179, lines 714–735 and 2749–2772, exercises 10.00 spread as five 1.67 fee portions and a final 1.65. The rounding and principal-as-remainder logic are corroborated by `ProgressiveEMICalculator.java`, lines 5290–5304 and 5427–5449. See G08 for the single-installment and product rounding settings.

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

### E3-02-R02

Owning PR: #6078

If an instruction is finally skipped for an error preparing or transferring it, and the history store is available, its mandate has one durable `failed` history row for that skipped attempt after the failed transaction finishes. The row reports zero transferred and identifies the failure. A description exceeding the storage limit retains its first 500 characters. A booked full or partial transfer records the amount that actually moved.

Evidence. Commit lines 38–47 and 86–92 explicitly describe failure attribution and zero amount. `StandingInstructionItemListener.java` lines 64–109 covers the originating mandate, deferred write, and diagnostics. `StandingInstructionHistory.java` lines 62–93 defines amounts and truncation. `StandingInstructionItemListenerTest` covers skips in both processing and writing, recording after rollback, and diagnostics for an unexpected exception. `StandingInstructionExecutionServiceImplTest` asserts the successful and partial amounts, the failure status and diagnostic, and truncation. The two scheduler integration tests assert a single durable failure in each fixture. They do not assert the failed row's amount.

### E3-02-R03

Owning PR: #6078

When the same job business date is triggered twice, including overlapping runs, an instruction can commit at most one transfer for that date. Once a full or partial transfer commits, presenting that instruction again for the same date creates neither a second transfer nor an additional history row and does not disrupt other instructions. If the original transaction rolls back, the date stamp and transfer roll back together, so the instruction can still be executed on replay or by a later run for that date if it is still eligible.

Evidence. The commit and service contract state these outcomes explicitly (commit lines 61–66 and `StandingInstructionExecutionService.java` lines 36–54). The conditional date stamp, transfer and history write share a transaction (`StandingInstructionExecutionServiceImpl.java` lines 39–66). `StandingInstructionExecutionServiceImplTest.anInstructionThatHasAlreadyRunTodayTransfersNothing` asserts no transfer and no history write when the claim affects no rows. `StandingInstructionItemWriterTest.anInstructionThatHasAlreadyRunIsNotAFailure` asserts that another instruction is still executed. The tests stub the claim result. Actual concurrent scheduler launches and the repeat of a committed partial transfer are covered by the explicit date-based contract.
