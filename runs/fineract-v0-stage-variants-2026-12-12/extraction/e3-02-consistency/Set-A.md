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
