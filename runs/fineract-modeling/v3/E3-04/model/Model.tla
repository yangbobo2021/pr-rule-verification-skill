------------------------------- MODULE Model -------------------------------
EXTENDS Integers, FiniteSets

VARIABLES input, s
Vars == <<input, s>>

Accounts == 1..3
DueAccounts == 1..2
GLAccounts == {"expense", "payable", "receivable", "income"}
Faults == {"calculation", "accountFlush", "closure", "creditMapping", "journalFlush"}
Extras == {"zero", "skip", "inactive"}
BusinessDate == 2
ActivationDate == 1
Abs(n) == IF n < 0 THEN -n ELSE n

Accrual(id, a, day, earned, reversed) ==
    [id |-> id, account |-> a, day |-> day, amount |-> Abs(earned),
     earned |-> earned, reversed |-> reversed]

Journal(postingRun, txn, gl, side) ==
    [postingRun |-> postingRun, txn |-> txn.id, account |-> txn.account,
     gl |-> gl, side |-> side, amount |-> txn.amount]

DebitAccount(earned) == IF earned > 0 THEN "expense" ELSE "receivable"
CreditAccount(earned) == IF earned > 0 THEN "payable" ELSE "income"

OldAccrual == Accrual(1, 1, 1, 2, FALSE)
OldReversed == Accrual(2, 1, BusinessDate, 1, TRUE)
OriginalLegs(t) ==
    {Journal(0, t, DebitAccount(t.earned), "debit"),
     Journal(0, t, CreditAccount(t.earned), "credit")}
ReversedLegs(t) ==
    {Journal(0, t, DebitAccount(t.earned), "credit"),
     Journal(0, t, CreditAccount(t.earned), "debit")}

Opening ==
    [accruals |-> {OldAccrual} \cup (IF input.history THEN {OldReversed} ELSE {}),
     journals |-> OriginalLegs(OldAccrual)
          \cup (IF input.history THEN OriginalLegs(OldReversed) \cup ReversedLegs(OldReversed) ELSE {}),
     progress |-> [a \in Accounts |-> IF a = 1 THEN ActivationDate ELSE 0]]

Inputs ==
    {i \in [target : DueAccounts, fault : Faults, extra : Extras,
            earned : ({-3, 3} \X {-5, 5} \X {0}), history : BOOLEAN, poison : BOOLEAN] :
        i.poison => (i.target = 1 /\ i.fault \in {"accountFlush", "journalFlush"})}

Init ==
    /\ input \in Inputs
    /\ s = [run |-> 0, phase |-> "between", cursor |-> 1, candidates |-> {},
            db |-> Opening, work |-> Opening, atStart |-> Opening,
            attempted |-> {}, failed |-> {}, built |-> {}, reported |-> "none",
            rollbackOnly |-> FALSE, unusable |-> FALSE,
            from |-> 0, known |-> {}, prepared |-> {}, bridge |-> {}]

Candidate(a, store) ==
    /\ (a # 3 \/ input.extra # "inactive")
    /\ store.progress[a] <= BusinessDate

Skipped(a) == a = 3 /\ input.extra = "skip"

BeginRound ==
    /\ s.phase = "between"
    /\ s.run < 3
    /\ s' = [s EXCEPT !.phase = "load", !.run = @ + 1, !.cursor = 1,
             !.candidates = {a \in Accounts : Candidate(a, s.db)},
             !.attempted = {}, !.failed = {}, !.built = {}, !.reported = "none",
             !.rollbackOnly = FALSE, !.unusable = FALSE, !.work = s.db,
             !.atStart = s.db, !.from = 0, !.known = {}, !.prepared = {}, !.bridge = {}]

MovePastExcluded ==
    /\ s.phase = "load"
    /\ s.cursor \in Accounts
    /\ (s.cursor \notin s.candidates \/ Skipped(s.cursor))
    /\ s' = [s EXCEPT !.cursor = @ + 1]

LoadAccount ==
    LET a == s.cursor IN
    /\ s.phase = "load"
    /\ a \in s.candidates
    /\ ~Skipped(a)
    /\ s' = [s EXCEPT !.phase = "calculate", !.attempted = @ \cup {a},
              !.from = IF s.atStart.progress[a] = 0 THEN ActivationDate ELSE s.atStart.progress[a],
              !.known = {t.id : t \in {row \in s.work.accruals : row.account = a}},
              !.prepared = {}, !.bridge = {}]

FaultHere(kind) == s.run = 1 /\ input.target = s.cursor /\ input.fault = kind

CanCreate(a) ==
    LET sameDate == {t \in s.work.accruals : t.account = a /\ t.day = BusinessDate} IN
    \A t \in sameDate : t.reversed

