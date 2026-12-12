---
name: rule-to-tla
description: Build and independently review a bounded TLA+ implementation model from fixed source and business rules, then run TLC to check observable behavior. Use when testing a workflow, assessing a rule against a specific revision, or diagnosing a model counterexample.
---

# Check an implementation against a rule

Use the exact rule and requested revision. In a blind run use only the supplied material. Share one model across related checks while preserving each check's own conditions.

## Find the state that matters

Before writing TLA+, follow each promised result from its public entry through the actual producer to the last write, commit and readback. Identify distinct paths to the same result. Keep their guards, early exits, failure handling and rollback separate until you can show they agree. Cite files, functions and lines.

Test a simplification by looking for two reachable histories it would collapse. Could the next operation distinguish them? Keep the smallest pair that exposes the difference. In particular, where relevant:

- For a derived value, trace the exact inputs each path loads, filters or carries over. Exercise empty and populated inputs with prior state. Compare supported modes, including ordinary success in each.
- When objects are removed or rebuilt, follow all owners of references to the old objects through persistence. Give optional related data a nonempty case, then execute an operation that revisits it. Preserve identity when equal values can refer to different records.
- For shared results, track what each participant actually reads, when it reads it and what it uses to compute and validate a write. A lock on one object need not refresh earlier reads or related data. Explore supported isolation behaviors explicitly, including overlapping successes. Document external assumptions.

## Model and check

Record state, reachable initialization, event parameters, execution steps, bounds and omissions. Derive Init and Next from source. Use small input combinations and real interleaving points. Derive outcomes from these steps. Avoid assigning the expected result, inventing failures or assuming a write always commits.

Write each property from the rule, using original inputs or independent history. Check required success, rejection and observable state. Check open alternatives separately. Show a reachable trigger for each check using actual events and conditions, independent of whether the promised result occurred.

Run TLC on types, reachability and individual properties. Save a completed bounded search and the first failing trace for each violation. Separate errors and unreachable checks from passes.

## Review and report

Have a fresh reviewer trace examples back to executable source, verify the initial history and independent expectations, and challenge omitted paths even on passes. Preserve the model, checks, configuration, commands, tool version, counts, timing, traces and review. Distinguish model evidence, source support and actual service observations.

Use the supplied execution contract when available. For standalone checks, see [the local TLC runner](references/running.md).
