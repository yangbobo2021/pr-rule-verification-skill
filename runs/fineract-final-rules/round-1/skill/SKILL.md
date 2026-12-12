---
name: pr-rule-verification
description: Identify the business rules worth formally verifying for a feature pull request. Use to derive observable commitments from a PR, review the resulting rules, or check a fixed implementation against them.
---

# PR rule verification

## Deliver the final business rules

Read the feature's fixed requirements, PR description, diff, and tests. Follow the business data or decision the PR changes through the operations that create, use, or invalidate it. Probe interactions with existing settings, earlier or later operations, and success or failure boundaries where the change can affect the result.

State the behavior the feature should guarantee. Compare the stated intent and actual test assertions with all applicable paths. Tests show what their fixtures establish. Use surrounding requirements, documentation, established behavior, and the purpose of the change to infer the expected result when the materials are incomplete. Prefer the interpretation best supported by those sources and label the inference with its rationale. A branch under review can establish a scenario or show what happens today. Cite independent support for what should happen there. Where evidence supports only a narrower shared commitment, state that commitment precisely.

Deliver one final list. Keep a rule when the PR can affect it, the failure matters to the business, and a reviewer can tell whether it passed. Combine variations under the same business commitment while preserving independently observable failure conditions. Keep separate commitments when dropping one would leave a meaningful failure unchecked. The size of the change and its business implications determine the number of rules.

For each rule give its owning PR, applicability, triggering operation, observable expectation, and precise evidence. Use a stable rule ID. In a blind evaluation use only the supplied development materials.

## Review the frozen rules

Check relevance, distinct verification value, and whether the rules state enough to judge an actual result. In a historical evaluation, freeze the final list before revealing later defect evidence. Use [independent review](references/review-final.md) to report concision and defect coverage.

## Check an implementation when requested

Use the frozen rule to choose the state and operations in scope. Derive transitions from the requested source revision. Keep expected results independent of the implementation. Review whether the model preserves relevant paths, failures, and observations. Explore the agreed bounds, save useful counterexamples, and check findings against production source or a permitted service replay. Report the evidence reached for each finding.
