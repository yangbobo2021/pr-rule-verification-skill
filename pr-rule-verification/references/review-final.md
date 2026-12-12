# Independent review of final items

Review the frozen list against the same development materials the generator received.

- **Keep** when the PR can affect the behavior, the consequences matter, and the item states an observable expectation or a specific business decision with evidence.
- **Merge** when items share a verification scenario and a combined item can preserve their independent checks or decisions. Name the target and the checks to keep.
- **Drop** when an item duplicates another check, concerns unrelated behavior or implementation mechanics, or raises a question too vague or speculative to guide a check. Give the reason.
- Flag a claimed certainty when the materials leave competing outcomes plausible. Flag a confirmation point when the materials clearly settle it. Keep classification feedback separate from concision decisions.

After generation and freezing, compare each historical defect with the exact applicable items. Count each defect once.

- **Settled** coverage requires an applicable settled expectation that rejects the recorded result.
- **Needs confirmation** coverage requires an applicable, evidence-backed decision with distinct observable choices. At least one listed choice must reject the recorded result. State which choice would reject it.
- **Partial** means the relevant behavior was identified with a missing condition, decision, or observable distinction. **None** means no item addresses it.

Report settled and needs-confirmation coverage separately and count both in the total. A pending choice identifies a scenario worth verifying. An implementation verdict uses a settled expectation.
