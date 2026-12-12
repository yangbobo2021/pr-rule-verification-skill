------------------------------ MODULE Model ------------------------------
EXTENDS Integers, Sequences, FiniteSets

VARIABLES scenario, order, connectionContinues, db, work, run, date, versions, state, first
vars == <<scenario, order, connectionContinues, db, work, run, date, versions, state, first>>

Accounts == {"A", "B"}
Days == 1..3
D == 2
GLs == {"E", "P", "R", "I"}
Sides == {"debit", "credit"}
MixedCases == {"closed", "closedNegative", "closedReversed", "closedPrior",
               "missingDebit", "missingCredit", "nullOverdraft", "overflow", "stale"}
Contexts == MixedCases \cup
   {"normal", "negative", "emptyRate", "emptyStatus", "emptyCash", "emptyFutureProgress",
    "emptyFutureClosure", "positiveMissingReceivable", "negativeMissingReceivable",
    "fixedMissingReceivable", "invalidCompounding", "noEligibleBalances", "partialBalance",
    "twoDays", "manual", "advance", "historicValid", "historicReversed",
    "historicMixed", "historicOrphan"}
StorageCases == {"overflow", "stale"}
NegativeCases == {"closedNegative", "negative", "negativeMissingReceivable"}
ReceivableAbsent == {"positiveMissingReceivable", "negativeMissingReceivable", "fixedMissingReceivable"}
ClosedCases == {"closed", "closedNegative", "closedReversed", "closedPrior"}
EarlierA == {"twoDays", "manual", "closedPrior"}
LastRun == IF scenario \in MixedCases THEN 3 ELSE 2

Abs(n) == IF n < 0 THEN -n ELSE n
Between(start, finish, day) == start <= day /\ day <= finish
Activation(a) == IF a = "A" /\ scenario \in EarlierA THEN D-1 ELSE D
AllowOverdraft(a) == a = "B" /\ scenario \in (NegativeCases \cup ReceivableAbsent)
ReceivableMapped(a) == a # "B" \/ scenario \notin ReceivableAbsent
StandardSavings(a) == a # "B" \/ scenario # "fixedMissingReceivable"
Active(a) == scenario # "emptyStatus"
Periodic(a) == scenario # "emptyCash"
PositiveNominalRate(a) == scenario # "emptyRate"
AccountClosure(a) == IF scenario = "emptyFutureClosure" THEN D+1 ELSE 0
OfficeClosure(a) == IF a = "B" /\ run = 1 /\ scenario \in ClosedCases THEN D ELSE 0
OverdraftRatePresent(a) == a # "B" \/ scenario # "nullOverdraft" \/ run > 1
HasMapping(a, gl) ==
    CASE gl = "R" -> ReceivableMapped(a)
      [] a = "B" /\ run = 1 /\ scenario = "missingDebit" /\ gl = "E" -> FALSE
      [] a = "B" /\ run = 1 /\ scenario = "missingCredit" /\ gl = "P" -> FALSE
      [] OTHER -> TRUE
CalculationType(a) == IF a = "A" /\ scenario \in {"advance", "manual"} THEN 2 ELSE 1
PostingSetting(a) == IF a = "B" /\ scenario = "invalidCompounding" THEN 8 ELSE 1

Principal(kind, value, start, finish) ==
    [kind |-> kind, cents |-> value, day |-> start, ending |-> finish]
Transactions(a) ==
    IF a = "A"
    THEN IF scenario \in EarlierA
         THEN <<Principal("deposit",100000,D-1,D-1), Principal("deposit",200000,D,D)>>
                \o (IF scenario = "manual" THEN <<Principal("manualInterest",100,D,0)>> ELSE <<>>)
         ELSE <<Principal("deposit",100000,D,D)>>
    ELSE CASE scenario \in NegativeCases -> <<Principal("withdrawal",200000,D,D)>>
           [] scenario = "noEligibleBalances" ->
                 <<Principal("reversedDeposit",200000,D,D),
                   Principal("interest",200000,D,D), Principal("reversal",200000,D,D)>>
           [] scenario = "partialBalance" -> <<Principal("deposit",200000,D,D+1)>>
           [] scenario = "overflow" -> <<Principal("largeDepositInMillions",20000,D,D)>>
           [] OTHER -> <<Principal("deposit",200000,D,D)>>
