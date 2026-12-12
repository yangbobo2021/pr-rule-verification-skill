---
name: pr-rule-verification
description: Derive verifiable business rules from a feature PR and optionally check its implementation against them. Use for evidence-backed rule extraction, implementation checks, or historical rule-coverage evaluation.
---

# PR rule verification

Fix the source revision. [Extract candidates](references/extract.md) from the feature description, requirements, diff and contemporary tests. Have a separate agent [select core rules](references/select.md) within the agreed per-PR budget, shared across cases where appropriate. Record business decisions separately with source and confirmation status. Freeze the rules and supplements before scoring.

For blind benchmarks, use separate fresh contexts for extraction, selection and [coverage review](references/review.md). Give each role only its inputs. Hold historical defects, fixes and prior answers for the evaluator. Follow the benchmark's scoring and source protocol.

For implementation checks, use the rule to set scope and expected results and the fixed source to derive behavior. Independently review fixture reachability, relevant branches, failures and observations. Explore agreed bounds and record coverage and a useful counterexample. Distinguish model discrepancies, source-confirmed issues and permitted service reproductions. Stop at the requested stage.
