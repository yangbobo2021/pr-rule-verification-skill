# Material omissions

All three assigned frozen rule files matched the SHA-256 manifest. The review covered 17 rules. Sixteen are marked keep, one merge, and zero drop.

## PR 5776

- **Working Capital product deletion with attached rows.** R05 covers deletion of the loan application. The same PR enables product-owned rows in both row modes, and the existing product cleanup calls the product deletion API. For an otherwise deletable product with attachments, verify that deleting it removes the product and its attached rows together and leaves the datatable registration and other products' rows available. The lifecycle expectation is inferred from the new owner association and existing product deletion path. See `materials/5776/PR-5776.diff` lines 818–829 and 846–867 and `materials/5776/WC-application-CRUD-tests.txt` lines 16–19.

## PR 6078

- **Tenant-local execution history time.** R01 covers the date of the transfer and R02 covers the history amount and outcome. The commit explicitly changes history's execution timestamp to the tenant clock. Verify the timestamp on both committed transfer and failed histories with the tenant clock and database clock on different local dates. The former SQL used database time, which could put an actual run on a different day in its audit trail. See `materials/6078/PR-6078.commits.txt` lines 86–92 and `materials/6078/PR-6078.diff` lines 184–219 and 582–585.

## PR 5102

- **Expected disposition of future-due fees and penalties.** R03 allows either waiver or carrying the charge. The feature ticket requires waiver, while the payable- and full-interest scenarios carry the tested future-due amounts and collect portions on later repayments. An independent check needs a specific collectible amount for each applicable case. The development sources leave the precedence unresolved. See `materials/5102/FINERACT-2354-feature-description.txt` lines 20–24 and `materials/5102/PR-5102.diff` lines 1344–1346, 1363–1397, and 3367–3401.
- **Existing default strategy on interest-bearing loans.** The changed transaction processor explicitly routes an omitted or DEFAULT interest strategy to the preexisting branch. R02 verifies the equal-amortization alternatives and the non-interest-bearing case. A schedule and balance comparison for a previously supported interest-bearing loan with recalculation enabled would detect accidental selection of a new strategy during posting or replay. See `materials/5102/PR-5102.diff` lines 4670–4698 and the default-strategy schedule asserted at lines 383–409.
- **Agreement between preview and posting.** Existing test scenarios in the diff show a preview followed by the same re-age being posted. The PR changes schedule calculation and removes those preview assertions. The rules cover posting and replay but omit whether the preview shows the proposed dates, components and balances without changing the loan, and whether a subsequent post with the same terms and history matches it. This is continued-behavior evidence from the removed assertions. See `materials/5102/PR-5102.diff` lines 184–202, 262–282 and 367–382.
