# Business rule selection notes

The selection uses three slots per owning PR. The IDs identify the frozen candidates and their sample files. PR #1933 uses three slots across `E3-05.md` and `E3-07.md` together.

## PR #5776 · Working capital datatables

Registration and filtering, selected-row writes, and office scope cover the new entity associations and their effects on stored data. Single-row CRUD and duplicate rejection (E3-01-R04 and R05) are strong follow-up checks. The selected multi-row check exercises the additional risk of changing sibling entries. The schema metadata, reserved-name validation, and registration cleanup checks (R02, R03 and R09–R13) cover narrower parts of the extension. Reading a specific row, deleting all rows for a parent, and looking up a standalone product (R07, R08 and R15) would add targeted checks of addressing and scope.

The reserved foreign-key update status, the fate of existing rows during deregistration or deletion, and eligibility at other loan stages need a clearer contract. The selected office-scope rule draws its boundary from the documented API and the new client-office join. The integration fixtures cover authorized activity.

## PR #6078 · Partitioned standing instructions

Successful sibling transfers, durable failure history, and same-day duplicate prevention cover three distinct monetary and audit outcomes. Same-source ordering and page completeness (E3-02-R04–R06) are the strongest follow-ups because they can decide which mandates receive scarce funds and whether later pages are processed. Lock-conflict recovery, unlimited mandate skips, and infrastructure failures (R07–R10) refine the batch failure contract. Calendar and amount rules (R11–R18) largely preserve scheduler behavior, with narrower changes or fixtures.

The packet leaves open the date basis for installment dues when the tenant calendar and job date disagree, the size of a partial payment with a percentage fee, and retry behavior if an occurrence is missed or the failure-history store is unavailable.

## PR #5102 · Equal-amortization loan re-aging

The two amount rules distinguish the borrower obligations under the new modes. The rounding rule captures the resulting installment amounts and directly reconciles component balances. Interest after the original maturity, requested installment dates and count, and treatment of unpaid past-due charges (E3-03-R05, R06 and R14) refine the resulting schedule. Eligibility dates, previous payments and advances, down payments, and prior chargebacks (R01, R02 and R08–R12) are valuable follow-ups on narrower histories. Later chargebacks, refunds, and payoff (R13 and R21–R24) exercise subsequent operations after the initial schedule is established.

The requirement and contemporary tests differ on later-due charge waiver (R15), and the non-interest-bearing charge split (R16) has conflicting evidence. Charge-off eligibility (R17) is explicit in the ticket, with no changed scenario showing the resulting balances. Reversal and replay (R18–R20) have explicit business intent and less evidence for concrete replay ordering and the resulting additional installment. Those issues and product-specific rounding rules remain open.

## PR #4885 · Savings accruals

The daily positive accrual amount and the two configured journal pairs test the recognition of interest owed to savers and interest earned on overdrafts. Job discovery and account eligibility (E3-04-R01 and R02) are useful operational checks. Catch-up frequency (R03) has direct evidence for an approximate count, with its exact dates unresolved. The overdraft amount fixture (R05) sets both annual rates to the same value. It therefore cannot establish which rate controls. Sequential rerun behavior (R09) is material, with support from the date guard and no repeat-run assertion.

The PR describes a missing-mapping fallback (R08). The packet leaves its default GL accounts unspecified and shows an eligibility gate when Interest Receivable is absent. Exact accrual boundaries and settlement against ordinary interest posting also need explicit expectations.

## PR #1933 · Savings transaction cutoff

The shared budget covers unrestricted mode, the bounded calculation with carried state, and the directly tested rejection when the cutoff is enabled. E3-07-R06 is the more precise duplicate of E3-05-R02 for the observed deposit rejection because it retains the status and error code. The corresponding duplicates for the opt-out and bounded calculation consume a single slot each. E3-05-R05 keeps the calculation claim close to the documented objective and shown read and carry-forward paths. E3-07-R11 adds broader financial equivalence through later postings, which lacks a same-history comparison in the packet.

The grace-days boundary (E3-05-R03 and E3-07-R07), accounts with no cutoff (E3-05-R04 and E3-07-R08), and when the reported posting date advances (E3-05-R06 and R07 and E3-07-R10) are the strongest follow-ups. Withdrawal eligibility, balances across successive postings, accepted backdated corrections, and journal continuity matter financially, with more inferred outcomes and fewer targeted assertions. Open questions include the applicability of the cutoff across related operations, the date after reversal or overdraft-only posting, and the lifetime and valid range of the relaxation setting.

## PR #4886 · Savings interest posting adjustments

Mixed-period visibility, the configured receivable credit, and compatibility for products without that mapping cover the explicit commitments. The before-and-after day allocation and interest amounts (E3-06-R02) have strong direct assertions and apply to a narrower single-crossing history. Single-sign amounts and types (R03) provide useful comparison cases. Repeat-run uniqueness (R06) follows from the posting lookup, with no repeat-run assertion in the packet.

Open questions include how to calculate across multiple crossings or zero-balance spans, the complete debit-side journal routing and missing-mapping policy, and how to recover or correct partially written postings.

## PR #4904 · Savings accrual reversals

The immediate reversal boundary has direct integration evidence. The other selected checks preserve one active accrual per date and keep recalculation from replacing an accrual solely because its derived overdraft amount changed. The replacement and zero-balance rules (E3-07-R02) are important follow-ups. The visible date checks leave eligibility for a date with a reversed row unresolved, and the integration fixture ends before a rerun.

The packet also leaves open which other balance changes and cutoff modes trigger reversal and when an operator should observe the corresponding journal effects.
