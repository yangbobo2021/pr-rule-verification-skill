------------------------------ MODULE Earlier ------------------------------
EXTENDS Model

TriggerAbsent ==
    ~(scenario = "shared-sav" /\ isolation = "RR" /\ Workers = accounts
      /\ \E p \in Workers:
          LET w == worker[p]
          IN /\ w.phase = "debit"
             /\ Prelock(Head(w.todo)) /\ w.held /\ w.snapped
             /\ w.snapVersion # w.rowVersion
             /\ \E i \in Instructions: Owner(i) # p /\ credits[i] > 0)

=============================================================================
