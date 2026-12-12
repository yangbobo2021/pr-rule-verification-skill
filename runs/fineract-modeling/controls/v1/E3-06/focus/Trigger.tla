------------------------------ MODULE Trigger ------------------------------
EXTENDS Model

CompletedQuarter ==
    c = "quarter" /\ Split /\ s.run = 1 /\ s.stage = "observed"

DueQuarters == Periods(1,1,s.cut)

CrossMonthPositiveDeposit(p,entry) ==
    /\ entry[2] > 0
    /\ In(p,entry[1])
    /\ Month(entry[1]) # Month(p.lo)
    /\ BalanceAt(s.history,entry[1]) > 0

TriggerAbsent ==
    ~(
      /\ CompletedQuarter
      /\ \E i \in DOMAIN DueQuarters :
           \E j \in DOMAIN s.history :
               CrossMonthPositiveDeposit(DueQuarters[i],s.history[j])
    )
=============================================================================
