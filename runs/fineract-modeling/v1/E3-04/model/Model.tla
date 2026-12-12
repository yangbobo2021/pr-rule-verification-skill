---- MODULE Model ----
EXTENDS Naturals, FiniteSets

Accounts == 1..2
Rounds == 1..3
Phases ==
  {"ready", "enter", "calculate", "save", "debit", "credit",
   "journalFlush", "advance", "return", "finish", "reported"}
FaultSites == {"calculate", "save", "debit", "credit", "journalFlush"}
Results == {"unreported", "failed", "succeeded"}
NoDate == 0
Activation == 1
Through == 2
BaseDebit == 11
BaseCredit == 17
Amount(a) == IF a = 1 THEN 2 ELSE 3
BothAmounts == Amount(1) + Amount(2)

VARIABLES inputs, run, first
vars == <<inputs, run, first>>

Transactions == [account : Accounts, epoch : 0..3]
NewId(a, r) == [account |-> a, epoch |-> r]
Mine(rows, a) == {x \in rows : x.account = a}

InputSpace ==
  [faultOwner : 0..2, faultSite : FaultSites \cup {"none"},
   priorReversed : {{}, {1}}, datesMissing : {{}, {1}, Accounts},
   earns : {{1}, {2}, Accounts}]

ValidInput(i) ==
  /\ i.priorReversed \cap i.datesMissing = {}
  /\ IF i.faultOwner = 0 THEN i.faultSite = "none"
     ELSE i.faultSite \in FaultSites /\ i.earns = Accounts

Database ==
  [accrual : SUBSET Transactions, reversed : SUBSET Transactions,
   debit : SUBSET Transactions, credit : SUBSET Transactions,
   progress : [Accounts -> 0..2]]

InitialDb(i) ==
  LET old == {NewId(a, 0) : a \in i.priorReversed}
  IN [accrual |-> old, reversed |-> old, debit |-> {}, credit |-> {},
      progress |-> [a \in Accounts |-> IF a \in i.datesMissing THEN NoDate
                                        ELSE Activation]]

PersistedWork(r, db) ==
  [phase |-> "ready", epoch |-> r, account |-> 1, from |-> NoDate,
   existing |-> {}, errors |-> {}, attempted |-> {}, rollbackOnly |-> FALSE,
   hit |-> FALSE, escaped |-> FALSE, result |-> "unreported",
   before |-> db, committed |-> db, working |-> db]

FirstReport ==
  [hit : BOOLEAN, data : Database]

Init ==
  /\ inputs \in InputSpace
  /\ ValidInput(inputs)
  /\ run = PersistedWork(1, InitialDb(inputs))
  /\ first = [hit |-> FALSE, data |-> InitialDb(inputs)]

TypeOK ==
  /\ inputs \in InputSpace
  /\ first \in FirstReport
  /\ run \in
    [phase : Phases, epoch : Rounds, account : Accounts, from : 0..2,
     existing : SUBSET Transactions, errors : SUBSET Accounts,
     attempted : SUBSET Accounts, rollbackOnly : BOOLEAN, hit : BOOLEAN,
     escaped : BOOLEAN, result : Results, before : Database,
     committed : Database, working : Database]
  /\ \A db \in {run.working, run.committed, run.before, first.data} :
       /\ db.reversed \subseteq db.accrual
       /\ db.debit \subseteq db.accrual
       /\ db.credit \subseteq db.debit

Due(db, a) == db.progress[a] <= Through
StartingDate(db, a) ==
  IF db.progress[a] = NoDate THEN Activation ELSE db.progress[a]

OpenStep ==
  /\ run.phase = "ready"
  /\ run' = [run EXCEPT !.phase = "enter"]

EnterAccount ==
  /\ run.phase = "enter"
  /\ run' =
    IF Due(run.committed, run.account)
    THEN [run EXCEPT !.phase = "calculate",
             !.from = StartingDate(run.committed, run.account),
             !.attempted = @ \cup {run.account},
             !.existing = Mine(run.working.accrual, run.account)]
    ELSE [run EXCEPT !.phase = "advance"]

PrimaryFailureHere ==
  /\ run.epoch = 1
  /\ run.account = inputs.faultOwner
  /\ run.phase = inputs.faultSite

