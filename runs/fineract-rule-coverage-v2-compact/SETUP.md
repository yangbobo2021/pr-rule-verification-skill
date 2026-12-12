# Replay and source packets

Use the [frozen compact protocol](PROTOCOL.md), the [compact Skill](https://github.com/yangbobo2021/pr-rule-verification-skill/commit/7dc0285377f6773b977db84abbc3d47599328e41), and the [original V2 run setup](../fineract-rule-coverage-v2/SETUP.md). The sequence, allowed sources, fresh agent contexts, default model policy, output formats, reviewer rubric, and selection budget are the same as in V2. The three role-facing instruction files named in the protocol are the text being compared.

1. Give each of seven independent extractors its source packet and the compact entrypoint and extraction reference. Freeze the raw Markdown outputs.
2. Give an independent reviewer the full candidate set, the unchanged rubric and the historical evidence. Freeze its assessment and keep it out of subsequent role packets.
3. Have a fresh selector use the compact entrypoint and selection reference, the contemporaneous sources, and the raw frozen candidates. Freeze the choice before giving another reviewer the selected rules, original evidence and unchanged rubric.
4. Compare candidate coverage and core coverage with the original V2 by case ID. Combine the core assessments with the exact prior business-supplement assessment and count the union.

Compare descriptions by splitting the original and compact file contents on whitespace. Use the same convention for generated candidate and core Markdown; these are document-size counts. Bare source filenames in raw rule evidence refer to each case's original feature packet, as in V2.

Verify archived candidate and selection hashes, owning-PR budgets and selected and supplemented coverage from the repository root.

    python3 -B benchmark/fineract/verify_run.py runs/fineract-rule-coverage-v2-compact
