------------------------------- MODULE Model -------------------------------
EXTENDS Integers, Sequences, FiniteSets

VARIABLES profile, mode, book, before, trajectory, event, writes, jobs, step,
          changedSinceJob, successfulJobs
vars == <<profile, mode, book, before, trajectory, event, writes, jobs, step,
          changedSinceJob, successfulJobs>>

Days == 1..3
Daily == "daily"
Span == "span"
Full == "history"
Pivot == "cutoff"
Relaxed == "cutoff-minus-one"
NoPivotDate == "cutoff-no-posting"
Modes == {Full, Pivot, Relaxed, NoPivotDate}
Today == IF profile = Daily THEN 3 ELSE 2
Cutoff == IF mode = Pivot THEN 2 ELSE 1
Amounts(d) ==
    IF profile = Daily THEN {20, -20, -150, -400} \union (IF d >= 2 THEN {500} ELSE {})
    ELSE {20, 500, -300, -400}
DebitAccounts == {"oldExpense", "expense"}
CreditAccounts == {"oldPayable", "payable"}
GLAccounts == DebitAccounts \union CreditAccounts \union {"cash", "control"}
NoEvent == [kind |-> "initial", date |-> 0, delta |-> 0, result |-> "none",
            dirty |-> FALSE, injected |-> FALSE, rerun |-> FALSE]
Evt(kind, date, delta, result, injected) ==
    [kind |-> kind, date |-> date, delta |-> delta, result |-> result,
     dirty |-> changedSinceJob, injected |-> injected,
     rerun |-> event.kind = "job" /\ event.result = "ok"]
Row(kind, day, amount, rev, last, count) ==
    [kind |-> kind, day |-> day, amount |-> amount, rev |-> rev,
     last |-> last, count |-> count]
Leg(i, day, isAccrual, account, amount, rev) ==
    [id |-> i, day |-> day, isAccrual |-> isAccrual, account |-> account,
     amount |-> amount, rev |-> rev]
Pair(i, row, debit, credit) ==
    <<Leg(i, row.day, row.kind = "A", debit, row.amount, FALSE),
      Leg(i, row.day, row.kind = "A", credit, -row.amount, FALSE)>>
Original(i, row) ==
    CASE row.kind = "A" -> Pair(i, row, "expense", "payable")
      [] row.kind = "D" -> Pair(i, row, "cash", "control")
      [] OTHER         -> Pair(i, row, "control", "cash")

Index(rows) == [i \in 1..Len(rows) |-> i]
RECURSIVE Sum(_)
Sum(s) == IF s = <<>> THEN 0 ELSE Head(s) + Sum(Tail(s))
Max(x, y) == IF x > y THEN x ELSE y
Min(x, y) == IF x < y THEN x ELSE y
Round(s) == (s + 250) \div 500
Cash(row) == CASE row.kind = "D" -> row.amount
               [] row.kind = "W" -> -row.amount
               [] OTHER          -> 0
CashRow(d, delta) ==
    IF delta > 0 THEN Row("D", d, delta, FALSE, 0, 0)
                 ELSE Row("W", d, -delta, FALSE, 0, 0)

SeedRows ==
    IF profile = Daily
    THEN <<Row("D", 1, 200, FALSE, 1, 1), Row("D", 2, 100, FALSE, 2, 1),
           Row("A", 2, 1, FALSE, 0, 0)>>
    ELSE <<Row("D", 1, 300, FALSE, 2, 2), Row("A", 2, 1, FALSE, 0, 0)>>
SeedGL ==
    LET rows == SeedRows
        n == Len(rows)
    IN Original(1, rows[1]) \o
       (IF profile = Daily THEN Original(2, rows[2]) ELSE <<>>) \o
       Pair(n, rows[n], "oldExpense", "oldPayable")
Seed ==
    [rows |-> SeedRows, gl |-> SeedGL, balance |-> 300, accruedFrom |-> 1]
SeedTrajectory ==
    IF profile = Daily THEN <<[day |-> 1, delta |-> 200], [day |-> 2, delta |-> 100]>>
                       ELSE <<[day |-> 1, delta |-> 300]>>

