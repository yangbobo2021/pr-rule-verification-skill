---
name: pr-rule-verification
description: Identify the business rules worth formally verifying for a feature pull request. Use to derive observable commitments from a PR, review the resulting rules, or check a fixed implementation against them.
---

# PR rule verification

## Deliver one final list

Start with the fixed feature requirements, PR diff, and actual test assertions. Trace the changed data or decision across the affected workflow. When it depends on existing behavior, read the related API contract, code, and tests from the same development snapshot.

Check what the change must preserve. Follow newly linked data through the existing operations on its owner. In multi-item or concurrent work, check the state of successful items and shared results as well as the failed item. Apply supported configurations and time ranges beyond the test fixture. When the change filters or summarizes history, include a quiet window with relevant earlier state. When several items affect a shared result, check the final shared value as well as individual records. Use these checks where the PR can alter the outcome.

Use the feature goal, contemporary evidence, and comparable workflows to decide the expected behavior. Distinguish operational results such as overall status from what is saved or changed. Use code to trace effects and explain existing behavior, and use requirements, test assertions, and comparable business precedent to justify the expected outcome.

- **Settled** when the evidence makes one interpretation clearly stronger. State the exact observable expectation. A strong inference can qualify when its reasoning is explicit.
- **Needs confirmation** when materially different outcomes remain plausible or the evidence conflicts. State the exact decision, the triggering situation, the plausible choices and their observable effects, and why the available evidence leaves the choice open. Preserve any shared or independently established requirement.

Write the smallest list worth modeling. Use one settled item for checks that share a business workflow and model. Put only shared preconditions in the item’s applicability and trigger. Pair each observable check with its own extra conditions. Verify that each check still applies when the other checks’ conditions are absent. Add a confirmation item when the choice changes a material business outcome in an affected workflow, and group its alternatives under that decision. Treat fixture variants and technical details as evidence or subchecks where they affect the same promise. Give each item a stable ID, owning PR, applicability, trigger, status, and precise evidence. In a blind evaluation use only the supplied development materials.

## Review the frozen rules

Check relevance, distinct verification value, and whether each decision is specific enough to verify. In a historical evaluation, freeze the final list before revealing later defect evidence. Use [independent review](references/review-final.md) to report concision and defect coverage.

## Check an implementation when requested

Use a settled expectation to choose the state and operations in scope. A choice that needs confirmation can be explored under its stated alternatives until there is a settled expectation. Derive transitions from the requested source revision. Keep expected results independent of the implementation. Review whether the model preserves relevant paths, failures, and observations. Explore the agreed bounds, save useful counterexamples, and check findings against production source or a permitted service replay. Report the evidence reached for each finding.
