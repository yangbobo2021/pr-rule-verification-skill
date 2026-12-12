# Frozen core rules

Selected candidate text is reproduced verbatim below. See selection.json for reasons.


### E3-05-R03

Owning PR: #1933

**Apply the configured grace period to the cutoff.** When the main flag is disabled and the tenant enables `allow-backdated-transaction-before-interest-posting-date-for-days` with a valid nonnegative value *N*, use the account’s last interest posting date minus *N* tenant calendar days. An otherwise eligible direct savings deposit or withdrawal on that date or later passes the cutoff check. An earlier request fails the check without recording the movement. For zero days the boundary is the posting date itself.

**Evidence.** `V376__savings_last_transaction_date.sql` describes the second setting as a configuration to relax backdated transactions (diff 3658–3662). The inferred date and inclusive boundary come from `ConfigurationDomainServiceJpa` (diff 32–47), `SavingsAccountTransactionDataValidator.validateTransactionWithPivotDate` (diff 485–500) and the inclusive history query used by `SavingsAccountAssembler.loadTransactionsToSavingsAccount` (diff 1716–1733) and `SavingsAccountTransactionRepository.findTransactionsAfterPivotDate` (diff 2325–2335). No changed integration assertion exercises a nonzero value.

### E3-07-R03

Owning PR: #1933

**Apply the cutoff to the dated savings action.** Given an account with a recorded `interestPostedTillDate`, when `allow-backdated-transaction-before-interest-posting` is disabled and the days relaxation is disabled, reject an otherwise eligible direct deposit or withdrawal dated strictly before that date with `error.msg.savings.transaction.is.not.allowed`. The action creates no savings movement. The cutoff itself permits the recorded date and later. Enabling `allow-backdated-transaction-before-interest-posting` removes this cutoff for the action, subject to its pre-existing validations. Apply the same cutoff check to an explicitly dated interest-posting request, a hold or release using its transaction date, and an undo using the original transaction date. Those actions retain their own eligibility restrictions.

- **Explicit intent.** `PR-1933-feature-description.txt:1` provides a cutoff for the reduced-history mode and a global option for cases that require backdating.
- **Test assertion.** `ClientSavingsIntegrationTest.testSavingsBackedDatedTransactionsNotAllowed` posts interest, disables configuration 38, submits a deposit dated one day before the reported posting date, and expects HTTP 403 with the specified error code. The test resets the option to enabled. `PR-1933.diff:3724–3784`. The migration and configuration test data show the option defaults to enabled and the days option defaults to disabled. `PR-1933.diff:3658–3662,3831–3846`.
- **Boundary and scope inference.** `ConfigurationDomainServiceJpa` enables the cutoff by inverting the allow flag. `SavingsAccountTransactionDataValidator.validateTransactionWithPivotDate` compares tenant-local dates using a strict before check. Equality passes this check even though the exception wording for a rejected date says “should be after.” The service invokes the validator for deposits, withdrawals, dated posting, undo, holds and releases. Undo loads full history but calls the same validator. `PR-1933.diff:24–29,485–501,2429–2435,2815–2884,2921–2957,3020–3038,3426–3465`.

### E3-07-R07

Owning PR: #1933

**Keep the historical balance in accepted movement results.** Start with the same savings account history containing a nonzero balance derived in part from transactions before the cutoff. Submit the same deposit or withdrawal on an allowed date under both settings, with identical product, fee, hold and overdraft terms. For a movement eligible in both modes, the saved account balance and the movement’s contribution to the cumulative deposit or withdrawal totals must agree after a fresh read. A withdrawal must use the accumulated funds when checking balance eligibility.

- **Inference.** The stated optimization reuses the existing summary to calculate over fewer transactions. That supports retaining the same accumulated balance and movement outcomes. `SavingsAccountAssembler` derives a balance for limited-history processing. `SavingsAccount.validateAccountBalanceDoesNotBecomeNegative` still enforces balance conditions, and `SavingsAccountSummary.updateSummaryWithPivotConfig` applies deposit and withdrawal deltas to the existing totals. Both service paths save the account. `PR-1933-feature-description.txt:1` and `PR-1933.diff:1275–1317,1716–1749,1810–1854,1884–1927,2137–2166`.
- **Test scope.** The changed tests read the summary and verify the cutoff error, with no side-by-side monetary assertions across settings. `PR-1933.diff:3679–3784,3791–3799`.

