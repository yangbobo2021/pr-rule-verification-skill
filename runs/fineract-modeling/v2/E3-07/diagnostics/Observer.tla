---------------------------- MODULE Observer ----------------------------
EXTENDS Model

HistoricalCutoffDeposit ==
  ~( /\ ~RestrictedReversal
     /\ FullPosting(OldRows) > 0
     /\ Cutoff(OldRows, settings) <= Event.day
     /\ Event.day < clock
     /\ Event.amount > 0
     /\ \E j \in Ids(NewRows) \ Ids(OldRows):
          /\ RealCash(NewRows[j])
          /\ NewRows[j].day = Event.day
          /\ NewRows[j].amount = Event.amount
          /\ ~NewRows[j].reversed
     /\ \E i \in OldAffected:
          /\ OldRows[i].day > Event.day
          /\ SameTrace(i)
          /\ ~NewRows[i].reversed )
=============================================================================
