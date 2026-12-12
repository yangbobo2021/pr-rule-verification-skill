---
name: pr-rule-verification
description: Identify the business rules worth formally verifying for a feature pull request. Use to derive observable commitments from a PR, review the resulting rules, or check a fixed implementation against them.
---

# PR rule verification

## Deliver the final business rules

Read the fixed feature requirements, PR description, diff, and tests. Trace the changed data or decision through its existing business workflow. Ask what must still be true when a related operation runs later, when valid configurations or time windows differ from the test, or when one item in a multi-item operation fails. Treat the test's fixture and the current code path as evidence of exercised scope. Establish the full rule scope from the business promise.

State the ordinary guarantee first. Add exceptional results under their own conditions so the guarantee still applies in successful paths and when failures are silent. When the sources leave an interaction implicit, infer the most likely business result from the new relationship, comparable behavior, and the old commitments the change should preserve. Label the inference and its reasoning. When sources conflict, use the narrowest guarantee they support together and record the conflict if it affects the result.

Deliver only the final rules worth building a formal check for. Group checks that share the same business workflow and model state, preserving the observations that could fail independently. Keep another rule when omitting it would leave a material failure that the remaining checks cannot catch. Prioritize interacting operations, durable state, and cross-item effects. Include ordinary field, setup, and response details only where they control a meaningful business outcome. The PR determines the size of the list.

For each rule give its owning PR, applicability, triggering operation, observable expectation, and precise evidence. Use a stable rule ID. In a blind evaluation use only the supplied development materials.

## Review the frozen rules

Check relevance, distinct verification value, and whether the rules state enough to judge an actual result. In a historical evaluation, freeze the final list before revealing later defect evidence. Use [independent review](references/review-final.md) to report concision and defect coverage.

## Check an implementation when requested

Use the frozen rule to choose the state and operations in scope. Derive transitions from the requested source revision. Keep expected results independent of the implementation. Review whether the model preserves relevant paths, failures, and observations. Explore the agreed bounds, save useful counterexamples, and check findings against production source or a permitted service replay. Report the evidence reached for each finding.
