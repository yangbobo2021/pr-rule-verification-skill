---
name: rule-to-tla
description: Build and independently review a bounded TLA+ implementation model from fixed source and business rules, then run TLC to check observable behavior. Use when testing a workflow, assessing a rule against a specific revision, or diagnosing a model counterexample.
---

# Check an implementation against a rule

Use the exact rule and requested revision. For a blind run use only the supplied material. Share a model for related checks and keep each check's own conditions.

## Trace the implementation before abstracting it

Have a separate reader make a short path map from source. For each promised result, follow entry → actual inputs → producer → write or failure → commit and readback. Cite executable files, functions and lines. Record **the smallest input that separates two paths**, the intermediate values on each, and what the caller does with each return value. Include an ordinary success. List any unresolved assumption.

Cover reachable alternatives that change the outcome. Check dispatch, argument conversions, helper guards and skipped calls before merging paths. Where relevant:

- Follow each collection from loading through each filter to its final consumer. For populated and empty cases, show whether the consumer runs, what previous state remains, and whether anything is written.
- Follow the identity of each retained, replaced or removed record through every referring owner and storage constraint. Exercise nonempty relationships. Revisit a record persisted before the change as well as a new one. Cross these histories with strategies that rebuild records differently.
- For shared state, compare what each participant reads, validates and writes at each interleaving point. State the external guarantees used. Include overlapping successes.
- Exercise basic input classes separately before mixing them. Cross modes with boundaries that affect which inputs contribute. Distinguish event time from execution order.

## Model and check

Check the map against source. Give every distinct decision affecting a promised outcome an executable case or explain the missing coverage. Reduce numeric ranges and record counts before dropping a decision. Separate small scenarios within one model if needed.

Record state, reachable initialization, events, parameters, steps and bounds. Derive Init and Next from the actual operations, including failures, persistence and rollback. Do not assign ideal outputs or invent failure switches.

Derive properties independently from the rule, original inputs or independent history. Separate required success from its effects. Check open alternatives separately. Give each property a reachable trigger at the point of observation, independent of the result being tested.

Run TLC on types, triggers and individual properties. Save the complete bounded state count and each first counterexample. Separate unreachable checks and errors from passes.

## Review and report

Have a fresh reviewer verify source paths, initial histories, omitted cases and independence of expectations, including on passes. Preserve the path map, model, configuration, commands, tool version, counts, timing, traces and review. Distinguish model evidence, source support and actual service observations.

Use the supplied execution contract when available. For standalone checks, see [the local TLC runner](references/running.md).
