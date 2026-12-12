---
name: rule-to-tla
description: Build and independently review a bounded TLA+ implementation model from fixed source and business rules, then run TLC to check observable behavior. Use when testing a workflow, assessing a rule against a specific revision, or diagnosing a model counterexample.
---

# Check an implementation against a rule

Use the exact rule and requested revision. In a blind run use only the supplied material. Share one model across related checks while preserving each check's own conditions.

## Find the state that matters

Use the original feature requirements, change and tests when available. Find which changed behaviors can affect this rule, including data prepared by a different operation. Keep a small working example of each. Cross it with the rule's later operations, including an operation on a record that already existed before the change. Preserve prerequisites together, even if each has a separate example. Reduce data sizes first. The rule defines the checks and the requested source revision defines the behavior.

Before writing TLA+, follow each promised result from its public entry through the actual producer to the last write, commit and readback. Identify distinct paths to the same result. Keep their guards, early exits, failure handling and rollback separate until you can show they agree. Cite files, functions and lines.

Test a simplification by looking for two reachable histories it would collapse. Could the next operation distinguish them? Keep the smallest pair that exposes the difference. In particular, where relevant:

- For a derived value, trace what each caller loads, filters and passes on. Distinguish no input from input that becomes empty. Does the producing function run? Keep prior state and test ordinary success in each supported mode.
- When objects are removed or rebuilt, trace each old and new identity through all owners, storage constraints and readback. Run the changed operation with live dependent records. Check what remains reachable through the other owners at commit and on a second operation. Equal values can still refer to different records.
- For shared results, track what each participant actually reads, when it reads it and what it uses to compute and validate a write. A lock on one object need not refresh earlier reads or related data. Explore supported isolation behaviors explicitly, including overlapping successes. Document external assumptions.

## Model and check

Record state, reachable initialization, event parameters, execution steps, bounds and omissions. Derive Init and Next from source. Use small input combinations and real interleaving points. Derive outcomes from these steps. Avoid assigning the expected result, inventing failures or assuming a write always commits.

Write each property from the rule using original inputs or independent history. Check required success and each effect separately. Include rejections. Check open alternatives separately. Give each check its own reachable trigger at the point of observation, independent of whether the promised result occurred.

Run TLC on types, reachability and individual properties. Save a completed bounded search and the first failing trace for each violation. Separate errors and unreachable checks from passes.

## Review and report

Have a fresh reviewer trace examples back to executable source, verify the initial history and independent expectations, and challenge omitted paths even on passes. Preserve the model, checks, configuration, commands, tool version, counts, timing, traces and review. Distinguish model evidence, source support and actual service observations.

Use the supplied execution contract when available. For standalone checks, see [the local TLC runner](references/running.md).
