---- MODULE Trigger ----
EXTENDS Model

TriggerAbsent ==
  ~( /\ MixedObserved
     /\ inputs.faultOwner = 2
     /\ inputs.faultSite = "debit"
     /\ inputs.priorReversed = {}
     /\ inputs.datesMissing = {}
     /\ run.attempted = Accounts
     /\ run.errors = {2} )
====
