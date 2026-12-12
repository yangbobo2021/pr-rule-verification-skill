# Independent coverage review task

Review only frozen candidates, selected rules, source packets, known defect evidence and (in a separate pass) the frozen business supplements. Do not revise rules. For each sample, compare one documented trigger and observed wrong result with the wording frozen before this review. Classify coverage as direct, partial, or none for each rule set.

- Direct means all operative conditions match a documented scenario, including applicable configuration and previous operations, and the rule's expected observation rejects a recorded result. Cite both sides and name the source or test supporting the rule's relevant scope. An evidence-backed inference can qualify.
- Partial means the same behavior is concerned but a condition, supported scope, or failure observation is missing. Say exactly what is missing. A successful ordinary operation does not by itself establish behavior after another account fails.
- None means no relevant frozen rule addresses that behavior.
- Use the broader unselected candidates only for diagnosis. Separate lack of contemporary evidence, a candidate missed by extraction, a usable candidate left out at selection, and a missing or unsupported condition or observation.

Evaluate blind selection and business supplements independently. For each direct result quote only the necessary rule text and cite the moment, condition and failed observable. Treat assumptions and inferences according to their source. One defect counts once, even when several rules address it. Keep per-case evidence and counts for direct blind, direct supplement, and their union. This is static coverage; an executable detection result requires a separate check.