ManualDates(a) ==
    {t.day : t \in {v \in {Transactions(a)[i] : i \in 1..Len(Transactions(a))} :
                            v.kind = "manualInterest"}}
BalanceInputs(a) ==
    LET oldAccruals == {t \in work.rows : t.account = a /\ ~t.reversed}
        loaded == {Principal("accrual",t.amount,t.day,0) : t \in oldAccruals}
        principal == SelectSeq(Transactions(a), LAMBDA t: t.kind \in {"deposit", "withdrawal"})
    IN principal \o [i \in 1..Cardinality(loaded) |->
                          CHOOSE t \in loaded :
                              Cardinality({prev \in loaded : prev.day < t.day}) = i-1]

AccrualRow(r, a, day, slot, signed, balance, reversed) ==
    [id |-> <<r,a,day,slot>>, account |-> a, day |-> day,
     amount |-> Abs(signed), signed |-> signed, balance |-> balance, reversed |-> reversed]
Posting(row, leg, gl, r, mirror) ==
    [tx |-> row.id, ref |-> <<"S",row.id>>, account |-> row.account, day |-> row.day,
     side |-> leg, gl |-> gl, amount |-> row.amount, written |-> r, mirror |-> mirror]
DebitGL(row) == IF row.signed > 0 THEN "E" ELSE "R"
CreditGL(row) == IF row.signed > 0 THEN "P" ELSE "I"

OldValid == AccrualRow(0,"B",D,1,200,200000,FALSE)
OldReversed == AccrualRow(0,"B",D,2,200,200000,TRUE)
PastValid == AccrualRow(0,"A",D-1,1,100,100000,FALSE)
OriginalRows ==
    CASE scenario \in {"historicValid", "historicOrphan"} -> {OldValid}
      [] scenario \in {"historicReversed", "closedReversed"} -> {OldReversed}
      [] scenario = "historicMixed" -> {OldValid,OldReversed}
      [] scenario = "closedPrior" -> {PastValid}
      [] OTHER -> {}
HistoryJournal(t) ==
    {Posting(t,"debit","E",0,FALSE), Posting(t,"credit","P",0,FALSE)}
    \cup (IF t.reversed THEN {Posting(t,"credit","E",0,TRUE),Posting(t,"debit","P",0,TRUE)} ELSE {})
InitialDB ==
    [rows |-> OriginalRows,
     journal |-> IF scenario = "historicOrphan" THEN {} ELSE UNION {HistoryJournal(t) : t \in OriginalRows},
     progress |-> [a \in Accounts |-> CASE scenario = "emptyFutureProgress" -> D+1
                                        [] scenario = "closedPrior" /\ a = "A" -> D-1
                                        [] OTHER -> 0]]

Window(start, finish) == [start |-> start, finish |-> finish]
(* Calculation type 1 maps to DAILY posting. Type 2 maps to INVALID posting. *)
Windows(a, start) ==
    IF start > date THEN <<>>
    ELSE IF CalculationType(a) = 1
         THEN [i \in 1..(date-start+1) |-> Window(start+i-1,start+i-1)]
         ELSE LET manual == {d \in ManualDates(a) : start < d /\ d <= date}
              IN IF manual = {} THEN <<Window(start,date)>>
                 ELSE LET day == CHOOSE d \in manual : TRUE
                      IN <<Window(start,day-1),Window(day,date)>>

RECURSIVE KeepBalances(_,_,_,_)
KeepBalances(input, win, i, opening) ==
    IF i > Len(input)
    THEN [closing |-> opening, balances |-> <<>>]
    ELSE LET t == input[i]
             complete == t.ending # 0 /\ win.start <= t.day /\ t.ending <= win.finish
             partial == t.ending # 0 /\ (Between(t.day,t.ending,win.start) \/ Between(t.day,t.ending,win.finish))
             startsInWindow == t.day >= win.start
             deposit == t.kind = "deposit"
             closing == CASE complete /\ deposit -> opening+t.cents
                           [] (complete \/ (partial /\ startsInWindow)) /\ ~deposit -> opening-t.cents
                           [] OTHER -> opening
             rest == KeepBalances(input,win,i+1,closing)
         IN [closing |-> rest.closing,
             balances |-> IF complete \/ partial THEN <<closing>> \o rest.balances ELSE rest.balances]