CaughtError(primary) ==
  [run EXCEPT !.phase = "advance", !.errors = @ \cup {run.account},
      !.rollbackOnly = @ \/ run.phase # "calculate", !.hit = @ \/ primary]

CatchPrimary ==
  /\ run.phase \in FaultSites
  /\ PrimaryFailureHere
  /\ run' = CaughtError(TRUE)

CatchSaveAfterPoison ==
  /\ run.phase = "save"
  /\ run.rollbackOnly
  /\ ~PrimaryFailureHere
  /\ run' = CaughtError(FALSE)

Calculate ==
  /\ run.phase = "calculate"
  /\ ~PrimaryFailureHere
  /\ LET a == run.account
         db == run.working
         hasEffectiveDate == Mine(db.accrual \ db.reversed, a) # {}
         addsAccrual == run.from <= Through /\ a \in inputs.earns /\ ~hasEffectiveDate
     IN run' = [run EXCEPT !.phase = "save",
            !.working.progress[a] = run.from,
            !.working.accrual = IF addsAccrual THEN @ \cup {NewId(a, run.epoch)}
                                ELSE @]

FlushSavings ==
  /\ run.phase = "save"
  /\ ~PrimaryFailureHere
  /\ run' = [run EXCEPT !.phase = "debit"]

Bridge == Mine(run.working.accrual, run.account) \ run.existing

WriteDebit ==
  /\ run.phase = "debit"
  /\ ~PrimaryFailureHere
  /\ run' = [run EXCEPT !.phase = "credit", !.working.debit = @ \cup Bridge]

WriteCredit ==
  /\ run.phase = "credit"
  /\ ~PrimaryFailureHere
  /\ run' = [run EXCEPT !.phase = "journalFlush", !.working.credit = @ \cup Bridge]

FlushJournal ==
  /\ run.phase = "journalFlush"
  /\ ~PrimaryFailureHere
  /\ run' = [run EXCEPT !.phase = "advance"]

Advance ==
  /\ run.phase = "advance"
  /\ run' = IF run.account = 1
            THEN [run EXCEPT !.account = 2, !.phase = "enter"]
            ELSE [run EXCEPT !.phase = "return"]

FinishService ==
  /\ run.phase = "return"
  /\ run' = [run EXCEPT !.phase = "finish", !.escaped = run.errors # {}]

FinishBatch ==
  /\ run.phase = "finish"
  /\ LET rollback == run.escaped \/ run.rollbackOnly
         final == IF rollback THEN run.committed ELSE run.working
         status == IF run.escaped \/ rollback THEN "failed" ELSE "succeeded"
     IN /\ run' = [run EXCEPT !.phase = "reported", !.committed = final,
                               !.working = final, !.result = status]
        /\ first' = IF run.epoch = 1
                    THEN [hit |-> run.hit, data |-> final]
                    ELSE first

LastRound == IF first.hit THEN 3 ELSE 2

Resubmit ==
  /\ run.phase = "reported"
  /\ run.epoch < LastRound
  /\ run' = PersistedWork(run.epoch + 1, run.committed)

Next ==
  /\ UNCHANGED inputs
  /\ \/ /\ UNCHANGED first
        /\ \/ OpenStep
           \/ EnterAccount
           \/ CatchPrimary
           \/ CatchSaveAfterPoison
           \/ Calculate
           \/ FlushSavings
           \/ WriteDebit
           \/ WriteCredit
           \/ FlushJournal
           \/ Advance
           \/ FinishService
           \/ Resubmit
     \/ FinishBatch
     \/ /\ run.phase = "reported"
        /\ run.epoch = LastRound
        /\ UNCHANGED <<run, first>>

Effective(db, a) == Mine(db.accrual \ db.reversed, a)
LegTotal(rows) ==
  Amount(1) * Cardinality(Mine(rows, 1)) +
  Amount(2) * Cardinality(Mine(rows, 2))
GL(db) == <<BaseDebit + LegTotal(db.debit), BaseCredit + LegTotal(db.credit)>>
InitialGL == GL(InitialDb(inputs))
Reported == run.phase = "reported"

MixedObserved ==
  /\ run.epoch = 1 /\ Reported
  /\ inputs.earns = Accounts /\ run.hit
RemainingObservable == MixedObserved /\ inputs.faultOwner = 1
RetryObservable == Reported /\ run.epoch = 2 /\ first.hit
RepeatedObservable == Reported /\ run.epoch = LastRound

