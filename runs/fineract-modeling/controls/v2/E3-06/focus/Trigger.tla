---------------------------- MODULE Trigger ----------------------------
EXTENDS Model

TriggerAbsent ==
    ~(At("quarter") /\ pass = 1 /\ loaded.eligible
      /\ LET c == Config(scenario)
             lo == RuleStart(scenario,pass)
         IN /\ c.allow /\ c.owed /\ c.cycle = "quarter"
            /\ TargetDay <= Business(scenario,pass)
            /\ \A d \in lo..EndDay: RawBalance(scenario,pass,d) >= 0
            /\ \E t \in SeqToSet(RuleRows(scenario,pass)):
                   /\ lo < t.day /\ t.day <= EndDay
                   /\ Month(M(t.day)) # Month(M(lo))
                   /\ RawBalance(scenario,pass,t.day) > 0)

=============================================================================