Calculate ==
    LET a == s.cursor IN
    /\ s.phase = "calculate"
    /\ ~FaultHere("calculation")
    /\ LET earned == input.earned[a]
           fresh == IF s.from <= BusinessDate /\ CanCreate(a) /\ earned # 0
                    THEN {Accrual(s.run * 3 + a, a, BusinessDate, earned, FALSE)}
                    ELSE {}
       IN s' = [s EXCEPT !.phase = "save", !.prepared = fresh,
                         !.built = IF fresh = {} THEN @ ELSE @ \cup {a}]

AccountWrites ==
    [s.work EXCEPT !.progress[s.cursor] = s.from, !.accruals = @ \cup s.prepared]

SaveAccount ==
    /\ s.phase = "save"
    /\ ~FaultHere("accountFlush") /\ ~s.unusable
    /\ s' = [s EXCEPT !.phase = "bridge", !.work = AccountWrites]

PrepareBridge ==
    /\ s.phase = "bridge"
    /\ LET eligible == {r \in s.work.accruals : r.account = s.cursor /\ r.id \notin s.known}
       IN s' = [s EXCEPT !.bridge = eligible, !.phase = IF eligible = {} THEN "flush" ELSE "preDebit"]

CheckClosure ==
    /\ s.phase = "preDebit"
    /\ ~FaultHere("closure")
    /\ s' = [s EXCEPT !.phase = "debit"]

NewTxn == CHOOSE t \in s.bridge : TRUE

SaveDebit ==
    /\ s.phase = "debit"
    /\ LET t == NewTxn IN
       s' = [s EXCEPT !.phase = "credit",
             !.work.journals = @ \cup {Journal(s.run, t, DebitAccount(t.earned), "debit")}]

SaveCredit ==
    /\ s.phase = "credit"
    /\ ~FaultHere("creditMapping")
    /\ LET t == NewTxn IN
       s' = [s EXCEPT !.phase = "flush",
             !.work.journals = @ \cup {Journal(s.run, t, CreditAccount(t.earned), "credit")}]

FlushJournal ==
    /\ s.phase = "flush"
    /\ ~FaultHere("journalFlush")
    /\ s' = [s EXCEPT !.phase = "load", !.cursor = @ + 1]

CatchFault ==
    LET calc == s.phase = "calculate" /\ FaultHere("calculation")
        save == s.phase = "save" /\ (FaultHere("accountFlush") \/ s.unusable)
        closed == s.phase = "preDebit" /\ FaultHere("closure")
        credit == s.phase = "credit" /\ FaultHere("creditMapping")
        flush == s.phase = "flush" /\ FaultHere("journalFlush")
    IN
    /\ (calc \/ save \/ closed \/ credit \/ flush)
    /\ s' = [s EXCEPT !.phase = "load", !.cursor = @ + 1,
              !.failed = @ \cup {s.cursor},
              !.rollbackOnly = @ \/ ~calc,
              !.unusable = @ \/ (input.poison /\ (save \/ flush)),
              !.work = IF save /\ ~s.unusable THEN AccountWrites ELSE @]

FinishRound ==
    /\ s.phase = "load"
    /\ s.cursor = 4
    /\ LET rollback == s.failed # {} \/ s.rollbackOnly
       IN s' = [s EXCEPT !.phase = "between",
                         !.reported = IF rollback THEN "failed" ELSE "completed",
                         !.db = IF rollback THEN @ ELSE s.work,
                         !.work = IF rollback THEN s.db ELSE @]

Terminal == s.phase = "between" /\ s.run = 3 /\ UNCHANGED Vars

Next ==
    \/ /\ UNCHANGED input
       /\ (BeginRound \/ MovePastExcluded \/ LoadAccount \/ Calculate \/ SaveAccount
           \/ PrepareBridge \/ CheckClosure \/ SaveDebit \/ SaveCredit \/ FlushJournal
           \/ CatchFault \/ FinishRound)
    \/ Terminal

TransactionIds == 1..12
Transactions ==
    [id : TransactionIds, account : Accounts, day : 1..2, amount : 1..5,
     earned : {-5, -3, 1, 2, 3, 5}, reversed : BOOLEAN]
JournalRows == [postingRun : 0..3, txn : TransactionIds, account : Accounts,
                gl : GLAccounts, side : {"debit", "credit"}, amount : 1..5]
Stores == [accruals : SUBSET Transactions, journals : SUBSET JournalRows,
           progress : [Accounts -> 0..2]]

TypeOK ==
    /\ input \in Inputs
    /\ s.run \in 0..3
    /\ s.phase \in {"between", "load", "calculate", "save", "bridge", "preDebit", "debit", "credit", "flush"}
    /\ s.cursor \in 1..4
    /\ s.candidates \subseteq Accounts
    /\ s.db \in Stores
    /\ s.work \in Stores
    /\ s.atStart \in Stores
    /\ s.attempted \subseteq Accounts
    /\ s.failed \subseteq Accounts
    /\ s.built \subseteq Accounts
    /\ s.reported \in {"none", "failed", "completed"}
    /\ s.rollbackOnly \in BOOLEAN
    /\ s.unusable \in BOOLEAN
    /\ s.from \in 0..2
    /\ s.known \subseteq TransactionIds
    /\ s.prepared \subseteq Transactions
    /\ s.bridge \subseteq Transactions
    /\ Cardinality(s.bridge) <= 1

