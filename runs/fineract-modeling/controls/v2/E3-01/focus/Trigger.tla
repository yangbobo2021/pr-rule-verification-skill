------------------------------ MODULE Trigger ------------------------------
EXTENDS Model

TriggerAbsent ==
    ~(/\ phase = "observed"
      /\ req.operation = "delete" /\ req.key = "id"
      /\ Loan(before, A).status = 100 /\ A \notin before.originators
      /\ before.tables["S"].origin = "created"
      /\ before.tables["S"].constraint = "restrict"
      /\ \E r \in before.rows : r.table = "S" /\ r.owner = A)

=============================================================================