(* Cents for principals and millicents for subcent interest carried across windows. *)
RECURSIVE SumInterest(_,_,_)
SumInterest(a, balances, accrued) ==
    IF Len(balances) = 0 THEN accrued
    ELSE LET present == Head(balances)*1000+accrued
             earned == IF present < 0 /\ ~AllowOverdraft(a) THEN 0
                       ELSE IF present < 0 THEN -(Abs(present) \div 1000)
                       ELSE present \div 1000
         IN SumInterest(a,Tail(balances),accrued+earned)

Rounded(n) == IF n < 0 THEN -((Abs(n)+500) \div 1000) ELSE (n+500) \div 1000
RECURSIVE Compute(_,_,_,_)
Compute(a, windows, balance, compound) ==
    IF Len(windows) = 0 THEN <<>>
    ELSE LET win == Head(windows)
             balances == KeepBalances(BalanceInputs(a),win,1,balance)
             daily == IF Len(balances.balances) = 0 THEN <<balance>> ELSE balances.balances
             after == IF PostingSetting(a) = 8 THEN compound ELSE SumInterest(a,daily,compound)
             signed == Rounded(after-compound)
             next == Compute(a,Tail(windows),balances.closing,after)
         IN <<[day |-> win.finish, signed |-> signed, balance |-> balances.closing, exceedsRange |-> FALSE]>> \o next

(* For this large deposit, express the balance in millions before calculating interest.
   First round daily rate is 1000. After repair, the daily rate is 1 / 100000.
   DECIMAL(19,6) stores fewer than 10 million whole millions. *)
LargeDepositPeriod(t) ==
    LET highRate == run = 1
        exceedsRange == highRate /\ t.cents*1000 >= 10000000
    IN [day |-> t.day, signed |-> IF highRate THEN 0 ELSE t.cents*1000,
        balance |-> 400000, exceedsRange |-> exceedsRange]
Calculated(a, windows) ==
    LET firstTransaction == Head(Transactions(a))
    IN IF firstTransaction.kind = "largeDepositInMillions" /\ Len(windows) > 0
       THEN <<LargeDepositPeriod(firstTransaction)>>
       ELSE Compute(a,windows,0,0)

Phases ==
    {"start","pick","load","calculate","savingsFlush","bridge","checkClosure",
     "debit","credit","journalFlush","catch","finish","report","observe"}
Errors == {"none","nullOverdraft","amountRange","staleVersion","closed",
           "missingDebit","missingCredit","failedConnection"}
EmptyState(before) ==
    [phase |-> "start", before |-> before, candidates |-> <<>>, remaining |-> <<>>,
     account |-> "A", since |-> 0, version |-> 0, attempted |-> <<>>, skipped |-> {},
     completed |-> {}, errors |-> [a \in Accounts |-> "none"], problem |-> "none",
     rollbackOnly |-> FALSE, blocked |-> FALSE, oldIds |-> {}, oldReversed |-> {},
     proposed |-> {}, oversize |-> FALSE, bridge |-> {}, journalRow |-> OldValid, savedJournal |-> {},
     batch |-> "pending", outcome |-> "pending"]

Init ==
    /\ scenario \in Contexts
    /\ order \in {<<"A","B">>, <<"B","A">>}
    /\ connectionContinues \in IF scenario \in StorageCases THEN BOOLEAN ELSE {TRUE}
    /\ db = InitialDB
    /\ work = db
    /\ run = 1
    /\ date = D
    /\ versions = [a \in Accounts |-> 0]
    /\ state = EmptyState(db)
    /\ first = db

Candidate(a) ==
    /\ Active(a) /\ Periodic(a) /\ PositiveNominalRate(a)
    /\ AccountClosure(a) <= date
    /\ db.progress[a] <= date
