# How this run was conducted

- Input revision: **10bc3f39b9f3a081f4cd788c685d36fdd555d352**, tag v0. See the [fixed protocol](../../benchmark/fineract/frozen-v0/PROTOCOL.md) and [input digests](../../benchmark/fineract/frozen-v0/SHA256SUMS).
- Extraction used seven independent Codex child sessions with conversation inheritance disabled. Each one received a temporary directory containing only its matching blind packet, the Skill, and the extraction reference. The task directed it to read MATERIALS.md first, follow extraction only, stay within the packet, write CANDIDATES.md with case-local rule IDs and owning PR, and give sources and material gaps. The coordinator copied each result to candidates/ under its case ID.
- One fresh session performed core selection using the seven candidate files, the contemporaneous materials, the Skill, and the selection reference. Its task was to preserve candidate wording, choose at most three rules per owning PR across all cases, and give a reason and omitted checks. No past scores or historical fault labels were passed to that session.
- A fresh coverage evaluator received the frozen candidates and selections, contemporaneous materials, the review reference, and the fixed reviewer material. It assessed blind coverage without access to supplements. A separate fresh evaluator received the three frozen simulated supplements and the same historical case evidence, without access to the blind selection or assessment. The coordinator added the comparison with the prior run after scoring.
- The sessions used the parent runtime's default model. Separation was by distinct sessions, allowlisted input copies, and restrictions in the role requests.

Run from the repository root to check archived inputs, frozen outputs, rule selections and scores.

    python3 -B benchmark/fineract/verify_run.py runs/fineract-v0-rules-2026-12-12
