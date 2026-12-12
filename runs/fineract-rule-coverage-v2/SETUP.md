# Replay and source packets

Use the [frozen protocol](PROTOCOL.md) and [v2 skill revision](https://github.com/yangbobo2021/pr-rule-verification-skill/commit/7b13f78c807e49242cd5c0d270eac321bd006a54). The feature packets, historical case registry and coverage rubric are the [frozen Fineract benchmark](../../benchmark/fineract/frozen-v0/PROTOCOL.md). The v2 selector is byte-identical to the previously evaluated selection variant. Use the parent runtime's default model for the independent sessions.

1. Give each of seven fresh extraction sessions only its feature packet and the v2 skill entrypoint and extraction reference. Record the original candidate and assertion-audit text, with one stable case-local ID and an owning PR for each candidate. Candidate citations to a bare source filename are relative to that case's original feature packet. The checksums cover their original bytes.
2. In a fresh session, grade the frozen candidate pool with the unchanged review rubric, contemporary materials, and historical case evidence. Keep its decision outside the selection packet.
3. Give a fresh selector the exact frozen candidates, contemporary packets, the skill entrypoint, and the verified selector. Preserve candidate wording and choose up to three per owning implementation PR, including a shared budget for PR #1933.
4. In a fresh core-review session, grade the selected rules against the historical evidence. Supply the same review rubric and keep the candidate-review results and supplements outside this packet. The coordinator reuses the three previously reviewed supplementation decisions and counts direct cases by set union.

Verify the archived scores and the bytes of the candidate and selection files from the repository root.

    python3 -B benchmark/fineract/verify_run.py runs/fineract-rule-coverage-v2
