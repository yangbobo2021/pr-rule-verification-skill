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
