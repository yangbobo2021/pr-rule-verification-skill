# Running one bounded model

Use Python 3.10+, Java and a TLC build that can emit JSON traces. Set `TLC_JAVA` to a Java executable and `TLA2TOOLS_JAR` to the path of the chosen JAR. Use a new output directory. Run this from the skill directory.

```sh
python3 -B scripts/check.py /path/to/model /path/to/new-output
```

Supply a self-contained `Model.tla` and any sibling TLA+ modules. Use finite inputs and a self-loop for normal terminal states. Put the following in `Model.cfg`.

```tla
INIT Init
NEXT Next
INVARIANT TypeOK
```

Put business properties and reachability probes in Model.tla. For each check, define a zero-argument invariant such as `Correct == Finished => result = expected`. Define a separate probe such as `NotFinished == ~Finished`. A counterexample to the probe shows the scenario can occur. Use the conditions for the actual claim, including any required input or processing path. Include a rejected request in the observation when success is required.

Create `checks.json` with one record per scenario and property. Use option 0 for an established expectation or a shared requirement. For an open decision give each alternative its own invariant and number from 1 in the order supplied.

```json
[
  {"invariant":"Correct","unreached":"NotFinished","claim":"The request returns the required value.","option":0}
]
```

The runner walks the whole type graph, then checks each distinct predicate separately. It records commands, logs, traces and a summary in `results.json`. The default per-call limit is 120 seconds. Exit 0 means all checks passed with reached triggers, 1 means at least one business violation, and 2 indicates an execution issue or an unreachable or inconsistent check. Read individual results even when the process reports 2. Check the first trace of a shared invariant to identify which scenario failed. Review the source mapping before interpreting a model violation.
