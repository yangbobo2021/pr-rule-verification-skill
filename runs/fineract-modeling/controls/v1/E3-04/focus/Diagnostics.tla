---- MODULE Diagnostics ----
EXTENDS Trigger

HistoricalTarget == TriggerAbsent \/ OnlyFailedAccountRollback

GoodAccountSaved ==
  MixedObserved =>
  LET good == 3 - inputs.faultOwner
      id == NewId(good, 1)
      db == run.committed
  IN /\ Effective(db, good) = {id}
     /\ Mine(db.debit, good) = {id}
     /\ Mine(db.credit, good) = {id}
     /\ GL(db) = <<BaseDebit + Amount(good), BaseCredit + Amount(good)>>

GoodAccountThroughDate ==
  TriggerAbsent \/ run.committed.progress[1] = Through

HistoricalRetryUnreached ==
  ~( /\ RetryObservable
     /\ inputs.faultOwner = 2
     /\ inputs.faultSite = "debit"
     /\ inputs.priorReversed = {}
     /\ inputs.datesMissing = {} )

GoodAccountOriginalIdOnRetry ==
  \/ HistoricalRetryUnreached
  \/ /\ Effective(run.committed, 1) = {NewId(1, 1)}
     /\ ExactlyOne(run.committed, 1)
     /\ Effective(run.committed, 2) = {NewId(2, 2)}
     /\ ExactlyOne(run.committed, 2)
====