### E3-04-R04

Owning PR: #4885

**Use the product's interest terms to value a savings accrual.** When a qualifying savings account's daily accrual is calculated, the transaction amount reflects its configured balance calculation and days-in-year basis and the effective annual rate applicable to the interest, with compounding governed by the product's compounding setting. Under daily balance calculation and a constant qualifying balance, a one-day accrual has magnitude equal to the balance magnitude times the applicable annual rate as a fraction, divided by the configured days in the interest year and rounded to the currency precision. Savings interest earned uses the savings rate. Interest owed on an overdraft uses the overdraft rate and appears as a positive transaction amount.

**Evidence.** Posting according to product configuration is explicit (`PR-4885-original-description.txt:8–9`). `SavingsAccrualAccountingIntegrationTest.testPositiveAccrualPostsCorrectJournalEntries` and `testNegativeAccrualPostsCorrectJournalEntries` assert every returned accrual amount against the one-day formula, whose helper uses currency scale and HALF_EVEN (`PR-4885.diff:997–1002,1024–1028,1078–1083,1099–1110`). The overdraft fixture sets the ordinary and overdraft rates to the same value. Applying the overdraft rate when they differ is inferred from product-dependent posting and the separate configured rate supplied to `PostingPeriod` (`SavingsAccrualWritePlatformServiceImpl.java`, `PR-4885.diff:397–429,441–451`). The ten-day test independently checks the total for its 365-day, 10% fixture (`PR-4885.diff:1251–1261`). The ten-day fixture sets calculation, compounding and ordinary posting independently (`PR-4885.diff:1203–1206`). The service supplies the calculation method, compounding type, day count and minimum balance to the calculator. In this diff the accrual service takes its compounding enum from the account's ordinary posting-period value and its posting-period enum from the account's calculation-type value (`PR-4885.diff:390–425`).

### E3-04-R08

Owning PR: #4885

**Recognize overdraft interest as receivable and income.** When a savings account accrues interest owed on an overdraft and the product configures the relevant ledgers, the accrual transaction's journals debit the configured Interest Receivable asset ledger and credit the configured Overdraft Interest Income ledger for the magnitude of the interest owed.

**Evidence.** The description directs negative accruals to the new accounting account (`PR-4885-original-description.txt:10`). `SavingsAccrualAccountingIntegrationTest.testNegativeAccrualPostsCorrectJournalEntries` sets the receivable and income mappings, creates an overdraft via withdrawal, and asserts both sides of the first accrual's journal by GL account ID (`PR-4885.diff:1014–1076`). The processor uses the same transaction amount for both sides in this path (`AccrualBasedAccountingProcessorForSavings.java`, `PR-4885.diff:64–85`). The write service records the magnitude on the transaction and carries signed calculated interest separately for routing (`PR-4885.diff:441–451`).

### E3-04-R09

Owning PR: #4885

**Use default accounting when an optional accrual mapping is absent.** For an otherwise eligible savings overdraft that earns interest, if the new accrual accounting account is left unconfigured and default accounts are available, running the job recognizes the accrual and routes the journals using the default accounts.

**Evidence.** The original description explicitly requires default accounting when an accrual accounting account is unconfigured (`PR-4885-original-description.txt:10`). `SavingsAccrualAccountingIntegrationTest.testNegativeAccrualPostsCorrectJournalEntries` covers the case with both overdraft ledger mappings configured (`PR-4885.diff:1014–1039,1048–1076`). No changed test omits it for an overdraft. The observed implementation path for an ordinary savings deposit whose product allows overdrafts skips accrual processing when the Interest Receivable mapping is absent (`SavingsAccountRepository.java` and `SavingsAccrualWritePlatformServiceImpl.java`, `PR-4885.diff:611–625,355–363`). The fallback promise supplies the expected behavior for the missing optional mapping. The exact default mapping is a gap below.

### E3-06-R01

Owning PR: #4886

When monthly interest becomes due on an overdraft-enabled savings account whose product has an Interest Receivable mapping, and both its positive and overdrawn balances generated interest during the month, post one ordinary savings-interest transaction and one overdraft-interest transaction on that period's posting date. Both transactions appear in the account history whether the period ended with a positive or negative balance.

