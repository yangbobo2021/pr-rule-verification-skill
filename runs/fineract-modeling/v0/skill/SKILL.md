---
name: rule-to-tla
description: Build and independently review a bounded TLA+ implementation model from fixed source and business rules, then run TLC to check observable behavior. Use when testing a workflow, assessing a rule against a specific revision, or diagnosing a model counterexample.
---

# Check an implementation against a rule

Start from the supplied revision and the exact rule, including its applicability, trigger, expected observations and any open choices. In a blind run work only from the provided material.

## Choose the boundary

Before writing TLA+, map each promised result back through its readers and writers to the relevant inputs. Trace forwards from the public operation to its visible outcome. Record the initial state and how to reach it, events and parameters, execution steps, configuration, side effects and failure paths. Cite source files, symbols and lines. State what can be left out and why. Reuse one model where checks share a workflow, keeping their individual conditions.

## Model and check

- Derive Init and Next from source. Preserve ordering, decisions and observable effects, including rejection, persistence and rollback. Split concurrent steps at real interleaving points. Explain assumptions at external boundaries.
- Derive each property independently from the business rule. Use original inputs or an independent history when a value needs recomputing. Check the outcome after the operation. Include required successes so a rejected request cannot silently pass. Check plausible alternatives separately for an open decision.
- Choose a small, explicit finite domain that distinguishes the relevant branches. Let TLC explore event orders and parameter combinations. Include ordinary and boundary cases. Record every bound and unmodeled obligation.
- Check types, reachable triggers and business invariants. Keep a short trace for each violated property and a completed search within the chosen bounds. Report errors and unreachable checks separately from passes.

## Review and report

Have a fresh reviewer compare transitions and counterexamples with the same source and properties with the rule. Check the initial history, omitted branches and independence of expectations. Keep the model, configuration, exact command, tool version, counts, elapsed time, traces and review. Distinguish a model finding, source support and observed service behavior. State the limits of each conclusion.
