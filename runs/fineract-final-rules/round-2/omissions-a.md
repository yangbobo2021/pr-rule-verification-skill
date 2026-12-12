# Material omissions from the frozen rules

The manifest verified all three assigned rule files. I reviewed 23 frozen rules, with 20 keeps, 3 proposed merges and 0 drops.

## PR #5776

The documented default response for a specific multi-row entry is one JSON object keyed by column name. R03 checks the identity of the retrieved row and leaves its response shape unspecified. The new test helper accepts multiple response shapes, so its value assertion alone cannot establish this API contract. Add the shape observation to R03's existing row read. PR-5776.diff lines 559–570 and 1248–1258.

## PR #6078

R07 covers a fee reserve and currency rounding but leaves the amount ambiguous for a percentage fee. With a withdrawable balance of 1,000, a 1% fee and 2,000 due, the PR asserts a transfer of 990. The supported reserve uses the fee on the then-current withdrawable balance and rounds the remainder down to currency precision. Add that observable amount to the existing partial-transfer check. PR-6078.diff lines 1268–1280 and 2722–2730.

## PR #5102

- **Legacy mode selection.** R02 checks the two new modes. The request with no interest-handling option and explicit `DEFAULT` should continue to produce equivalent default schedules and transaction components on the same eligible interest-bearing loan. The diff retains a distinct default handler, and a posted interest-bearing fixture using an omitted mode continues to schedule interest on its replacement installments. This branch serves existing requests and provides a useful control for the new modes. PR-5102.diff lines 383–409 and 4684–4698.
- **Separate paid installment for advance payments.** R03 requires preserving advance payments and excluding them from new debt. The posted schedules additionally show them in a separate satisfied installment on the effective re-age date, outside the requested count of new installments. Preserve its paid-in-advance amounts and date. This distinguishes the contractual payment cadence from the historical paid row. PR-5102.diff lines 155–178, 201–223, 328–353 and 4980–5021.
- **Non-interest-bearing replacement principal.** R02 scopes its entire replacement-schedule check to interest-bearing loans. R03 addresses prior payments and R04 addresses the non-interest-bearing charge requirement. A fee-free interest-free loan still needs an observation that the requested replacement principal reconciles to unpaid principal, with zero interest and the rounding residual on the last installment. The updated principal-only fixture keeps four new installments and spreads 833.35 as 208.34, 208.34, 208.34 and 208.33, while separately preserving the 166.65 prepayment. PR-5102.diff lines 328–353, 4783–4788 and 4941–4970.
- **Eligibility of the demonstrated future charge.** R04 leaves the definition of eligible charges open. The PR tests in both modes keep a 10 EUR fee due July 15 in the collectible balance after a March 15 re-age and an April 1 first replacement installment. They verify fee shares that sum to 10 EUR. The contemporaneous ticket instead says to waive charges due after re-aging. Record the concrete tested behavior as such and flag the conflicting general requirement. The materials establish no general cutoff. PR-5102.diff lines 1518–1547 and 3524–3547, and FINERACT-2354-feature-description.txt lines 20–24.