Init ==
    /\ profile \in {Daily, Span}
    /\ mode \in IF profile = Daily THEN Modes ELSE {Full, NoPivotDate}
    /\ book = [a |-> Seed, b |-> Seed]
    /\ before = book
    /\ trajectory = SeedTrajectory
    /\ event = NoEvent
    /\ writes = 0
    /\ jobs = 0
    /\ successfulJobs = 0
    /\ step = 0
    /\ changedSinceJob = FALSE

Earlier(rows, i, j) ==
    \/ rows[i].day < rows[j].day
    \/ rows[i].day = rows[j].day /\ i < j
Loaded(row) == mode = Full \/ row.day >= Cutoff
Eligible(rows, i) == ~rows[i].rev /\ Loaded(rows[i])
Ending(rows, i) ==
    LET following == {rows[j].day - 1 : j \in
                           {k \in 1..Len(rows) : Eligible(rows, k) /\ Earlier(rows, i, k)}}
    IN CHOOSE end \in following \union {Today} :
          \A candidate \in following \union {Today} : end <= candidate
Recalc(rows) ==
    [i \in 1..Len(rows) |->
       LET r == rows[i]
       IN IF ~Loaded(r) THEN r
          ELSE IF r.rev THEN [r EXCEPT !.last = 0, !.count = 0]
          ELSE LET last == Ending(rows, i)
               IN [r EXCEPT !.last = Max(r.day, last), !.count = last - r.day + 1]]
NewRows(rows, d, delta) ==
    LET flags == [i \in 1..Len(rows) |->
           LET r == rows[i]
           IN IF mode = Full /\ r.kind = "A" /\ r.day >= d
              THEN [r EXCEPT !.rev = TRUE] ELSE r]
    IN Recalc(Append(flags, CashRow(d, delta)))
NewlyReversed(old, rows, i) == i <= Len(old) /\ ~old[i].rev /\ rows[i].rev
ReverseLeg(leg) == [leg EXCEPT !.amount = -@, !.rev = TRUE]
RECURSIVE ReverseJournal(_, _, _, _)
ReverseJournal(oldRows, newRows, gl, i) ==
    IF i > Len(gl) THEN <<>>
    ELSE LET leg == gl[i]
         IN (IF NewlyReversed(oldRows, newRows, leg.id)
             THEN <<ReverseLeg(leg)>> ELSE <<>>) \o
            ReverseJournal(oldRows, newRows, gl, i + 1)
BalanceAtIndex(rows, i) ==
    Sum([j \in 1..Len(rows) |-> IF (Eligible(rows, j) /\ (j = i \/ Earlier(rows, j, i)))
                                THEN Cash(rows[j]) ELSE 0])
RejectedBalance(rows) ==
    \E i \in 1..Len(rows) : rows[i].kind = "W" /\ Loaded(rows[i]) /\ BalanceAtIndex(rows, i) < 0
\* In these windows the pivot summary's transient opening balance is zero:
\* cutoff-only never initializes it, and the relaxed fixture cuts at activation.
SourceCashBalance(rows) ==
    Sum([i \in 1..Len(rows) |-> IF Eligible(rows, i) THEN Cash(rows[i]) ELSE 0])
CommittedCash(old, rows) ==
    LET i == Len(rows)
    IN [old EXCEPT !.rows = rows,
          !.gl = @ \o ReverseJournal(old.rows, rows, old.gl, 1) \o Original(i, rows[i]),
          !.balance = SourceCashBalance(rows)]
Requested(d, delta, fault) ==
    LET permitted == d >= Cutoff /\ d <= Today
        rows == IF permitted THEN NewRows(book.a.rows, d, delta) ELSE book.a.rows
        result == CASE ~permitted -> "date"
                     [] delta < 0 /\ RejectedBalance(rows) -> "funds"
                     [] fault -> "rollback"
                     [] OTHER -> "ok"
    IN /\ event' = Evt("cash", d, delta, result, fault)
       /\ before' = book
       /\ book' = IF result = "ok" THEN [book EXCEPT !.a = CommittedCash(@, rows)]
                                     ELSE book
       /\ trajectory' = IF result = "ok" THEN Append(trajectory, [day |-> d, delta |-> delta])
                                          ELSE trajectory
       /\ changedSinceJob' = (changedSinceJob \/ result = "ok")
       /\ writes' = writes + 1
       /\ UNCHANGED <<jobs, successfulJobs>>

RECURSIVE Ordered(_, _)
Ordered(rows, d) ==
    IF d > Today THEN <<>>
    ELSE SelectSeq(Index(rows), LAMBDA i : rows[i].day = d /\ ~rows[i].rev)
         \o Ordered(rows, d + 1)
