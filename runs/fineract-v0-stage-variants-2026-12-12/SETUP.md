# Replay and evidence

The two variants and decision criteria were frozen before the first blind task in [the run protocol](PROTOCOL.md). Compare each variant with [v0](https://github.com/yangbobo2021/pr-rule-verification-skill/tree/v0). The selection variant changes only the selection reference; the extraction variant changes only the extraction reference. Both keep the Skill entrypoint and the review rubric unchanged.

- Selection uses the exact seven candidate files from the previous v0 run. The archived candidate SHA-256 manifest matches the v0 run byte for byte. Provide the candidate files, contemporaneous feature packets, the common Skill entrypoint, and the selection-variant reference to a fresh agent. Use the original priority-selection task and three-per-PR rule budget.
- Extraction runs seven fresh agents. Each receives its own feature packet, the common Skill entrypoint, and the extraction-variant reference. Use the original extraction task with case-local rule IDs and owning PRs. Freeze their outputs before creating a fresh selection session. Give that selection session the v0 selection reference, the fresh candidates, and the original feature packets, with the original task and budget.
- Each evaluation runs in a fresh agent session after the selected wording is frozen. Supply the selected and full-candidate rules, the applicable source packets, the v0 rubric, and the frozen historical case registry and observations. Record coverage for candidates and selected rules separately. Direct coverage requires an observable failure under a documented applicable condition. Supply no target, old score, supplements, or results from the other arm. Use the parent runtime's default model for all agents.
- Reuse the unchanged [business supplement review](../fineract-v0-rules-2026-12-12/SUPPLEMENT_REVIEW.md) and its raw scores. Combine direct results by sample ID. Do not combine the two arms.

Verify the archived scores from the repository root.

    python3 -B benchmark/fineract/verify_run.py runs/fineract-v0-stage-variants-2026-12-12/selection
    python3 -B benchmark/fineract/verify_run.py runs/fineract-v0-stage-variants-2026-12-12/extraction

Each arm records raw candidates, the selection, frozen wording and digests, the independent review, and the results compared with v0. Packet boundaries were enforced through separate contexts, staged copies and role instructions.