- **Explicit requirement.** `PR-4886-original-description.txt`, line 8, calls for both postings when the balance was overdrawn during the month and positive at period close. Line 7 preserves existing behavior for products without the mapping.
- **Test assertions.** `SavingsInterestPostingTest.testOverdraftAndInterestPosting_WithOverdraftProduct_WhitBalanceGreaterZero` and `testOverdraftAndInterestPosting_WithOverdraftProduct_WhitBalanceLessZero` assert exactly one of each type on March 1 for the two opposite sign changes (`PR-4886.diff`, lines 902–941 and 971–1009).
- **Implementation observation.** `SavingsAccountInterestPostingServiceImpl.calculateInterestUsing` creates the two calculations with the same period interval and posting-date setting on the overdraft-enabled, mapped path (lines 410–458). The posting loop tests each period's posting date against the posting cutoff (lines 335–353).

### E3-06-R03

Owning PR: #4886

For the mapped, overdraft-enabled monthly savings product using daily-balance calculation, when a deposit or withdrawal sets a constant balance over a span of eligible days and no intervening compounding or interest transfer changes the base, use the positive daily balance for ordinary interest and the absolute value of the negative daily balance for overdraft interest. Calculate each amount using that type's nominal annual rate, the configured days in the year and the number of days for which that balance applies. A transaction changing the balance starts the new span on its own date. The first day of the next period is outside the posted month's spans. Round each amount to the product currency scale using half-even rounding in the tested configuration.

- **Test assertions.** `SavingsInterestPostingTest.testOverdraftAndInterestPosting_WithOverdraftProduct_WhitBalanceLessZero` uses a deposit of 10,000 on February 1 and a withdrawal of 20,000 on February 16. Its ordinary base is 10,000 for February 1 through 15 and its overdraft base is 10,000 from February 16 through the last day of the month (`PR-4886.diff`, lines 879–935). `testOverdraftAndInterestPosting_WithOverdraftProduct_WhitBalanceGreaterZero` starts with a withdrawal of 10,000 and deposits 20,000 on February 16. This switches the bases to 10,000 overdrawn before February 16 and 10,000 positive from February 16 (lines 948–1003). `calcInterestPosting` and `calcOverdraftPosting` give the rate, day-count and rounding formulas (lines 1044–1060).
- **Inference.** The fixtures establish treatment of each sign and the day of a transaction that changes it. The description concerns balance changes during the month (line 8). The amounts depend on the balance in each span and its duration. The final balance alone cannot determine either amount.

### E3-06-R05

Owning PR: #4886

When interest is posted for a savings product that has no Interest Receivable account configured, the same product settings and balance history produce the same savings interest transactions and journal treatment as before the adjustment. Posting requires no Interest Receivable mapping, and an overdraft receives no new Interest Receivable journal entry or newly split posting solely from this feature.

- **Explicit requirement.** `PR-4886-original-description.txt`, line 7, says to preserve products without an Interest Receivable account.
- **Baseline and implementation observations.** The removed calculation at `SavingsAccountInterestPostingServiceImpl.calculateInterestUsing` used one calculation per period. The updated flow takes the unsplit path when the mapping is absent (`PR-4886.diff`, lines 410–455). In the prior scheduled writer, the legacy GL pair, when configured, credited Savings Control and debited Interest on Savings (lines 624–648). The replacement inserts the selected per-transaction GL accounts (lines 650–674). The shown selection branches do not include an explicit fallback to the legacy pair for a missing Interest Receivable mapping (lines 596–610). All four changed tests use the mapped fixture (lines 1030–1042).

### E3-07-R01

Owning PR: #4904

**Immediate reversal of affected savings accruals.** Given a savings account with posted accruals, when a deposit or withdrawal that changes its balance is accepted with transaction date `D` in the accrued history, the transaction history immediately shows all previously active accruals dated on or after `D` as reversed. Earlier active accruals stay active. Read the history after the movement completes, before another accrual run. Apply the rule to an accepted movement whether backdating uses the full history or the cutoff. The reversal applies to accrual transactions.

