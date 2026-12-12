------------------------------- MODULE Model -------------------------------
EXTENDS Integers, Sequences, FiniteSets

VARIABLES fault, initialMarks, reversedHistory, durable, run, history

Accounts == 1..2
Days == 1..2
LastDay == 2
Inputs == << <<2, 3>>, <<5, 7>> >>
OpeningGL == [debit |-> 13, credit |-> 17]
FaultPoints == {"calculate", "save", "credit", "flush"}
Faults == {[account |-> 0, point |-> "none"]}
          \cup [account : Accounts, point : FaultPoints]
Marks == {-1, 1, 2}
Stages == {"start", "enter", "calculate", "save", "selectJournal",
           "debit", "credit", "flush", "advance", "finish", "done"}

AttemptRows == [savings : [Days -> 0..4], reversed : [Days -> 0..1],
                accrualAmount : [Days -> 0..28], debit : [Days -> 0..28], credit : [Days -> 0..28],
                mark : Marks]
Books == [Accounts -> AttemptRows]

InitialRows(a) ==
    [savings |-> [d \in Days |-> IF reversedHistory /\ a = 1 /\ d = 1 THEN 1 ELSE 0],
     reversed |-> [d \in Days |-> IF reversedHistory /\ a = 1 /\ d = 1 THEN 1 ELSE 0],
     accrualAmount |-> [d \in Days |-> 0],
     debit |-> [d \in Days |-> 0],
     credit |-> [d \in Days |-> 0],
     mark |-> initialMarks[a]]

InitialBooks == [a \in Accounts |-> InitialRows(a)]
ZeroDays == [d \in Days |-> 0]
BlankRun(book) ==
    [stage |-> "start", account |-> 1, day |-> 1,
     fresh |-> ZeroDays, attempted |-> {}, errors |-> {},
     fromDate |-> 1, pending |-> book]

RoundResult ==
    [report : {"completed", "failed"}, attempted : SUBSET Accounts,
     errors : SUBSET Accounts, added : SUBSET Accounts, after : Books]

Init ==
    /\ fault \in Faults
    /\ initialMarks \in [Accounts -> {-1, 1}]
    /\ reversedHistory \in BOOLEAN
    /\ durable = InitialBooks
    /\ run = BlankRun(durable)
    /\ history = <<>>

TypeOK ==
    /\ fault \in Faults
    /\ initialMarks \in [Accounts -> {-1, 1}]
    /\ reversedHistory \in BOOLEAN
    /\ durable \in Books
    /\ run \in [stage : Stages, account : Accounts, day : 1..3,
                fresh : [Days -> 0..7], attempted : SUBSET Accounts,
                errors : SUBSET Accounts, fromDate : Days, pending : Books]
    /\ Len(history) \in 0..3
    /\ \A i \in DOMAIN history : history[i] \in RoundResult

ActiveFault(point) ==
    Len(history) = 0 /\ fault.account = run.account /\ fault.point = point

NotFutureCandidate(a) ==
    durable[a].mark = -1 \/ durable[a].mark <= LastDay

Start ==
    /\ run.stage = "start"
    /\ run' = [BlankRun(durable) EXCEPT !.stage = "enter"]
    /\ UNCHANGED <<durable, history>>

Enter ==
    /\ run.stage = "enter"
    /\ LET mark == durable[run.account].mark
           from == IF mark = -1 THEN 1 ELSE mark
       IN IF NotFutureCandidate(run.account)
          THEN run' = [run EXCEPT !.stage = "calculate",
                       !.attempted = @ \cup {run.account},
                       !.fromDate = from, !.day = from, !.fresh = ZeroDays]
          ELSE run' = [run EXCEPT !.stage = "advance"]
    /\ UNCHANGED <<durable, history>>

RecordFailure(r) ==
    [r EXCEPT !.errors = @ \cup {r.account}, !.stage = "advance"]

Calculate ==
    /\ run.stage = "calculate"
    /\ LET a == run.account
           d == run.day
           next == IF d = LastDay THEN "save" ELSE "calculate"
           existing == run.pending[a]
           amount == IF existing.savings[d] = existing.reversed[d]
                     THEN Inputs[a][d] ELSE 0
       IN run' = IF ActiveFault("calculate") /\ d = LastDay
                 THEN RecordFailure(run)
                 ELSE [run EXCEPT !.stage = next, !.day = d + 1,
                                  !.fresh[d] = amount]
    /\ UNCHANGED <<durable, history>>

Save ==
    /\ run.stage = "save"
    /\ LET a == run.account
           saved == [run EXCEPT
                    !.pending[a].savings = [d \in Days |-> @[d] + (IF run.fresh[d] > 0 THEN 1 ELSE 0)],
                    !.pending[a].accrualAmount = [d \in Days |-> @[d] + run.fresh[d]],
                    !.pending[a].mark = run.fromDate,
                    !.stage = "selectJournal", !.day = 1]
       IN run' = IF ActiveFault("save") THEN RecordFailure(saved) ELSE saved
    /\ UNCHANGED <<durable, history>>

SelectJournal ==
    /\ run.stage = "selectJournal"
    /\ run' = CASE run.day = LastDay + 1 -> [run EXCEPT !.stage = "flush"]
                   [] run.fresh[run.day] > 0 -> [run EXCEPT !.stage = "debit"]
                   [] OTHER -> [run EXCEPT !.day = @ + 1]
    /\ UNCHANGED <<durable, history>>

Debit ==
    /\ run.stage = "debit"
    /\ LET a == run.account
           d == run.day
       IN run' = [run EXCEPT !.pending[a].debit[d] = @ + run.fresh[d], !.stage = "credit"]
    /\ UNCHANGED <<durable, history>>

