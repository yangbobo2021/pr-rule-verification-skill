----------------------------- MODULE Trigger -----------------------------
EXTENDS Model

TriggerAbsent ==
    ~(/\ stage = "report"
      /\ req.verb = "delete"
      /\ req.via = "external"
      /\ req.key = 101
      /\ before.loans[Target].external = req.key
      /\ before.loans[Target].status = "pending"
      /\ TouchedTables(before) = {"one"}
      /\ fk["one"] = "restrict")

==========================================================================