PeriodEnds == IF profile = Daily THEN 1..Today ELSE {Today}
StartOf(d) == IF profile = Daily THEN d ELSE 1
Overlaps(r, start, stop) == r.day <= stop /\ r.last >= start
PeriodRows(rows, start, stop) ==
    SelectSeq(Ordered(rows, 1), LAMBDA i : Overlaps(rows[i], start, stop))
FreshInJob(rows) ==
    \E i \in 1..Len(rows) :
        /\ rows[i].kind = "A"
        /\ ~rows[i].rev
        /\ rows[i].last = 0
        /\ rows[i].day \in book.a.accruedFrom..Today
RECURSIVE WalkPeriod(_, _, _, _, _, _)
WalkPeriod(rows, indices, start, stop, opening, interestBase) ==
    IF indices = <<>> THEN [closing |-> opening, base |-> interestBase]
    ELSE
        LET r == rows[Head(indices)]
            first == Max(start, r.day)
            days == IF r.day >= start /\ r.last <= stop
                    THEN r.count ELSE Min(r.last, stop) - first + 1
            closing == IF r.day < start THEN opening ELSE opening + Cash(r)
        IN WalkPeriod(rows, Tail(indices), start, stop, closing,
                      interestBase + Max(0, days) * closing)
RECURSIVE CalcPeriod(_, _)
CalcPeriod(rows, d) ==
    LET start == StartOf(d)
        indices == PeriodRows(rows, start, d)
        opening == IF start = 1 THEN 0 ELSE CalcPeriod(rows, start - 1).closing
    IN IF indices = <<>> THEN [closing |-> opening, base |-> (d - start + 1) * opening]
       ELSE WalkPeriod(rows, indices, start, d, opening, 0)
Active(rows, d) == {i \in 1..Len(rows) : rows[i].kind = "A" /\ rows[i].day = d /\ ~rows[i].rev}
AllAccrual(rows, d) == {i \in 1..Len(rows) : rows[i].kind = "A" /\ rows[i].day = d}
RECURSIVE AppendPeriods(_, _, _)
AppendPeriods(source, current, d) ==
    IF d > Today THEN current
    ELSE IF d \notin PeriodEnds THEN AppendPeriods(source, current, d + 1)
    ELSE LET all == AllAccrual(source.rows, d)
             rev == {i \in all : source.rows[i].rev}
             amount == Round(CalcPeriod(source.rows, d).base)
             row == Row("A", d, amount, FALSE, 0, 0)
             added == IF (all = {} \/ Cardinality(all) = Cardinality(rev)) /\ amount # 0
                      THEN [current EXCEPT !.rows = Append(@, row),
                            !.gl = @ \o Original(Len(current.rows) + 1, row)]
                      ELSE current
         IN AppendPeriods(source, added, d + 1)
Job ==
    LET result == IF FreshInJob(book.a.rows) THEN "freshSpan" ELSE "ok"
    IN /\ event' = Evt("job", Today, 0, result, FALSE)
       /\ before' = book
       /\ book' = IF result = "ok"
                   THEN [book EXCEPT !.a = AppendPeriods(book.a, @, book.a.accruedFrom)]
                   ELSE book
       /\ changedSinceJob' = (result # "ok" /\ changedSinceJob)
       /\ jobs' = jobs + 1
       /\ successfulJobs' = successfulJobs + (IF result = "ok" THEN 1 ELSE 0)
       /\ UNCHANGED <<writes, trajectory>>
Advance ==
    /\ step < 5
    /\ step' = step + 1
    /\ UNCHANGED <<profile, mode>>
    /\ \/ /\ writes < 2
          /\ \E d \in 0..(Today + 1) : \E delta \in Amounts(d) :
                 \/ Requested(d, delta, FALSE)
                 \/ /\ d = Cutoff /\ delta = 20
                    /\ Requested(d, delta, TRUE)
       \/ /\ jobs < 3
          /\ Job
Next == Advance \/ (step = 5 /\ UNCHANGED vars)

RowType ==
    [kind : {"D", "W", "A"}, day : Days, amount : 1..500,
     rev : BOOLEAN, last : 0..3, count : 0..3]