Start ==
    /\ state.phase = "start"
    /\ LET picked == SelectSeq(order,LAMBDA a: Candidate(a))
       IN state' = [state EXCEPT !.phase = "pick", !.candidates = picked, !.remaining = picked]
    /\ UNCHANGED <<scenario,order,connectionContinues,db,work,run,date,versions,first>>

Pick ==
    /\ state.phase = "pick"
    /\ IF Len(state.remaining) = 0 THEN state' = [state EXCEPT !.phase = "finish"]
       ELSE LET a == Head(state.remaining)
                skip == StandardSavings(a) /\ AllowOverdraft(a) /\ ~ReceivableMapped(a)
            IN IF skip
               THEN state' = [state EXCEPT !.remaining = Tail(@), !.skipped = @ \cup {a}]
               ELSE state' = [state EXCEPT !.phase = "load", !.account = a,
                               !.remaining = Tail(@), !.attempted = Append(@,a)]
    /\ UNCHANGED <<scenario,order,connectionContinues,db,work,run,date,versions,first>>

Load ==
    /\ state.phase = "load"
    /\ LET a == state.account
           old == {t \in work.rows : t.account = a}
           start == IF state.before.progress[a] = 0 THEN Activation(a) ELSE state.before.progress[a]
       IN state' = [state EXCEPT !.phase = "calculate", !.since = start, !.version = versions[a],
                                !.oldIds = {t.id : t \in old},
                                !.oldReversed = {t.id : t \in {t \in old : t.reversed}},
                                !.proposed = {}, !.oversize = FALSE, !.bridge = {}, !.savedJournal = {}]
    /\ UNCHANGED <<scenario,order,connectionContinues,db,work,run,date,versions,first>>

Fail(problem, marksRollback, blocks) ==
    state' = [state EXCEPT !.phase = "catch", !.problem = problem,
                          !.rollbackOnly = @ \/ marksRollback, !.blocked = @ \/ blocks]

