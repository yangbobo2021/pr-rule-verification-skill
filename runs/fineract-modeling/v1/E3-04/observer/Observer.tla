---- MODULE Observer ----
EXTENDS Model

MixedGoodAccountLost ==
  ~( /\ ~OnlyFailedAccountRollback
     /\ MixedObserved
     /\ inputs.faultOwner = 2
     /\ inputs.faultSite = "debit"
     /\ inputs.priorReversed = {}
     /\ inputs.datesMissing = {}
     /\ run.attempted = Accounts
     /\ run.errors = {2}
     /\ run.result = "failed"
     /\ SameAccount(run.committed, run.before, 2)
     /\ Effective(run.committed, 1) = {}
     /\ Mine(run.committed.debit, 1) = {}
     /\ Mine(run.committed.credit, 1) = {}
     /\ GL(run.committed) = InitialGL )
====
