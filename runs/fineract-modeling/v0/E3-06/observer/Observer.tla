----------------------------- MODULE Observer -----------------------------
EXTENDS Model

LaterMonthPositiveBalance ==
  ~( /\ ~AnnualAcrossMonths
     /\ s.c.calendar = "annual"
     /\ s.c.daily
     /\ s.c.year = 365
     /\ ~s.c.currentEnd
     /\ s.c.floor = 0
     /\ \A d \in GoodPeriods[1].lo..GoodPeriods[1].hi: Hold(s.h,d) >= 0
     /\ \E i \in DOMAIN EventDays:
           /\ s.h[i] # NoBalance
           /\ Covered(EventDays[i],GoodPeriods[1].lo,GoodPeriods[1].hi)
           /\ Month(EventDays[i]) # Month(GoodPeriods[1].lo)
           /\ Delta(s.h,i) > 0
     /\ Only(1,Credit)
     /\ \E r \in {s.rows[i] : i \in 1..Len(s.rows)}:
           r.live /\ r.date = DateAt(1) /\ r.kind = Credit /\ r.amount < Wants[1][Credit]
   )
=============================================================================
