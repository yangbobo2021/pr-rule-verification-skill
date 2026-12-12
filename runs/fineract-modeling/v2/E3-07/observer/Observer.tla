------------------------------ MODULE Observer ------------------------------
EXTENDS Model

HistoricalCutoffDeposit ==
  ~(/\ ~RestrictedReversal
    /\ Event.amount > 0
    /\ FullPosting(OldRows) > 0
    /\ Cutoff(OldRows, settings) <= Event.day
    /\ Event.day < clock
    /\ \E i \in OldAffected:
         /\ Event.day < OldRows[i].day
         /\ SameTrace(i)
         /\ ~NewRows[i].reversed)
=============================================================================