Credit ==
    /\ run.stage = "credit"
    /\ LET a == run.account
           d == run.day
       IN run' = IF ActiveFault("credit") /\ d = LastDay
                 THEN RecordFailure(run)
                 ELSE [run EXCEPT !.pending[a].credit[d] = @ + run.fresh[d],
                                  !.stage = "selectJournal", !.day = d + 1]
    /\ UNCHANGED <<durable, history>>

Flush ==
    /\ run.stage = "flush"
    /\ run' = IF ActiveFault("flush") THEN RecordFailure(run)
              ELSE [run EXCEPT !.stage = "advance"]
    /\ UNCHANGED <<durable, history>>

Advance ==
    /\ run.stage = "advance"
    /\ LET a == run.account
           after == IF a \in (run.attempted \ run.errors)
                    THEN [durable EXCEPT ![a] = run.pending[a]] ELSE durable
       IN /\ durable' = after
          /\ run' = [run EXCEPT !.pending[a] = after[a],
                                !.stage = IF a = 2 THEN "finish" ELSE "enter",
                                !.account = IF a = 2 THEN a ELSE a + 1]
    /\ UNCHANGED history

NewAccrualAccounts(before, after) ==
    {a \in Accounts : \E d \in Days : after[a].savings[d] > before[a].savings[d]}

Finish ==
    /\ run.stage = "finish"
    /\ LET failed == run.errors # {}
           before == IF Len(history) = 0 THEN InitialBooks ELSE history[Len(history)].after
       IN /\ UNCHANGED durable
          /\ history' = Append(history,
                [report |-> IF failed THEN "failed" ELSE "completed",
                 attempted |-> run.attempted, errors |-> run.errors,
                 added |-> NewAccrualAccounts(before, durable), after |-> durable])
          /\ run' = IF Len(history) = 2
                     THEN [BlankRun(durable) EXCEPT !.stage = "done"]
                     ELSE BlankRun(durable)

Next ==
    /\ UNCHANGED <<fault, initialMarks, reversedHistory>>
    /\ \/ Start \/ Enter \/ Calculate \/ Save \/ SelectJournal \/ Debit
       \/ Credit \/ Flush \/ Advance \/ Finish
       \/ /\ run.stage = "done"
          /\ UNCHANGED <<durable, run, history>>

LedgerFor(a, book, side) ==
    LET amounts == IF side = "debit" THEN book[a].debit ELSE book[a].credit
    IN amounts[1] + amounts[2]

SharedGL(book) ==
    [debit |-> OpeningGL.debit + LedgerFor(1, book, "debit") + LedgerFor(2, book, "debit"),
     credit |-> OpeningGL.credit + LedgerFor(1, book, "credit") + LedgerFor(2, book, "credit")]

Once(a, book) ==
    \A d \in Days :
        /\ book[a].savings[d] - book[a].reversed[d] = 1
        /\ book[a].accrualAmount[d] = Inputs[a][d]
        /\ book[a].debit[d] = Inputs[a][d]
        /\ book[a].credit[d] = Inputs[a][d]

AccrualTotal(a) == Inputs[a][1] + Inputs[a][2]

AfterFirstMixed == Len(history) >= 1 /\ fault.account \in Accounts
AfterMixedRetry == Len(history) >= 2 /\ fault.account \in Accounts
AfterMixedReplay == Len(history) = 3 /\ fault.account \in Accounts
AfterControl == Len(history) >= 1 /\ fault.account = 0

FirstMixedUnreached == ~AfterFirstMixed
MixedRetryUnreached == ~AfterMixedRetry
MixedReplayUnreached == ~AfterMixedReplay
ControlUnreached == ~AfterControl

OtherAccountsAttempted ==
    AfterFirstMixed => history[1].attempted = Accounts

FirstRoundReportedFailed ==
    AfterFirstMixed => history[1].report = "failed"

FailedAccountClean ==
    AfterFirstMixed => history[1].after[fault.account] = InitialBooks[fault.account]

RetryExactlyOnce ==
    AfterMixedRetry =>
        /\ history[2].report = "completed"
        /\ \A a \in Accounts : Once(a, history[2].after)

ReplayExactlyOnce ==
    AfterMixedReplay =>
        /\ history[3].report = "completed"
        /\ history[3].added = {}
        /\ \A a \in Accounts : Once(a, history[3].after)

NormalRunPosts ==
    AfterControl =>
        /\ history[1].report = "completed"
        /\ \A a \in Accounts : Once(a, history[1].after)

RollbackWholeRound ==
    AfterFirstMixed =>
        /\ history[1].after = InitialBooks
        /\ SharedGL(history[1].after) = OpeningGL

RetryWholeRound ==
    AfterMixedRetry =>
        /\ history[2].attempted = Accounts
        /\ history[2].added = Accounts

KeepSuccessfulAccrualAndGL ==
    AfterFirstMixed =>
        LET good == 3 - fault.account
            added == AccrualTotal(good)
            after == history[1].after
        IN /\ Once(good, after)
           /\ after[fault.account] = InitialBooks[fault.account]
           /\ SharedGL(after) = [debit |-> OpeningGL.debit + added,
                                 credit |-> OpeningGL.credit + added]

KeepSuccessfulProgress ==
    AfterFirstMixed => history[1].after[3 - fault.account].mark = LastDay

RetryMissingAccountOnly ==
    AfterMixedRetry => history[2].added = {fault.account}

FaultObservedAtRoundEnd ==
    AfterFirstMixed => history[1].errors = {fault.account}

=============================================================================