LegType ==
    [id : 1..14, day : Days, isAccrual : BOOLEAN, account : GLAccounts,
     amount : -500..500, rev : BOOLEAN]
AccountType(s) ==
    /\ s.rows \in Seq(RowType)
    /\ Len(s.rows) <= 14
    /\ s.gl \in Seq(LegType)
    /\ Len(s.gl) <= 50
    /\ s.balance \in 0..1300
    /\ s.accruedFrom = 1
    /\ \A i \in 1..Len(s.gl) : s.gl[i].id <= Len(s.rows)
TypeOK ==
    /\ profile \in {Daily, Span}
    /\ mode \in Modes
    /\ AccountType(book.a) /\ AccountType(book.b)
    /\ AccountType(before.a) /\ AccountType(before.b)
    /\ trajectory \in Seq([day : Days, delta : -400..500])
    /\ Len(trajectory) <= 4
    /\ event \in [kind : {"initial", "cash", "job"}, date : 0..4, delta : -400..500,
                  result : {"none", "date", "funds", "rollback", "freshSpan", "ok"},
                  dirty : BOOLEAN, injected : BOOLEAN, rerun : BOOLEAN]
    /\ writes \in 0..2 /\ jobs \in 0..3
    /\ successfulJobs \in 0..jobs
    /\ step = writes + jobs
    /\ changedSinceJob \in BOOLEAN

\* Business expectations operate on request observations and original cash inputs.
CashOK == event.kind = "cash" /\ event.result = "ok"
JobTried == event.kind = "job"
JobOK == JobTried /\ event.result = "ok"
OldActive ==
    {i \in 1..Len(before.a.rows) : before.a.rows[i].kind = "A" /\ ~before.a.rows[i].rev}
Due == {i \in OldActive : before.a.rows[i].day >= event.date}
EarlierActive == OldActive \ Due
PriorReversed ==
    {i \in 1..Len(before.a.rows) : before.a.rows[i].kind = "A" /\ before.a.rows[i].rev}
DeltaLegs == SelectSeq(Index(book.a.gl), LAMBDA i : i > Len(before.a.gl))
NewAccrualLegs ==
    SelectSeq(DeltaLegs, LAMBDA i : book.a.gl[i].isAccrual)
CashChangeGL == SelectSeq(DeltaLegs, LAMBDA i : ~book.a.gl[i].isAccrual)

TargetMirrored ==
    \A i \in Due :
      /\ i <= Len(book.a.rows) /\ book.a.rows[i].rev
      /\ \A j \in 1..Len(before.a.gl) :
         LET ori == before.a.gl[j]
         IN (ori.id = i /\ ~ori.rev) =>
              Cardinality({k \in 1..Len(book.a.gl) :
                 /\ k > Len(before.a.gl)
                 /\ book.a.gl[k].id = i
                 /\ book.a.gl[k].account = ori.account
                 /\ book.a.gl[k].amount = -ori.amount
                 /\ book.a.gl[k].rev}) = 1
FullTrigger == CashOK /\ mode = Full /\ Due # {}
LimitedTrigger == CashOK /\ mode = Pivot /\ Due # {}
RelaxedTrigger == CashOK /\ mode = Relaxed /\ Due # {}
NoDateTrigger == CashOK /\ mode = NoPivotDate /\ Due # {}
MultipleDue == FullTrigger /\ Cardinality(Due) > 1
FullImmediate == FullTrigger => TargetMirrored
LimitedImmediate == LimitedTrigger => TargetMirrored
RelaxedImmediate == RelaxedTrigger => TargetMirrored
NoDateImmediate == NoDateTrigger => TargetMirrored
MultipleImmediate == MultipleDue => TargetMirrored
UnreachedFullImmediate == ~FullTrigger
UnreachedLimitedImmediate == ~LimitedTrigger
UnreachedRelaxedImmediate == ~RelaxedTrigger
UnreachedNoDateImmediate == ~NoDateTrigger
UnreachedMultipleImmediate == ~MultipleDue

