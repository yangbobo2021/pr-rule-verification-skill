---
name: pr-rule-verification
description: Extract evidence-backed business rules from a feature pull request and carry them into a bounded implementation check. Use for feature PRs where the team wants to state observable business commitments, compare them with the implementation, or evaluate this process against historical defects.
---

# PR rule verification

Identify what a feature promises from its development materials. Use the chosen rules as the independent criteria for checking implementation behavior. Record the sources, boundaries, and results so another reviewer can follow them.

## Rule extraction

1. Fix the PR revision or historical cutoff. Give the extractor only the approved feature description, requirements, code diff, and contemporary tests. In a historical benchmark keep defect reports, fixes, and earlier answers with the evaluator. See [extraction task](references/extract.md).
2. Extract candidates, then have a separate reviewer prioritize the few rules worth checking. Keep the original wording and evidence for each chosen rule. See [selection task](references/select.md). Follow the requested budget, including a shared budget when one implementation PR supplies rules to multiple cases.
3. Bring material gaps that require a business decision to the responsible person. Record proposed or confirmed decisions with their source and status in a separate supplement. Freeze candidates, selections, and any supplements before coverage evaluation.

## Implementation check

Use the frozen rule to choose the state and operations in scope. Derive transitions from the requested source revision. Keep the expected result independent of implementation branches. Have a separate reviewer check that fixtures can arise in the code and that relevant decisions, failures, and observations are preserved. Then explore the agreed input bounds, record the first useful counterexample and the actual coverage, and check any finding against production source or a permitted service replay. Keep a model discrepancy, a source-confirmed issue, and a service reproduction distinguishable in the result. Stop after the requested stage.

## Historical rule benchmark

Use [coverage review](references/review.md) only after the selected rules have been frozen. For a blind run, use fresh, separate contexts for extraction, selection, and evaluation. Pass only the artifacts each role needs and keep the reviewer’s inputs outside the extraction packet. Benchmark scoring and sample provenance are defined by the selected benchmark.