- **Explicit intent.** `PR-4904-original-description.txt:3–7` promises reversal of prior accruals when the balance changes within their period and names late deposits.
- **Test assertion.** `SavingsAccrualIntegrationTest.testAccrualsAreReversedImmediatelyAfterBackdatedTransaction` creates an accrual-accounting product, makes a deposit, runs the accrual job, posts a backdated withdrawal, and checks the `reversed` flag on every accrual returned. It asserts at least one affected accrual, and checks both sides of the date comparison for rows present. It does not require a row on the exact withdrawal date or an earlier row to be present. `PR-4904.diff:93–164`.
- **Scope inference and implementation observation.** #1933 defines the setting as a choice about backdated eligibility and how much history to load. A permitted movement can still change a period already accrued in either mode. There is no accrual exception in the reversal promise or in the earlier setting’s stated purpose. See `PR-1933-feature-description.txt:1`, `PR-1933.diff:485–501,1716–1743,3658–3662`. In #4904, `SavingsAccount.deposit` and `withdraw` both call the inclusive reversal helper only on the full-history branch. The helper can select either transaction list. The daily-balance change excludes accruals from a separate overdraft correction. The test does not set or vary the backdating mode. `PR-4904.diff:30–75,93–164`.

### E3-07-R02

Owning PR: #4904

**Replace a reversed accrual on the next eligible run.** When the savings accrual job next processes a period with a prior accrual marked reversed and no active accrual at that period end, the history should show a replacement on the same period-end date using interest recalculated from the corrected balance history. A reversal makes the period eligible to be replaced even when its corrected closing balance is zero. If the job processes that date again with an active accrual in place and no intervening balance correction, it should leave just one active accrual for it.

- **Inference from purpose and implementation.** The description says the reversals adjust for late deposits. In `SavingsAccrualWritePlatformServiceImpl.addAccrualTransactions`, the changed code matches a reversed accrual to the period end, calculates period interest again, and permits a zero closing balance when a matching reversal exists. The new accrual uses the absolute recalculated interest. The date-existence guard supplies the basis for the one-active-accrual expectation. `PR-4904-original-description.txt:5–7` and `PR-4904.diff:5–25`.
- **Unresolved evidence.** The existing-date list and reversed-date list are both obtained from `retrieveOrderedAccrualTransactions`. The shown date guard checks the former without an explicit active-only filter. The packet does not show the definition of that retrieval method, and the changed test stops before a second accrual run. `PR-4904.diff:7–22,128–164`.

### E3-03-R03

Owning PR: #5102

**Payable interest basis.** When an accepted payable-interest re-age request is posted or replayed, the Re-age transaction and replacement installments must carry the principal still owed on the transaction date and only unpaid interest payable as of that date. A previously paid interest portion is excluded. Interest projected beyond the transaction date on the prior schedule is excluded.

**Evidence.** LoanReAging.feature C4158 asserts that 83.57 in unpaid principal and 0.71 in payable interest are transferred after an earlier 17.01 repayment, with the new outstanding balance 84.28 (diff lines 451–490, 540–547). C4159 confirms that an intervening disbursement is included in the current principal (lines 593–641). ProgressiveEMICalculatorTest's middle-of-period and maturity tests compare due principal and interest before and after using the transaction date as the pre-re-age basis (lines 6008–6083, 6166–6234, 6239–6307). This is a test-backed inference about the named option on an accepted request. The interest-recalculation setting governs periodic recomputation of the underlying balance and selects the calculation path in AdvancedPaymentScheduleTransactionProcessor.java (lines 4766–4774). The progressive EMI path uses the transaction-date balance in ProgressiveEMICalculator.java (lines 5307–5314). The common path also requests a transaction-date model balance when a progressive context is present and otherwise throws (lines 4930–4946, 5162–5169). The packet has no end-to-end assertion of the disabled-recalculation payable option.

### E3-03-R04

Owning PR: #5102

**Full interest basis.** When an accepted full-interest re-age request is posted or replayed, the Re-age transaction and replacement installments must carry the full principal still owed and the unpaid interest due through pre-re-age maturity. Paid interest is excluded, while scheduled unpaid interest after the transaction date and through that maturity is included. Extending the schedule does not create further term interest solely from the extension.

