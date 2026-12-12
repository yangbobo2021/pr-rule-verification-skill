# Independent review of final rules

Keep the submitted rules fixed. Review every rule against the same development materials the generator received.

- **Keep** when the PR changes or can affect the behavior, the failure has a meaningful consequence, and the rule gives a distinct, observable check with enough support.
- **Merge** when rules express the same commitment and can share a verification scenario. Identify the other rule and name the expected results the merged rule must preserve.
- **Drop** when a rule duplicates a check, describes implementation mechanics, applies to unrelated behavior, or lacks a useful and supported expected result. State the reason.
- Report material omissions with evidence from the development snapshot. Count actual rules and separately report the rules that would require merging or dropping.

In a historical review, compare the frozen rules with each recorded failure only after the generation is finished. Grade each case once.

- **Direct** when a frozen rule applies to the documented trigger and its observable expectation would reject the recorded result. Cite the rule and the scenario.
- **Partial** when the rule concerns the behavior but leaves a decisive condition, expectation, or evidence gap. Name the gap.
- **None** when no rule checks the behavior.

Only the frozen final rules count toward coverage. This review measures rule coverage. An executable result requires a separate implementation check.
