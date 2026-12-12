---
name: pr-rule-verification
description: Identify the business rules worth formally verifying for a feature pull request. Use to derive observable commitments from a PR, review the resulting rules, or check a fixed implementation against them.
---

# PR rule verification

## Deliver the final business rules

Start with the fixed feature requirements, PR diff, and actual test assertions. Trace the changed data or decision across the affected workflow. When it depends on existing behavior, read the related API contract, code, and tests from the same development snapshot.

Check what the change must preserve. Follow newly linked data through the existing operations on its owner. In multi-item or concurrent work, check the state of successful items and shared results as well as the failed item. Apply valid configurations and time ranges supported by the business behavior, including those outside a test fixture. Use these checks only where the PR can alter the outcome.

Write each general guarantee with the conditions it genuinely needs. Put scenario-specific promises under their own conditions, including when they share one rule. When the sources are silent about a new interaction, infer the most plausible result from the stated goal and comparable local behavior. Make the inferred result explicit and cite the reasoning. Where conflicting evidence prevents a single result, keep the strongest common guarantee.

Deliver the smallest final set that preserves the distinct failures worth verifying. Group observations that share the same business workflow and model state. Keep a separate rule when it requires a different check and removes a material risk. Include field or setup details only when they determine a business outcome.

For each rule give its owning PR, applicability, triggering operation, observable expectation, and precise evidence. Use a stable rule ID. In a blind evaluation use only the supplied development materials.

## Review the frozen rules

Check relevance, distinct verification value, and whether the rules state enough to judge an actual result. In a historical evaluation, freeze the final list before revealing later defect evidence. Use [independent review](references/review-final.md) to report concision and defect coverage.

## Check an implementation when requested

Use the frozen rule to choose the state and operations in scope. Derive transitions from the requested source revision. Keep expected results independent of the implementation. Review whether the model preserves relevant paths, failures, and observations. Explore the agreed bounds, save useful counterexamples, and check findings against production source or a permitted service replay. Report the evidence reached for each finding.
