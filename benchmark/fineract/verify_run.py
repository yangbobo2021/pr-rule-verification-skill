#!/usr/bin/env python3
"""Verify a Fineract rule-extraction run and derive its direct-coverage counts."""

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re


ROOT = Path(__file__).resolve().parents[2]
BENCH = ROOT / "benchmark/fineract/frozen-v0"
CASES = {
    "E3-01": {5776},
    "E3-02": {6078},
    "E3-03": {5102},
    "E3-04": {4885},
    "E3-05": {1933},
    "E3-06": {4886},
    "E3-07": {1933, 4904},
}
SUPPLEMENT_RULES = {"BS-01", "BS-04", "BS-06"}
RESULTS = {"direct", "partial", "none"}
RULE_HEADING = re.compile(r"(?m)^### (E3-\d\d-R\d+)(?:[^\n]*)\n")
OWNER = re.compile(r"(?im)^\s*(?:-\s+)?\*{0,2}Owning PR\*{0,2}:\*{0,2}[ \t]*\*{0,2}#(\d+)")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def files_match(manifest, directory):
    for line in manifest.read_text(encoding="utf-8").splitlines():
        expected, name = line.split("  ", 1)
        actual = hashlib.sha256((directory / name).read_bytes()).hexdigest()
        require(actual == expected, f"Digest mismatch: {name}")


def candidate_rules(run):
    rules = {}
    for case, eligible_prs in CASES.items():
        source = (run / "candidates" / f"{case}.md").read_text(encoding="utf-8")
        headings = list(RULE_HEADING.finditer(source))
        for heading in headings:
            rule_id = heading.group(1)
            require(rule_id.startswith(case + "-"), f"Wrong case for {rule_id}")
            require(rule_id not in rules, f"Repeated rule ID: {rule_id}")
            metadata = OWNER.match(source, heading.end())
            require(metadata, f"Missing owning PR under {rule_id}")
            owner = int(metadata[1])
            require(owner in eligible_prs, f"Unexpected PR #{owner} for {rule_id}")
            rules[rule_id] = owner
    return rules


def frozen_selection(run, rules):
    rows = json.loads((run / "selection.json").read_text(encoding="utf-8"))
    selected = {}
    for row in rows:
        rule_id, pr = row["id"], row["pr"]
        require(rule_id in rules and rules[rule_id] == pr, f"Selection does not match candidate {rule_id}")
        require(rule_id not in selected, f"Repeated selection: {rule_id}")
        require(bool(row["reason"].strip()), f"Missing selection reason: {rule_id}")
        selected[rule_id] = pr
    counts = Counter(selected.values())
    require(all(n <= 3 for n in counts.values()), f"Shared PR budget exceeded: {counts}")
    return selected


def summarize(run, rules, selected):
    rows = json.loads((run / "assessment.json").read_text(encoding="utf-8"))
    require(set(rows) == set(CASES), "Expected one assessment per benchmark case")
    for case, row in rows.items():
        require(row["blind"] in RESULTS and row["supplement"] in RESULTS, f"Invalid label: {case}")
        require(set(row["supplement_rules"]) <= SUPPLEMENT_RULES, f"Invalid supplement ID for {case}")
        require(row["supplement"] != "direct" or row["supplement_rules"], f"Missing supplement ID for {case}")
        for rule_id in row["blind_rules"]:
            require(rule_id in selected and selected[rule_id] in CASES[case], f"Invalid cited selection: {rule_id} for {case}")
        require(row["blind"] != "direct" or row["blind_rules"], f"Missing evidence rule ID for {case}")
    blind = sorted(case for case, row in rows.items() if row["blind"] == "direct")
    supplement = sorted(case for case, row in rows.items() if row["supplement"] == "direct")
    return {
        "cases": len(CASES),
        "candidate_count": len(rules),
        "core_count": len(selected),
        "blind_direct": blind,
        "supplement_direct": supplement,
        "union_direct": sorted(set(blind) | set(supplement)),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run", type=Path)
    parser.add_argument("--selection-only", action="store_true", help="confirm candidate ownership and selection budget")
    args = parser.parse_args()
    try:
        files_match(BENCH / "SHA256SUMS", ROOT)
        files_match(args.run / "FROZEN_OUTPUT_SHA256SUMS", args.run)
        rules = candidate_rules(args.run)
        selected = frozen_selection(args.run, rules)
        if args.selection_only:
            print(json.dumps({"candidate_count": len(rules), "core_count": len(selected)}))
        else:
            print(json.dumps(summarize(args.run, rules, selected), indent=2))
    except (OSError, KeyError, ValueError) as exc:
        parser.exit(1, f"{exc}\n")


if __name__ == "__main__":
    main()
