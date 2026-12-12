------------------------------ MODULE Trigger ------------------------------
EXTENDS Model

(* Observe the historical request after parent deletion has completed. *)
TriggerAbsent ==
    ~(/\ DeleteTrigger("id")
      /\ resolved = 1
      /\ before.definitions["single"] = "restrict"
      /\ RowsFor(before, 1) = TargetSingle)

=============================================================================
