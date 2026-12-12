#!/usr/bin/env python3
"""Verify a Fineract rule-extraction run and derive its coverage counts."""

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
ITEM_STATUSES = {"settled", "needs_confirmation"}
DECISION_RESULTS = ITEM_STATUSES | {"partial", "none"}
FINAL_DECISIONS = {"keep", "merge", "drop"}
RULE_HEADING = re.compile(r"(?m)^### (E3-\d\d-R\d+)(?:[^\n]*)\n")
OWNER = re.compile(r"(?im)^\s*(?:-\s+)?\*{0,2}Owning PR\*{0,2}:\*{0,2}[ \t]*\*{0,2}#(\d+)")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def files_match(manifest, directory, *, prefix=""):
    for line in manifest.read_text(encoding="utf-8").splitlines():
        expected, name = line.split("  ", 1)
        if not name.startswith(prefix):
            continue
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


def final_rules(run, *, decision_aware=False):
    packets = {}
    for case, owners in CASES.items():
        for pr in owners:
            # The first listed packet is the primary source for a shared PR.
            packets.setdefault(pr, case)
    rules = {}
    counts = Counter()
    decisions = {}
    for pr, case in sorted(packets.items()):
        document = json.loads((run / "rules" / f"PR-{pr}.json").read_text(encoding="utf-8"))
        require(document["pr"] == pr, f"Wrong PR in PR-{pr}.json")
        counts[pr] = 0
        for rule in document["rules"]:
            rule_id = rule["id"]
            require(re.fullmatch(fr"PR-{pr}-R[0-9]+", rule_id), f"Invalid rule ID: {rule_id}")
            require(rule_id not in rules, f"Repeated rule ID: {rule_id}")
            for field in ("applies", "trigger", "rationale"):
                require(rule[field].strip(), f"Missing {field} for {rule_id}")
            if decision_aware:
                status = rule["status"]
                require(status in ITEM_STATUSES, f"Invalid status for {rule_id}")
                if status == "needs_confirmation":
                    options = rule["options"]
                    require(rule["question"].strip(), f"Missing confirmation question for {rule_id}")
                    require(isinstance(options, list), f"Invalid alternatives for {rule_id}")
                    require(all(isinstance(option, str) and option.strip() for option in options),
                            f"Blank confirmation option for {rule_id}")
                    require(len({option.strip().casefold() for option in options}) == len(options) >= 2,
                            f"Expected at least two distinct options for {rule_id}")
                    require("expected" not in rule, f"A pending decision cannot assert an expectation: {rule_id}")
                    decisions[rule_id] = (status, len(options))
                else:
                    require("question" not in rule and "options" not in rule,
                            f"Unexpected confirmation fields for {rule_id}")
                    decisions[rule_id] = (status, 0)
            if not decision_aware or rule["status"] == "settled":
                require(rule["expected"].strip(), f"Missing expected result for {rule_id}")
            require(rule["basis"], f"Missing source for {rule_id}")
            for source in rule["basis"]:
                source_name = source["file"]
                require(Path(source_name).name == source_name, f"Invalid source file: {source_name}")
                packet_file = BENCH / "blind" / case / source_name
                if not packet_file.is_file():
                    packet_file = run / "context" / str(pr) / source_name
                require(source["kind"] in {"requirement", "test", "inference"}, f"Invalid source kind for {rule_id}")
                line_count = len(packet_file.read_text(encoding="utf-8").splitlines())
                require(1 <= source["start"] <= source["end"] <= line_count, f"Invalid citation for {rule_id}")
            rules[rule_id] = pr
            counts[pr] += 1
    return rules, dict(counts), decisions


def summarize_final(run, rules, counts, item_decisions=None):
    decisions = json.loads((run / "concision.json").read_text(encoding="utf-8"))
    require(set(decisions) == set(rules), "Expected one concision decision per final rule")
    for rule_id, row in decisions.items():
        require(row["status"] in FINAL_DECISIONS, f"Invalid concision decision: {rule_id}")
        require(row["reason"].strip(), f"Missing concision reason: {rule_id}")
        if row["status"] == "merge":
            target = row["with"]
            require(target in rules and target != rule_id, f"Invalid merge target: {rule_id}")
    reviews = json.loads((run / "coverage.json").read_text(encoding="utf-8"))
    require(set(reviews) == set(CASES), "Expected one coverage decision per benchmark case")
    valid_results = RESULTS if item_decisions is None else DECISION_RESULTS
    by_status = {status: [] for status in sorted(valid_results)}
    for case, row in sorted(reviews.items()):
        status = row["status"]
        ids = row["rules"]
        require(status in valid_results and row["reason"].strip(), f"Invalid coverage decision: {case}")
        for rule_id in ids:
            require(rules.get(rule_id) in CASES[case], f"Invalid cited final rule: {rule_id} for {case}")
        if status == "direct":
            require(ids, f"Missing direct evidence for {case}")
        if status in ITEM_STATUSES:
            require(ids and all(item_decisions[rule_id][0] == status for rule_id in ids),
                    f"Coverage status and cited items disagree for {case}")
        if status == "needs_confirmation":
            require(len(ids) == 1, f"Identify one decisive confirmation item for {case}")
            option = row["option"]
            require(type(option) is int and 1 <= option <= item_decisions[ids[0]][1],
                    f"Invalid observable alternative for {case}")
        by_status[status].append(case)

    summary = {
        "cases": len(CASES),
        "final_rule_count": len(rules),
        "per_pr": counts,
        "keep": sum(row["status"] == "keep" for row in decisions.values()),
        "merge": sum(row["status"] == "merge" for row in decisions.values()),
        "drop": sum(row["status"] == "drop" for row in decisions.values()),
    }
    if item_decisions is None:
        return {**summary, "direct": by_status["direct"], "partial": by_status["partial"],
                "none": by_status["none"], "all_cases_direct": len(by_status["direct"]) == len(CASES)}
    covered = sorted(by_status["settled"] + by_status["needs_confirmation"])
    return {
        **summary,
        "settled_item_count": sum(status == "settled" for status, _ in item_decisions.values()),
        "needs_confirmation_item_count": sum(status == "needs_confirmation" for status, _ in item_decisions.values()),
        **by_status,
        "covered": covered,
        "all_cases_covered": len(covered) == len(CASES),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--selection-only", action="store_true", help="confirm candidate ownership and selection budget")
    mode.add_argument("--final-rules", action="store_true", help="verify direct rule output and summarize both reviews")
    mode.add_argument("--with-open-questions", action="store_true", help="verify settled rules and confirmation points")
    args = parser.parse_args()
    try:
        files_match(BENCH / "SHA256SUMS", ROOT, prefix="benchmark/fineract/frozen-v0/")
        files_match(args.run / "FROZEN_OUTPUT_SHA256SUMS", args.run)
        if args.final_rules or args.with_open_questions:
            rules, counts, decisions = final_rules(args.run, decision_aware=args.with_open_questions)
            item_decisions = decisions if args.with_open_questions else None
            print(json.dumps(summarize_final(args.run, rules, counts, item_decisions), indent=2))
            return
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