Calculate ==
    /\ state.phase = "calculate"
    /\ LET a == state.account
           windows == Windows(a,state.since)
       IN IF Len(windows) > 0 /\ ~OverdraftRatePresent(a)
          THEN Fail("nullOverdraft",FALSE,FALSE)
          ELSE LET periods == Calculated(a,windows)
                   existing == {t.day : t \in {t \in work.rows : t.account = a /\ ~t.reversed}}
                   following == {p \in {periods[i] : i \in 1..Len(periods)} : p.day \notin existing}
                   additions == {AccrualRow(run,a,p.day,1,p.signed,p.balance,FALSE) :
                                    p \in {r \in following : r.signed # 0}}
                   oversize == \E p \in following : p.exceedsRange
               IN state' = [state EXCEPT !.phase = "savingsFlush", !.proposed = additions, !.oversize = oversize]
    /\ UNCHANGED <<scenario,order,connectionContinues,db,work,run,date,versions,first>>

ConcurrentAccountUpdate ==
    /\ state.phase = "savingsFlush" /\ scenario = "stale" /\ state.account = "B" /\ run = 1
    /\ versions["B"] = state.version
    /\ versions' = [versions EXCEPT !["B"] = @+1]
    /\ UNCHANGED <<scenario,order,connectionContinues,db,work,run,date,state,first>>

SavingsFlush ==
    /\ state.phase = "savingsFlush"
    /\ LET a == state.account
           needsConflict == scenario = "stale" /\ a = "B" /\ run = 1
       IN /\ (~needsConflict \/ versions[a] # state.version)
          /\ CASE state.blocked ->
                    /\ Fail("failedConnection",TRUE,TRUE) /\ UNCHANGED work
                [] versions[a] # state.version ->
                    /\ Fail("staleVersion",TRUE,~connectionContinues) /\ UNCHANGED work
                [] state.oversize ->
                    /\ Fail("amountRange",TRUE,~connectionContinues) /\ UNCHANGED work
                [] OTHER ->
                    /\ work' = [work EXCEPT !.rows = @ \cup state.proposed, !.progress[a] = state.since]
                    /\ state' = [state EXCEPT !.phase = "bridge"]
    /\ UNCHANGED <<scenario,order,connectionContinues,db,run,date,versions,first>>

Bridge ==
    /\ state.phase = "bridge"
    /\ LET delta == {t \in work.rows :
                       t.account = state.account /\
                       ((t.reversed /\ t.id \notin state.oldReversed) \/ t.id \notin state.oldIds)}
       IN state' = [state EXCEPT !.phase = "checkClosure", !.bridge = delta]
    /\ UNCHANGED <<scenario,order,connectionContinues,db,work,run,date,versions,first>>

CheckClosure ==
    /\ state.phase = "checkClosure"
    /\ IF state.bridge = {} THEN state' = [state EXCEPT !.phase = "journalFlush"]
       ELSE LET t == CHOOSE t \in state.bridge : \A other \in state.bridge : t.day <= other.day
            IN IF OfficeClosure(state.account) >= t.day
               THEN Fail("closed",TRUE,FALSE)
               ELSE state' = [state EXCEPT !.phase = "debit", !.journalRow = t, !.bridge = @ \ {t}]
    /\ UNCHANGED <<scenario,order,connectionContinues,db,work,run,date,versions,first>>

SaveLeg ==
    /\ state.phase \in {"debit","credit"}
    /\ LET debit == state.phase = "debit"
           row == state.journalRow
           gl == IF debit THEN DebitGL(row) ELSE CreditGL(row)
       IN IF ~HasMapping(state.account,gl)
          THEN Fail(IF debit THEN "missingDebit" ELSE "missingCredit",TRUE,FALSE)
          ELSE state' = [state EXCEPT !.phase = IF debit THEN "credit" ELSE "checkClosure",
                                      !.savedJournal = @ \cup {Posting(row,state.phase,gl,run,FALSE)}]
    /\ UNCHANGED <<scenario,order,connectionContinues,db,work,run,date,versions,first>>

JournalFlush ==
    /\ state.phase = "journalFlush"
    /\ LET committed == [work EXCEPT !.journal = @ \cup state.savedJournal]
       IN /\ db' = committed
          /\ work' = committed
    /\ state' = [state EXCEPT !.phase = "pick", !.completed = @ \cup {state.account}]
    /\ UNCHANGED <<scenario,order,connectionContinues,run,date,versions,first>>

Catch ==
    /\ state.phase = "catch"
    /\ work' = db
    /\ state' = [state EXCEPT !.phase = "pick", !.errors[state.account] = state.problem,
                          !.rollbackOnly = FALSE, !.blocked = FALSE]
    /\ UNCHANGED <<scenario,order,connectionContinues,db,run,date,versions,first>>

Finish ==
    /\ state.phase = "finish"
    /\ LET anyError == \E a \in Accounts : state.errors[a] # "none"
       IN state' = [state EXCEPT !.phase = "report",
                                !.batch = IF anyError THEN "failed" ELSE "success"]
    /\ UNCHANGED <<scenario,order,connectionContinues,db,work,run,date,versions,first>>

Report ==
    /\ state.phase = "report"
    /\ state' = [state EXCEPT !.phase = "observe", !.outcome = state.batch]
    /\ first' = IF run = 1 THEN db ELSE first
    /\ UNCHANGED <<scenario,order,connectionContinues,db,work,run,date,versions>>

Restart ==
    /\ state.phase = "observe" /\ run < LastRun
    /\ run' = run+1
    /\ date' = IF scenario = "advance" THEN D+1 ELSE date
    /\ state' = EmptyState(db)
    /\ UNCHANGED <<scenario,order,connectionContinues,db,work,versions,first>>

Terminal ==
    /\ state.phase = "observe" /\ run = LastRun
    /\ UNCHANGED vars

Next == Start \/ Pick \/ Load \/ Calculate \/ ConcurrentAccountUpdate \/ SavingsFlush
        \/ Bridge \/ CheckClosure \/ SaveLeg \/ JournalFlush \/ Catch \/ Finish \/ Report
        \/ Restart \/ Terminal

IdOK(id) == id \in ((0..3) \X Accounts \X Days \X (1..2))
Cents == 1..20000000
RowOK(t) ==
    /\ IdOK(t.id) /\ t.account \in Accounts /\ t.day \in Days /\ t.amount \in Cents
    /\ t.signed \in (-20000000)..20000000
    /\ t.balance \in (-200000)..400000
    /\ t.reversed \in BOOLEAN