ReadAccruals(a, store) == {r \in store.accruals : r.account = a}
ReadJournals(a, store) == {j \in store.journals : j.account = a}
ActiveTarget(a) ==
    {r \in ReadAccruals(a, s.db) : ~r.reversed /\ r.day = BusinessDate}

ExpectedDebit(a) == IF input.earned[a] < 0 THEN "receivable" ELSE "expense"
ExpectedCredit(a) == IF input.earned[a] < 0 THEN "income" ELSE "payable"

OneAccrual(a) ==
    /\ Cardinality(ActiveTarget(a)) = 1
    /\ \A r \in ActiveTarget(a) : r.amount = Abs(input.earned[a])

OneJournalPair(a) ==
    \E t \in ActiveTarget(a) :
        LET amount == Abs(input.earned[a])
            added == ReadJournals(a, s.db) \ ReadJournals(a, Opening)
            signatures == {<<j.txn, j.gl, j.side, j.amount>> : j \in added}
            expected == {<<t.id, ExpectedDebit(a), "debit", amount>>,
                         <<t.id, ExpectedCredit(a), "credit", amount>>}
        IN /\ Cardinality(added) = 2
           /\ signatures = expected
           /\ ReadJournals(a, Opening) \subseteq ReadJournals(a, s.db)

RECURSIVE Net(_, _)
Net(rows, gl) ==
    IF rows = {} THEN 0
    ELSE LET j == CHOOSE r \in rows : TRUE
             normal == IF gl \in {"expense", "receivable"} THEN "debit" ELSE "credit"
             amount == IF j.gl # gl THEN 0 ELSE IF j.side = normal THEN j.amount ELSE -j.amount
         IN amount + Net(rows \ {j}, gl)

Contribution(a, gl, winners) ==
    IF a \in winners /\ gl \in {ExpectedDebit(a), ExpectedCredit(a)}
    THEN Abs(input.earned[a]) ELSE 0

LedgerContains(winners) ==
    \A gl \in GLAccounts :
       Net(s.db.journals, gl) - Net(Opening.journals, gl)
            = Contribution(1, gl, winners) + Contribution(2, gl, winners)

RoundObserved(n) == s.run = n /\ s.phase = "between"
First == RoundObserved(1)
Recovered == RoundObserved(2)
Repeated == RoundObserved(3)
HealthyAccount == 3 - input.target

FirstUnreached == ~First
RecoveredUnreached == ~Recovered
RepeatedUnreached == ~Repeated

ContinuesOtherAccounts == First => DueAccounts \subseteq s.attempted
ReportsFailure == First => s.reported = "failed"
FailedAccrualsClean == First => ReadAccruals(input.target, s.db) = ReadAccruals(input.target, Opening)
FailedJournalsClean == First => ReadJournals(input.target, s.db) = ReadJournals(input.target, Opening)
FailedProgressClean == First => s.db.progress[input.target] = Opening.progress[input.target]

RecoverySucceeds == Recovered => s.reported = "completed"
RecoveryAccruesOnce == Recovered => \A a \in DueAccounts : OneAccrual(a)
RecoveryBooksOnce == Recovered => \A a \in DueAccounts : OneJournalPair(a)
RecoveryLedgerOnce == Recovered => LedgerContains(DueAccounts)
RepeatedAccrualsStable == Repeated =>
    /\ \A a \in DueAccounts : OneAccrual(a)
    /\ s.db.accruals = s.atStart.accruals
RepeatedJournalsStable == Repeated =>
    /\ \A a \in DueAccounts : OneJournalPair(a)
    /\ s.db.journals = s.atStart.journals
RepeatedLedgerOnce == Repeated => LedgerContains(DueAccounts)

WholeAccrualsClean == First => s.db.accruals = Opening.accruals
WholeJournalsClean == First => s.db.journals = Opening.journals
WholeProgressClean == First => s.db.progress = Opening.progress
WholeLedgerClean == First => LedgerContains({})
WholeReprocessesBoth == Recovered => s.built = DueAccounts

AccountSuccessAccrued == First => OneAccrual(HealthyAccount)
AccountSuccessBooked == First => OneJournalPair(HealthyAccount)
AccountSuccessProgress == First => s.db.progress[HealthyAccount] = BusinessDate
AccountSuccessLedgerOnly == First => LedgerContains({HealthyAccount})
AccountRecoveryOnlyMissing == Recovered => s.built = {input.target}
=============================================================================
