------------------------------ MODULE Observer ------------------------------
EXTENDS Model

SilentManualPostingObserved ==
    IF Done THEN
        ~(~SilenceInterestOK
          /\ Last.op.kind = "P"
          /\ Last.pivot > 0
          /\ ~Last.funds
          /\ Last.window = 1
          /\ Last.ok /\ Last.should
          /\ Initial(scenario).bal > 0
          /\ (\A a \in RangeOf(actual.history) :
                ~(Live(a) /\ a.day = Last.op.day /\ a.kind = "I" /\ a.amt > 0))
          /\ (\E r \in RangeOf(reference.history) :
                Live(r) /\ r.day = Last.op.day /\ r.kind = "I" /\ r.amt > 0))
    ELSE TRUE
=============================================================================
