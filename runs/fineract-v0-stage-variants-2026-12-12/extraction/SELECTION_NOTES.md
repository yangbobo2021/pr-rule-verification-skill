# Business rule selection

The selection contains 20 frozen candidates across seven owning PRs. Each ID identifies its source file by sample prefix. PR #1933 shares three slots across E3-05 and E3-07. The reasons in the JSON give the priority for each chosen check.

## PR #5776 · Working capital datatables

- E3-01-R02 and R13–R14 cover cross-entity listing and later registry changes. Creation with immediate registration establishes the entry point, and the selected entry lifecycle exercises the feature after registration.
- E3-01-R03–R05 cover foreign-key metadata and row cardinality. R07–R10 cover identified multi-row fetch, update, and deletion, and R18 covers the optional response format. Default-mode CRUD has direct integration assertions across both entities. The multi-row sibling and other-parent outcomes have additional inferences because the scenarios use only one row per fixture.
- E3-01-R12 covers product visibility under office restriction. The client-office boundary on loan data carries the more material access consequence, and restricted-office product behavior lacks a direct scenario.
- E3-01-R15–R17 establish useful schema maintenance and reserved-name safeguards. The update case leaves the exact link-column error status open, and preservation of populated data after a failed or compound change needs a post-operation assertion. Creation and entry access take priority within the budget.
- Open questions include the denial response for out-of-scope loans, the behavior for missing or mismatched IDs, access to populated data during deregistration, and whether loan lifecycle operations impose datatable requirements.

## PR #6078 · Partitioned standing instructions

- E3-02-R02 adds durable failure diagnostics, while R03–R04 distinguish skippable mandate errors from worker errors. These would extend the selected transfer isolation check to reporting and systemic failure. Duplicate debit prevention and reaching otherwise eligible later payments get the two remaining slots.
- E3-02-R05 and R07 cover destination contention and source sequencing. The selected claim check protects the same mandate across runs, and the selected chunk isolation check covers the consequence of one instruction failing. A forced contention test would add distinct evidence about the promised replay.
- E3-02-R09–R15 cover priority, business date, validity, month end, amount basis, partial transfers, and history timestamps. Several have direct tests. The selected rules address whether money moves and stays committed as batch execution changes.
- Open questions include which date governs due-loan recurrence when the clocks differ, whether missed periodic occurrences carry forward, when a shared loan’s due amount is refreshed, and which empty diagnostic representation clients receive.

## PR #5102 · Equal-amortization re-aging

- E3-03-R01–R02 cover date and charge-off eligibility. The three chosen checks establish what borrowers owe in each of the two new modes and how that balance is scheduled. Charge-off eligibility is explicit, while the interaction with product-specific interest treatments lacks a worked example.
- E3-03-R06–R11 cover product multiples, prior payments, down payments, and charges. Paid rows and installments with fees have direct assertions, but the new modes and common schedule use all three slots. For future-due charges, the written waiver requirement and contemporaneous schedule assertions disagree.
- E3-03-R12–R15 and R21 cover chargeback timing, backdated replay, direct undo, and the additional installment. The repay-and-replay trigger is explicit and financially consequential. The available scenarios specify the original two-mode schedule more fully than the resulting balances after backdated repayment replay or undo.
- E3-03-R16–R20 cover settlement, refunds, Buy Down Fees, accrual recognition, and zero transferable balance. These are valuable follow-on outcomes after the new options and schedule have been checked.
- Additional open questions include installment multiples across recalculation settings, effective ordering for undo, treatment of future installments with fees or penalties prepaid, and preview parity.

## PR #4885 · Savings accruals

- E3-04-R01–R03 cover job configuration, eligible accounts, and initial catch-up. The selected rules prioritize the amount and the new ledger routing. The first-run test permits two counts and leaves exact date boundaries open.
- E3-04-R05–R06 cover same-date reruns and continuing accrual when the date advances. Both concern material behavior on repeated runs. Their support comes from the periodic purpose and source paths, with single-run assertions in the packet.
- E3-04-R07 has a direct positive-interest ledger assertion. The overdraft ledger and absent-mapping checks cover the new mapping and its explicitly promised fallback.
- Open questions include exact default debit and credit ledgers, eligibility when only the overdraft rate is positive, zero or rounded-to-zero accruals, historical corrections, and recovery after partial failure. The treatment of account closure and other deposit types also needs confirmation.

## PR #1933 · Savings transaction cutoff

- E3-05-R01–R02 and R11–R13 overlap the shared cutoff and override in E3-07-R03. They add narrower details about unchanged balance, undo, holds and dated posting. E3-07-R04 overlaps E3-05-R03. The selected grace candidate gives a concrete direct-movement boundary and limits its scope to a valid day setting.
- E3-05-R04 and E3-07-R05 cover initially missing dates. First use on an empty savings account is a useful check, while policy for a migrated account with earlier credits remains open. E3-05-R05–R06 and E3-07-R06 cover the stored date and calculation without crediting. The chosen checks focus on how eligibility and saved balances change when that date governs processing.
- E3-05-R07 and R09 overlap the historical funds and movement behavior in E3-07-R07. They add fee and running-balance detail or a rejected-withdrawal path. The selected candidate uses comparable inputs and a fresh read in both modes to isolate use of the historical balance.
- E3-05-R08 and R10 and E3-07-R08–R10 cover interest recomputation, ordinary posting after a cutoff, journal parity, and repeat posting. These are consequential follow-on checks. The broad equivalence candidates combine additional histories and posting outcomes with limited direct assertions. The selected movement comparison supplies a concrete financial result, and the cutoff checks cover the two distinct dates that determine eligibility.
- E3-05-R14 has direct evidence for configuration defaults. The action-based checks establish the effects of those settings.
- Open questions include migration of accounts with prior postings, overdraft-only or reversed credits, the date policy for transfers, adjustments, charges and other deposit workflows, the grace setting’s valid range and lifetime, and whether a movement on the posting date changes previously posted interest.

## PR #4886 · Split savings interest postings

- E3-06-R02 covers the single-type outcomes on consistently positive or overdrawn accounts. The mixed-period check is the feature’s main change, and the amount check validates the breakdown after either direction of sign change.
- E3-06-R04 covers journal routing for a configured receivable, including the debit counterpart. The description establishes the receivable mapping, and the detailed debit rule is source-derived without a changed journal assertion. The explicit commitment to preserve products without the mapping receives the compatibility slot.
- E3-06-R06 covers repeated runs and duplicate journals. Date-and-type matching supports the inference, with the supplied tests covering a single run.
- Open questions include periods without new activity, zero or sign-changing posting balances, alternate dates and periods, missing counterpart mappings, corrections, and transaction-and-journal recovery.

## PR #4904 · Accrual reversal after a dated balance correction

- Both frozen rules for this owner are selected. Immediate reversal has explicit intent and an integration test. Replacement is a separate job outcome supported by the reversed-date branch. The packet leaves the active-date lookup and rerun unasserted, so the replacement rule carries weaker evidence than immediate reversal.
- Open questions include a zero-earned-interest replacement, linked journal entries and atomicity on failure, and whether balance changes from undo, a charge, or a transfer trigger the same reversal.
