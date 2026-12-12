------------------------------ MODULE Trigger ------------------------------
EXTENDS Model

TriggerAbsent ==
    ~(/\ phase = "observed"
      /\ before.loans[Target].status = "pending"
      /\ req.operation = "delete"
      /\ (req.route = "ID" \/ req.key = before.loans[Target].alias)
      /\ \E row \in OwnerRows(before, Target) :
            /\ row.table \in before.registered
            /\ before.definitions[row.table].fk = "restrict")

=============================================================================