AuditTrigger == CashOK /\ (EarlierActive # {} \/ Due # {} \/ PriorReversed # {})
AuditAndIsolation ==
    AuditTrigger =>
       /\ book.b = before.b
       /\ Len(book.a.rows) = Len(before.a.rows) + 1
       /\ \A i \in 1..Len(before.a.rows) :
          /\ book.a.rows[i].kind = before.a.rows[i].kind
          /\ book.a.rows[i].day = before.a.rows[i].day
          /\ book.a.rows[i].amount = before.a.rows[i].amount
       /\ \A i \in EarlierActive : ~book.a.rows[i].rev
       /\ \A i \in PriorReversed :
             book.a.rows[i].rev /\ \A k \in 1..Len(NewAccrualLegs) :
                                  book.a.gl[NewAccrualLegs[k]].id # i
UnreachedAudit == ~AuditTrigger

QuietTrigger == CashOK /\ Due = {}
NoExtraReversal == QuietTrigger => NewAccrualLegs = <<>>
UnreachedQuiet == ~QuietTrigger
AnyReverseTrigger == CashOK /\ \E i \in Due : book.a.rows[i].rev
ExactMirror ==
    AnyReverseTrigger =>
       /\ \A k \in 1..Len(NewAccrualLegs) :
            LET leg == book.a.gl[NewAccrualLegs[k]]
            IN /\ leg.id \in Due
               /\ leg.rev
               /\ \E j \in 1..Len(before.a.gl) :
                       /\ before.a.gl[j].id = leg.id
                       /\ before.a.gl[j].account = leg.account
                       /\ before.a.gl[j].amount = -leg.amount
               /\ Cardinality({n \in 1..Len(NewAccrualLegs) :
                          book.a.gl[NewAccrualLegs[n]] = leg}) = 1
       /\ Len(NewAccrualLegs) = 2 * Cardinality({i \in Due : book.a.rows[i].rev})
UnreachedMirror == ~AnyReverseTrigger

ReferenceBalance(d) ==
    Sum([i \in 1..Len(trajectory) |->
                IF trajectory[i].day <= d THEN trajectory[i].delta ELSE 0])
BalanceAndCashGL ==
    CashOK =>
       /\ book.a.balance = ReferenceBalance(Today)
       /\ book.a.balance = before.a.balance + event.delta
       /\ Len(CashChangeGL) = 2
       /\ \E i, j \in 1..Len(book.a.gl) :
             /\ i > Len(before.a.gl) /\ j > Len(before.a.gl)
             /\ book.a.gl[i].account = "cash" /\ book.a.gl[i].amount = event.delta
             /\ book.a.gl[j].account = "control" /\ book.a.gl[j].amount = -event.delta
UnreachedCash == ~CashOK

BelowCutoff == event.kind = "cash" /\ mode \in {Pivot, Relaxed} /\ event.date < Cutoff
AtCutoff ==
    event.kind = "cash" /\ mode \in {Pivot, Relaxed} /\ event.date = Cutoff
    /\ event.delta = 20 /\ ~event.injected
AllowsCutoff == AtCutoff => event.result = "ok"
RejectsBeforeCutoff == BelowCutoff => event.result = "date" /\ book = before
UnreachedAtCutoff == ~AtCutoff
UnreachedBelowCutoff == ~BelowCutoff
FailedCash == event.kind = "cash" /\ event.result # "ok"
CashRollback == FailedCash => book = before
UnreachedCashRollback == ~FailedCash
LateFault == event.kind = "cash" /\ event.injected
LateAtomicity == LateFault => event.result = "rollback" /\ book = before
UnreachedLate == ~LateFault

BeforeTrajectory ==
    IF CashOK THEN SubSeq(trajectory, 1, Len(trajectory) - 1) ELSE trajectory
Candidate ==
    Append(BeforeTrajectory, [day |-> event.date, delta |-> event.delta])
PrefixBalance(hist, i) ==
    Sum([j \in 1..Len(hist) |->
          IF hist[j].day < hist[i].day \/ (hist[j].day = hist[i].day /\ j <= i)
          THEN hist[j].delta ELSE 0])
IndependentFunds ==
    event.delta >= 0 \/ (\A i \in 1..Len(Candidate) : PrefixBalance(Candidate, i) >= 0)
OrdinarilyValid ==
    /\ event.kind = "cash" /\ ~event.injected /\ event.date \in 1..Today
    /\ (CASE mode = Pivot -> event.date >= 2
          [] OTHER -> TRUE)
LegitimateCash == OrdinarilyValid /\ IndependentFunds
ExpectedSuccess == LegitimateCash => CashOK
UnreachedSuccess == ~LegitimateCash
Insufficient == OrdinarilyValid /\ ~IndependentFunds
RejectsInsufficient == Insufficient => event.result = "funds" /\ book = before
UnreachedInsufficient == ~Insufficient

ReferenceBase(d) ==
    IF profile = Daily THEN ReferenceBalance(d)
    ELSE Sum([day \in 1..d |-> ReferenceBalance(day)])
ReferenceAccrual(d) == (ReferenceBase(d) + 250) \div 500
AccrualAmount(d) ==
    Sum([i \in 1..Len(book.a.rows) |-> IF i \in Active(book.a.rows, d)
                                     THEN book.a.rows[i].amount ELSE 0])
LegTotal(d, accounts) ==
    Sum([i \in 1..Len(book.a.gl) |->
           LET l == book.a.gl[i]
           IN IF l.isAccrual /\ l.day = d /\ l.account \in accounts THEN l.amount ELSE 0])
ExpectedNet(d) ==
    /\ AccrualAmount(d) = ReferenceAccrual(d)
    /\ LegTotal(d, DebitAccounts) = ReferenceAccrual(d)
    /\ LegTotal(d, CreditAccounts) = -ReferenceAccrual(d)
DirtyJob == JobTried /\ event.dirty
JobCompletes == DirtyJob => JobOK
UnreachedDirtyJob == ~DirtyJob
JobFailure == JobTried /\ ~JobOK
FailedJobAtomicity == JobFailure => book = before
UnreachedJobFailure == ~JobFailure
JobAmounts == JobOK => \A d \in PeriodEnds : ExpectedNet(d)
UnreachedJobAmounts == ~JobOK

ReplacedDates ==
    {d \in PeriodEnds : AllAccrual(before.a.rows, d) # {} /\
                          Active(before.a.rows, d) = {} /\ ReferenceAccrual(d) > 0}
ReplacementTrigger == JobOK /\ ReplacedDates # {}
MakesReplacement ==
    ReplacementTrigger => \A d \in ReplacedDates :
        /\ Cardinality(Active(book.a.rows, d)) = 1
        /\ (\A i \in Active(book.a.rows, d) : i > Len(before.a.rows))
        /\ ExpectedNet(d)
UnreachedReplacement == ~ReplacementTrigger
UnequalReplacement ==
    JobOK /\ \E d \in ReplacedDates : \A i \in AllAccrual(before.a.rows, d) :
                      before.a.rows[i].amount # ReferenceAccrual(d)
AdoptsChangedAmount == UnequalReplacement => MakesReplacement
UnreachedUnequalReplacement == ~UnequalReplacement

ZeroCloseTrigger ==
    JobOK /\ profile = Span /\ ReferenceBalance(Today) = 0 /\ ReferenceAccrual(Today) > 0
RecognizesEarlierInterest ==
    ZeroCloseTrigger => Cardinality(Active(book.a.rows, Today)) = 1 /\ ExpectedNet(Today)
UnreachedZeroClose == ~ZeroCloseTrigger

ZeroDates == {d \in PeriodEnds : ReferenceAccrual(d) = 0 /\ AllAccrual(before.a.rows, d) # {}}
ZeroTrigger == JobOK /\ ZeroDates # {}
ZeroNet ==
    ZeroTrigger => \A d \in ZeroDates : Active(book.a.rows, d) = {} /\ ExpectedNet(d)
UnreachedZeroNet == ~ZeroTrigger

Unicity == \A d \in Days : Cardinality(Active(book.a.rows, d)) <= 1
AcceptedWrites == Len(trajectory) - Len(SeedTrajectory)
UnreachedUnicity == ~(JobTried /\ jobs >= 2 /\ AcceptedWrites = 2)
RepeatedJob == JobTried /\ event.rerun

RepeatedJobCompletes == RepeatedJob => JobOK
UnreachedRepeat == ~RepeatedJob
CumulativeTrigger == JobOK /\ successfulJobs >= 2 /\ AcceptedWrites = 2
CumulativeNet ==
    CumulativeTrigger =>
       /\ Sum([d \in 1..Today |-> IF d \in PeriodEnds THEN AccrualAmount(d) ELSE 0]) =
          Sum([d \in 1..Today |-> IF d \in PeriodEnds THEN ReferenceAccrual(d) ELSE 0])
       /\ \A d \in PeriodEnds : ExpectedNet(d)
UnreachedCumulative == ~CumulativeTrigger

=============================================================================
