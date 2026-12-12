---------------------------- MODULE Observer ----------------------------
EXTENDS Model

ObserveCutoffDeposit ==
  ~(/\ ~CheckRestrictedDeposit
    /\ profile = "strict"
    /\ PostingDate # 0
    /\ evt.day = Cutoff
    /\ evt.day < Clock
    /\ WasCommitted
    /\ commits = 2
    /\ jobs = 1
    /\ sinceJob = 1
    /\ lastJob = 1
    /\ \E i \in Live(before.rows, RowsFor(before.rows, "A")) :
           /\ before.rows[i].kind = "deposit"
           /\ before.rows[i].day = Clock
    /\ \E i \in Affected :
           /\ before.rows[i].day = evt.day
           /\ before.rows[i].amount > 0
           /\ i \in Ids(saved.rows)
           /\ ~saved.rows[i].reversed)

=============================================================================
