# Fineract · Rule extraction benchmark v0

Evaluate the extraction stage on seven previously selected historical cases. The unit is one known defect (E3-01 to E3-07) and the budget is at most three blind core rules per unique implementation PR. PR #1933 is shared across E3-05 and E3-07. Choose its three slots across both sets once; these chosen rules are eligible for either mapped sample. E3-07 may also use rules owned by #4904. For the other samples only the PR(s) in the frozen map are eligible.

## Frozen inputs and sequence

1. Run independent fresh extraction sessions. For each session provide only its directory under blind/ plus the exact frozen Skill and its extraction reference. Use the included development-time materials. Local snapshots preserve the historical diff, commit text and contemporary descriptions; feature tests are in the diff.
2. Freeze all candidates before selection. In another fresh session provide only these candidates, the blind packets, the Skill and selection reference. Preserve wording. Record IDs, owners, rationales and omitted checks. Freeze the selection before giving any agent the oracle.
3. In a new session provide the frozen output, frozen packets and the review directory. Apply the three-class rubric in the Skill to the blind rules first, then to the fixed three business supplements. Supplements were previously supplied by a simulated business owner; this stage measures their contribution separately and does not claim they came from the PR. For historical corroboration use linked public issues, repairs and tests if helpful.
4. Count direct blind coverage out of seven and direct supplement coverage both out of its three supported cases and out of seven. Count direct coverage of the union out of seven; a case covered by both counts once. Report partial cases separately and distinguish extraction, prioritization and evidence gaps. This round carries out static evidence review.

Candidate and selection hashes, allowed packet paths, per-case judgements, scores, and the Skill revision belong in the run record. Historical numbers are held by the coordinator for final comparison, separate from the evaluator. The seven examples are a development set for the Skill; these scores are about the fixed set.
