---
name: pr-rule-verification
description: Identify the business rules worth formally verifying for a feature pull request. Use to derive observable commitments from a PR, review the resulting rules, or check a fixed implementation against them.
---

# PR rule verification

## Deliver the final business rules

Start with the fixed feature requirements, PR diff, and actual test assertions. Trace the changed data or decision across the affected workflow. When it depends on existing behavior, read the related API contract, code, and tests from the same development snapshot.

Check what the change must preserve. Follow newly linked data through the existing operations on its owner. In multi-item or concurrent work, check the state of successful items and shared results as well as the failed item. Apply valid configurations and time ranges supported by the business behavior, including those outside a test fixture. Use these checks only where the PR can alter the outcome.

Give every check only the conditions it genuinely needs. Infer the most plausible result for an unstated interaction from the stated goal and the comparable workflow with the same unit of work. A run's status and its durable results are separate observations. When items are processed and reported independently, preserve successful items through a local failure unless a business requirement makes the whole operation atomic. Use current transaction boundaries to explain actual behavior. Mark inferred expectations and cite their rationale. Where evidence conflicts, state the strongest shared guarantee.

Deliver the smallest final set worth modeling. Use one rule for observations and scenario variants that share a business workflow and model, with distinct checks under their own conditions. Keep a standalone rule when it protects a material failure that calls for a different model or operation sequence. Include ordinary field, setup, and response details only where they control a meaningful business outcome.

For each rule give its owning PR, applicability, triggering operation, observable expectation, and precise evidence. Use a stable rule ID. In a blind evaluation use only the supplied development materials.

## Review the frozen rules

Check relevance, distinct verification value, and whether the rules state enough to judge an actual result. In a historical evaluation, freeze the final list before revealing later defect evidence. Use [independent review](references/review-final.md) to report concision and defect coverage.

## Check an implementation when requested

Use the frozen rule to choose the state and operations in scope. Derive transitions from the requested source revision. Keep expected results independent of the implementation. Review whether the model preserves relevant paths, failures, and observations. Explore the agreed bounds, save useful counterexamples, and check findings against production source or a permitted service replay. Report the evidence reached for each finding.
