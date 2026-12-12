------------------------------ MODULE Trigger --------------------------------
EXTENDS Model

TriggerAbsent ==
  ~(/\ CashObserved
    /\ Success
    /\ settings.restricted
    /\ Event.amount > 0
    /\ FullPosting(OldRows) > 0
    /\ Cutoff(OldRows, settings) <= Event.day
    /\ Event.day < clock
    /\ \E i \in ActiveAccrual(OldRows): Event.day < OldRows[i].day)

FocusedRestrictedReversal == TriggerAbsent \/ RestrictedReversal
=============================================================================
