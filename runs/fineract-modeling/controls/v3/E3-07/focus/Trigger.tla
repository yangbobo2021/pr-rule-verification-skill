----------------------------- MODULE Trigger -------------------------------
EXTENDS Model

TriggerAbsent ==
  ~(/\ evt.kind = "deposit"
    /\ Restricted
    /\ PostingDate # 0
    /\ evt.day < Clock
    /\ ShouldCommit
    /\ \E i \in Affected : before.rows[i].amount > 0)

FocusedCheck == TriggerAbsent \/ CheckRestrictedDeposit

=============================================================================