JournalOK(j) ==
    /\ IdOK(j.tx) /\ j.ref[1] = "S" /\ IdOK(j.ref[2])
    /\ j.account \in Accounts /\ j.day \in Days /\ j.side \in Sides /\ j.gl \in GLs
    /\ j.amount \in Cents /\ j.written \in 0..3 /\ j.mirror \in BOOLEAN
DBOK(d) ==
    /\ \A t \in d.rows : RowOK(t)
    /\ \A j \in d.journal : JournalOK(j) /\ \E t \in d.rows : t.id = j.tx
    /\ d.progress \in [Accounts -> 0..3]
AccountSeq(s) == Len(s) <= 2 /\ \A i \in 1..Len(s) : s[i] \in Accounts

TypeOK ==
    /\ scenario \in Contexts /\ order \in {<<"A","B">>, <<"B","A">>}
    /\ connectionContinues \in BOOLEAN /\ run \in 1..3 /\ date \in Days
    /\ versions \in [Accounts -> 0..1]
    /\ DBOK(db) /\ DBOK(work) /\ DBOK(state.before) /\ DBOK(first)
    /\ state.phase \in Phases /\ state.account \in Accounts
    /\ AccountSeq(state.candidates) /\ AccountSeq(state.remaining) /\ AccountSeq(state.attempted)
    /\ state.skipped \subseteq Accounts /\ state.completed \subseteq Accounts
    /\ state.since \in 0..3 /\ state.version \in 0..1
    /\ state.errors \in [Accounts -> Errors] /\ state.problem \in Errors
    /\ state.rollbackOnly \in BOOLEAN /\ state.blocked \in BOOLEAN /\ state.oversize \in BOOLEAN
    /\ \A id \in state.oldIds \cup state.oldReversed : IdOK(id)
    /\ \A t \in state.proposed \cup state.bridge \cup {state.journalRow} : RowOK(t)
    /\ \A j \in state.savedJournal : JournalOK(j)
    /\ state.batch \in {"pending","success","failed"} /\ state.outcome \in {"pending","success","failed"}

(* Requirements are checked against committed data and independent fixture expectations. *)
RowsOf(d,a) == {t \in d.rows : t.account = a}
JournalOf(d,a) == {j \in d.journal : j.account = a}
AccountUnchanged(before, after, a) ==
    /\ RowsOf(before,a) = RowsOf(after,a)
    /\ JournalOf(before,a) = JournalOf(after,a)
    /\ before.progress[a] = after.progress[a]

RECURSIVE Net(_,_)
Net(journal, gl) ==
    LET items == {j \in journal : j.gl = gl}
    IN IF items = {} THEN 0
       ELSE LET j == CHOOSE j \in items : TRUE
            IN (IF j.side = "debit" THEN j.amount ELSE -j.amount) + Net(items \ {j},gl)
LedgerDelta(before,after) == [gl \in GLs |-> Net(after.journal,gl)-Net(before.journal,gl)]
ZeroLedger == [gl \in GLs |-> 0]

ExpectedA == IF scenario = "closedPrior" THEN 300 ELSE 100
ExpectedB == CASE scenario = "overflow" -> 20000000
                 [] scenario = "closedNegative" -> -200
                 [] OTHER -> 200
ExpectedProgressA == IF scenario = "closedPrior" THEN D-1 ELSE D
ExpectedPostings(before, after, a, cents, progress, debitGL, creditGL) ==
    LET newRows == RowsOf(after,a) \ RowsOf(before,a)
        newJournal == JournalOf(after,a) \ JournalOf(before,a)
    IN /\ RowsOf(before,a) \subseteq RowsOf(after,a)
       /\ JournalOf(before,a) \subseteq JournalOf(after,a)
       /\ after.progress[a] = progress
       /\ Cardinality(newRows) = 1
       /\ Cardinality(newJournal) = 2
       /\ \A t \in newRows :
             /\ t.account = a /\ t.day = D /\ t.amount = Abs(cents)
             /\ t.signed = cents /\ ~t.reversed
             /\ Cardinality({e \in newJournal : e.tx = t.id /\ e.ref = <<"S",t.id>> /\
                                  e.account = a /\ e.day = D /\ e.amount = Abs(cents) /\
                                  e.side = "debit" /\ e.gl = debitGL}) = 1
             /\ Cardinality({e \in newJournal : e.tx = t.id /\ e.ref = <<"S",t.id>> /\
                                  e.account = a /\ e.day = D /\ e.amount = Abs(cents) /\
                                  e.side = "credit" /\ e.gl = creditGL}) = 1

