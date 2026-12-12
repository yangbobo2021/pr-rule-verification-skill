------------------------------ MODULE Earlier ------------------------------
EXTENDS Model

(* The historical fixture reaches the parent-delete step with a submitted
   application and a row in a standard single-row data table on entry. *)
TriggerAbsent ==
    ~(/\ phase = "deleteLoan"
      /\ request.operation = "delete"
      /\ request.route = "id"
      /\ request.key = "1"
      /\ resolved = 1
      /\ request.validity = "ok"
      /\ before.loans[1].status = "pending"
      /\ before.definitions["single"] = "restrict"
      /\ RowsFor(before, 1) = TargetSingle)

=============================================================================