**Evidence.** LoanReAging.feature C4177 asserts 83.57 in unpaid principal, 1.51 in unpaid full interest and 85.08 outstanding (diff lines 2525–2549), compared with 0.71 in payable interest on the corresponding C4158 setup (lines 472–490, 544). C4178 includes a second disbursement and transfers 133.57 in principal and 2.41 in interest (lines 2600–2645, 2689–2695). ProgressiveEMICalculatorTest compares principal and interest at the respective maturity dates for a mid-period full-interest re-age, including the no-repayment calculation case (lines 5740–5799, 5804–5884). The named option and observed conservation support the obligation across accepted processing paths. The interest-recalculation setting changes the underlying calculation and selects the path (AdvancedPaymentScheduleTransactionProcessor.java lines 4758–4765). The common path sums scheduled outstanding interest and the EMI path computes it at pre-re-age maturity, then sets the interest rate to zero at the applicable cutoff (lines 5112–5128 and ProgressiveEMICalculator.java lines 5307–5314, 5348–5359). The calculator-only test does not establish full end-to-end coverage of the disabled-recalculation path.

### E3-03-R05

Owning PR: #5102

**Replacement schedule and rounding.** An accepted equal-amortization request with a positive transferable balance creates the requested number of new repayment obligations. The first is due on the requested start date and subsequent dates follow the requested frequency. The new obligations use an equal periodic total at currency precision, with the final installment absorbing any residual so that the new schedule preserves the amounts transferred. Earlier paid or settled rows and any separate row recording an advance payment are outside the requested count.

**Evidence.** LoanReAging.feature C4158 and C4177 assert six monthly replacement rows starting 1 April following a 15 March transaction, with component totals matching the Re-age transaction (diff lines 474–490, 544, 2527–2549). C4160 demonstrates residuals on a fee-bearing schedule (lines 715–731). C4207 distinguishes six new repayment obligations from the earlier paid/zero rows (lines 1670–1693). The four-installment changed scenario shows the same distinction on a zero-interest loan (lines 328–353). Date generation and residual calculation are described in ProgressiveEMICalculator.java (lines 5363–5397, 5427–5449) and in AdvancedPaymentScheduleTransactionProcessor.java (lines 5024–5051).

### E3-01-R01

Owning PR: #5776

**Rule.** An authorized caller submitting an otherwise valid datatable definition can use `m_wc_loan` for working capital loan accounts or `m_wc_loan_product` for working capital loan products. A successful create registers the new datatable to the specified application table, without requiring a separate registration call.

**Evidence.** Explicit API contract in `DatatablesApiResource.java`, lines 1150–1164, names both targets and describes creation with registration. The entity registry adds both at `EntityTables.java`, lines 96–104. C76720–C76721 verify listing immediately after create (`WorkingCapitalDatatables.feature`, lines 831–842).

### E3-01-R06

Owning PR: #5776

**Rule.** In a registered single-row datatable for an existing working capital loan account or product, an authorized caller can create the row and fetch its stored column values by parent ID. A successful update of the existing row is visible on the next fetch. A successful delete by parent ID leaves no entry to fetch for that parent.

**Evidence.** C76722 and C76724 exercise numeric readback, update readback, and an empty normalized result after deletion for both entities (`WorkingCapitalDatatables.feature`, lines 844–856 and 869–885). The steps call the single-row update and parent-level delete, then read through the parent-level endpoint (`DatatablesStepDef.java`, lines 485–518 and 700–721). The API describes one-to-one read, update, and delete (`DatatablesApiResource.java`, lines 1216–1218, 1288–1296 and 1306–1317).

### E3-01-R11

Owning PR: #5776

**Rule.** For a datatable registered to `m_wc_loan`, an entry operation requires permission for that operation and a loan within the caller’s permitted office hierarchy. A caller with the datatable permission whose hierarchy excludes the loan’s client office cannot read or change the entry through the datatable API.

**Evidence.** The Data Tables API explicitly describes both permission and office-hierarchy checks for datatable CRUD (`DatatablesApiResource.java`, lines 1094–1102, and read permission at line 1261). The new `WC_LOAN` scope passes the hierarchy pattern and parent ID through a client-office join (`DatatableUtil.java`, lines 1338–1342). The client office is inferred from that join, and the WC loan CRUD scenarios exercise the authorized administrator case (`WorkingCapitalDatatables.feature`, C76724–C76725 and C76741, lines 869–900 and 1065–1074). The packet contains no office-denial scenario or required denial status.