AEffect(before,after) == ExpectedPostings(before,after,"A",ExpectedA,ExpectedProgressA,"E","P")
BEffect(before,after) ==
    IF scenario = "closedNegative"
    THEN ExpectedPostings(before,after,"B",ExpectedB,D,"R","I")
    ELSE ExpectedPostings(before,after,"B",ExpectedB,D,"E","P")
AOnlyGL == [gl \in GLs |-> CASE gl = "E" -> ExpectedA [] gl = "P" -> -ExpectedA [] OTHER -> 0]
BothGL ==
    IF scenario = "closedNegative"
    THEN [gl \in GLs |-> CASE gl = "E" -> ExpectedA [] gl = "P" -> -ExpectedA
                           [] gl = "R" -> 200 [] OTHER -> -200]
    ELSE [gl \in GLs |-> CASE gl = "E" -> ExpectedA+ExpectedB [] gl = "P" -> -(ExpectedA+ExpectedB)
                           [] OTHER -> 0]

Observing(n) == state.phase = "observe" /\ run = n
MixedObservation == scenario \in MixedCases /\ Observing(1)
LaterCandidateObservation == MixedObservation /\ order = <<"B","A">>
RetryObservation == scenario \in MixedCases /\ Observing(2)
ReplayObservation == (scenario \in MixedCases /\ Observing(3)) \/
                     (scenario \notin (MixedCases \cup {"advance"}) /\ Observing(2))
BaselineObservation == scenario = "normal" /\ Observing(1)

UnreachedMixed == ~MixedObservation
UnreachedLaterCandidate == ~LaterCandidateObservation
UnreachedRetry == ~RetryObservation
UnreachedReplay == ~ReplayObservation
UnreachedBaseline == ~BaselineObservation

MixedFailureReported == MixedObservation => (state.batch = "failed" /\ state.outcome = "failed")
OtherCandidateAttempted == LaterCandidateObservation => state.attempted = <<"B","A">>
FailedAccountClean == MixedObservation => AccountUnchanged(state.before,db,"B")
RetrySucceeded == RetryObservation => state.outcome = "success"
RetrySingleEffect ==
    RetryObservation => (AEffect(InitialDB,db) /\ BEffect(InitialDB,db) /\ LedgerDelta(InitialDB,db) = BothGL)
SameDayReplayStable ==
    ReplayObservation => (state.outcome = "success" /\ db = state.before /\ LedgerDelta(state.before,db) = ZeroLedger)
NormalSucceeded == BaselineObservation => state.outcome = "success"
NormalEffects ==
    BaselineObservation => (AEffect(InitialDB,db) /\ BEffect(InitialDB,db) /\ LedgerDelta(InitialDB,db) = BothGL)

AllAccountsRolledBack == MixedObservation => (db = state.before /\ LedgerDelta(state.before,db) = ZeroLedger)
AllAccountsReprocessed ==
    RetryObservation => (AEffect(state.before,db) /\ BEffect(state.before,db) /\
                          LedgerDelta(state.before,db) = BothGL /\ state.attempted = order)
SuccessfulAccountRetained ==
    MixedObservation => (AEffect(state.before,db) /\ AccountUnchanged(state.before,db,"B") /\
                          LedgerDelta(state.before,db) = AOnlyGL)
PreviouslySuccessfulAccountNotRebooked ==
    RetryObservation => (AEffect(InitialDB,first) /\ AccountUnchanged(first,db,"A") /\
                          BEffect(first,db) /\ LedgerDelta(InitialDB,db) = BothGL)

=============================================================================