SameAccount(x, y, a) ==
  /\ Mine(x.accrual, a) = Mine(y.accrual, a)
  /\ Mine(x.reversed, a) = Mine(y.reversed, a)
  /\ Mine(x.debit, a) = Mine(y.debit, a)
  /\ Mine(x.credit, a) = Mine(y.credit, a)
  /\ x.progress[a] = y.progress[a]

ExactlyOne(db, a) ==
  LET rows == Effective(db, a)
  IN /\ Cardinality(rows) = 1
     /\ Mine(db.debit, a) = rows
     /\ Mine(db.credit, a) = rows

ContinueAfterError == RemainingObservable => run.attempted = Accounts
RemainingUnreached == ~RemainingObservable

ReportMixedFailure == MixedObserved => run.result = "failed"
MixedUnreached == ~MixedObserved

FailedAccountAtomic ==
  MixedObserved => SameAccount(run.committed, InitialDb(inputs), inputs.faultOwner)
FailureUnreached == ~MixedObserved

RetryCompletesOnce ==
  RetryObservable =>
    /\ run.result = "succeeded"
    /\ \A a \in Accounts : ExactlyOne(run.committed, a)
    /\ GL(run.committed) = <<BaseDebit + BothAmounts, BaseCredit + BothAmounts>>
RetryUnreached == ~RetryObservable

RepeatDoesNotRebook ==
  RepeatedObservable =>
    /\ run.result = "succeeded"
    /\ \A a \in inputs.earns :
        /\ ExactlyOne(run.committed, a)
        /\ SameAccount(run.committed, run.before, a)
    /\ \A a \in Accounts \ inputs.earns :
        /\ Effective(run.committed, a) = {}
        /\ Mine(run.committed.debit, a) = {}
        /\ Mine(run.committed.credit, a) = {}
RepeatUnreached == ~RepeatedObservable

WholeRoundRollback ==
  /\ (MixedObserved =>
        /\ run.result = "failed"
        /\ run.committed = InitialDb(inputs)
        /\ GL(run.committed) = InitialGL)
  /\ (RetryObservable =>
        /\ run.attempted = Accounts
        /\ \A a \in Accounts :
             Effective(run.committed, a) = {NewId(a, 2)})
WholeRoundUnreached == ~MixedObserved

OnlyFailedAccountRollback ==
  LET good == 3 - inputs.faultOwner
      db == run.committed
      id == NewId(good, 1)
  IN /\ (MixedObserved =>
         /\ run.result = "failed"
         /\ SameAccount(db, InitialDb(inputs), inputs.faultOwner)
         /\ Effective(db, good) = {id}
         /\ Mine(db.debit, good) = {id}
         /\ Mine(db.credit, good) = {id}
         /\ db.progress[good] = Through
         /\ GL(db) = <<BaseDebit + Amount(good), BaseCredit + Amount(good)>>)
     /\ (RetryObservable =>
         /\ SameAccount(db, first.data, good)
         /\ Effective(db, inputs.faultOwner) = {NewId(inputs.faultOwner, 2)}
         /\ ExactlyOne(db, inputs.faultOwner)
         /\ db.progress[inputs.faultOwner] = Through)
PerAccountUnreached == ~MixedObserved

CalcFailureUnreached == ~(MixedObserved /\ inputs.faultSite = "calculate")
SaveFailureUnreached == ~(MixedObserved /\ inputs.faultSite = "save")
BeforeDebitUnreached == ~(MixedObserved /\ inputs.faultSite = "debit")
AfterDebitUnreached == ~(MixedObserved /\ inputs.faultSite = "credit")
FlushFailureUnreached == ~(MixedObserved /\ inputs.faultSite = "journalFlush")
FailureLastUnreached == ~(MixedObserved /\ inputs.faultOwner = 2)
CleanRepeatUnreached == ~(RepeatedObservable /\ ~first.hit /\ inputs.earns = Accounts)
ZeroRepeatUnreached == ~(RepeatedObservable /\ inputs.earns # Accounts)
PriorReversedUnreached == ~(RetryObservable /\ inputs.priorReversed # {})
CleanThroughDate ==
  (Reported /\ run.epoch = 1 /\ inputs.faultOwner = 0 /\ inputs.earns = Accounts)
  => \A a \in Accounts : run.committed.progress[a] = Through
====