### E3-02-R01

Owning PR: #6078

**A failing mandate leaves payable siblings committed.** When a job run has both payable instructions that can complete and an instruction whose transfer fails for an instruction-specific reason, the successful transfers and their success history survive the run, including when both instructions initially land in the same chunk. The failed transfer leaves no debit or credit. The job completes when its failures are confined to instructions and its workers can continue.

- **Explicit intent:** Commit 32–36 and 101–111. The description specifically promises one-instruction replay after a chunk rollback so a failed mandate cannot leave a payable sibling reverted.
- **Test assertions:** `SchedulerJobsTestResults.testStandingInstructionsJobIsolatesFailureAndPersistsSuccesses` verifies source and destination balances and one success/one failed history row (diff 3374–3382, 3417–3447). `testStandingInstructionsJobAcrossPartitionsAndPages` verifies persistence for a sibling sharing the original chunk and for an independent partition (3456–3459, 3512–3518, 3554–3585). The changed test compose files set partition size 1 and chunk size 2 (9–11, 21–23, 33–35). The described chunk size 1 provides per-instruction behavior with the same persistence expectation (Commit 75–78).
- **Implementation observation:** `ExecuteStandingInstructionsWorkerConfig.java` configures the transactional chunk and fallback (diff 691–745). `StandingInstructionItemWriterTest.aFailingInstructionStopsTheChunk` verifies the writer surfaces the error before trying the next item in that attempt (2638–2651).

### E3-02-R06

Owning PR: #6078

**One committed transfer per mandate per business date.** When the job is triggered again or two runs overlap on the same business date, the same instruction can post at most one committed transfer and one corresponding transfer-history row. A committed partial transfer consumes the date in the same way as a full one. A duplicate presentation after commit has no transfer or history side effect and does not stop other instructions. An attempted transfer rolled back with its claim is still eligible for replay.

- **Explicit intent:** Commit 61–66 and the execution interface's claim contract (`StandingInstructionExecutionService.java`, diff 1527–1538).
- **Test assertions:** `StandingInstructionExecutionServiceImplTest.anInstructionThatHasAlreadyRunTodayTransfersNothing` asserts neither transfer nor history call when the claim returns zero (diff 3305–3321). `.aPartlyCoveredTransferIsRecordedAsPartialWithTheAmountMoved` uses the same claim path (3323–3333). `StandingInstructionItemWriterTest.anInstructionThatHasAlreadyRunIsNotAFailure` verifies continuation (2654–2667). These unit tests model the claim result and leave overlapping scheduler executions untested by the packet.
- **Implementation observation:** `StandingInstructionExecutionServiceImpl.java` checks and updates `last_run_date` before invoking the transfer and saving history, all in the caller's transaction (diff 1590–1615). The query also excludes rows already stamped for the current business date (`StandingInstructionReadPlatformServiceImpl.java`, 1692–1696).

### E3-02-R08

Owning PR: #6078

**Successful earlier pages do not cause later due instructions to disappear.** When a partition has more payable instructions than one page, every instruction that remains otherwise eligible is reached, even though committed ones leave the query result before the next page. In a run without mandate failures, each successful instruction produces one committed transfer and its own history row.

- **Explicit intent:** Commit 26–30 and 105–111; `StandingInstructionReadPlatformService.java` paging contract (diff 1653–1664).
- **Test assertions:** `StandingInstructionItemReaderTest.eachPageResumesFromTheLastInstructionOfThePreviousOne` checks the next page continues after the prior page's last priority and ID (diff 2471–2488). With page size 2, `SchedulerJobsTestResults.testStandingInstructionsJobAcrossPartitionsAndPages` asserts all three instructions from one source debit funds, contribute to the destination credit, and leave one success row each (3456–3459, 3549–3553, 3565–3585).
- **Implementation observation:** `StandingInstructionItemReader.java` advances by the last priority and ID (diff 1157–1169), with the matching query in `StandingInstructionReadPlatformServiceImpl.java` (1723–1745).
