---- MODULE Model ----
EXTENDS Integers, FiniteSets, Sequences

VARIABLES scenario, closed, db, last, step
Vars == <<scenario, closed, db, last, step>>
Days == 1..5
Modes == {"full", "monthly", "pivot", "relaxed", "noPosting"}
Limited == scenario \in {"pivot", "relaxed", "noPosting"}
Monthly == scenario = "monthly"
LastPaid == IF scenario \in {"pivot", "relaxed"} THEN 3 ELSE 0
DaysAllowed == IF scenario = "relaxed" THEN 1 ELSE 0
Cutoff == IF LastPaid = 0 THEN 1 ELSE LastPaid - DaysAllowed
SeedTill == IF Monthly THEN 5 ELSE 4
MaxSteps == 5

RECURSIVE Total(_, _)
Total(xs, i) == IF i = 0 THEN 0 ELSE xs[i] + Total(xs, i - 1)
AddUp(xs) == Total(xs, Len(xs))
Rounded(cents) == (cents + 50) \div 100
Flow(d, amount) == [day |-> d, cents |-> amount]
SeedCash == IF LastPaid > 0 THEN <<Flow(3, 200)>> ELSE <<Flow(1, 200)>>
DailyInput(xs, day) == AddUp([i \in 1..Len(xs) |-> IF xs[i].day = day THEN xs[i].cents ELSE 0])

RECURSIVE Running(_, _)
Running(xs, d) == IF d = 0 THEN 0 ELSE Running(xs, d - 1) + DailyInput(xs, d)
Origin(xs, d) == AddUp([i \in 1..Len(xs) |-> IF xs[i].day <= d THEN xs[i].cents ELSE 0])
Ends(till) == IF Monthly THEN {till} ELSE 1..till
AccruedFrom == 1
Earned(xs, d) ==
    IF Monthly THEN Rounded(AddUp([i \in AccruedFrom..d |-> Running(xs, i)]))
    ELSE Rounded(Running(xs, d))
RuleEarned(xs, d) ==
    IF Monthly
    THEN Rounded(AddUp([i \in 1..d |-> Origin(xs, i)]))
    ELSE Rounded(Origin(xs, d))

Accrual(account, d, gen, value) ==
    [account |-> account, day |-> d, generation |-> gen, value |-> value]
Keys(rs) == {<<r.account, r.day, r.generation>> : r \in rs}
Key(r) == <<r.account, r.day, r.generation>>
Main(rs) == {r \in rs : r.account = 1}
Open(s) == {r \in s.accrual : Key(r) \notin s.reversed}
On(s, d) == {r \in Main(s.accrual) : r.day = d}
Affected(s, d) == {r \in Main(Open(s)) : r.day >= d}
Prior(s, d) == {r \in Main(Open(s)) : r.day < d}
Legs(rs, mapping, t) ==
    {[key |-> Key(r), debit |-> mapping, credit |-> mapping + 2,
      value |-> r.value, stamp |-> t, mirror |-> FALSE] : r \in rs}
Booked(s, r) == {j \in s.entries : j.key = Key(r) /\ ~j.mirror}
Mirrors(s, r) == {j \in s.entries : j.key = Key(r) /\ j.mirror}
ReverseEntries(js, ks, n) ==
    {[key |-> j.key, debit |-> j.credit, credit |-> j.debit,
      value |-> j.value, stamp |-> n, mirror |-> TRUE] : j \in {e \in js : e.key \in ks}}
SeedRows ==
    {Accrual(1, d, 0, Earned(SeedCash, d)) :
         d \in {p \in Ends(SeedTill) : Earned(SeedCash, p) > 0}}
    \cup {Accrual(2, d, 0, Earned(<<Flow(1, 100)>>, d)) : d \in Ends(SeedTill)}
SeedState ==
    [flows |-> SeedCash, balance |-> Running(SeedCash, 5), customerGL |-> SeedCash,
     accrual |-> SeedRows, reversed |-> {}, entries |-> Legs(SeedRows, 1, 0),
     mapping |-> 1, writes |-> 0, cashTimes |-> <<>>, jobs |-> {}]
Event(k, d, x, s) == [kind |-> k, day |-> d, amount |-> x, before |-> s]
Init ==
    /\ scenario \in Modes
    /\ closed \in (IF scenario = "full" THEN {0, 2} ELSE {0})
    /\ db = SeedState
    /\ last = Event("init", 0, 0, db)
    /\ step = 0

Loaded(s) ==
    IF Limited /\ LastPaid # 0
    THEN {r \in Main(s.accrual) : r.day >= Cutoff}
    ELSE Main(s.accrual)
CashAfter(s, d, x) == Append(s.flows, Flow(d, x))
SnapshotReversed(s) == Keys(Loaded(s)) \cap s.reversed
Marked(s, d) ==
    IF Limited THEN s.reversed ELSE s.reversed \cup Keys({r \in Loaded(s) : r.day >= d})
NewReversed(s, d) == (Marked(s, d) \cap Keys(Loaded(s))) \ SnapshotReversed(s)
Amounts(d) ==
    IF LastPaid > 0 /\ d < LastPaid THEN {-1, 1}
    ELSE IF Monthly THEN {-300, -200, -100, 100} ELSE {-300, -100, 100}
CashResult(s, d, x) ==
    IF Limited /\ LastPaid # 0 /\ d < Cutoff THEN "pivotRejected"
    ELSE IF x < 0 /\ (\E k \in d..5 : Running(CashAfter(s, d, x), k) < 0)
         THEN "fundsRejected"
    ELSE IF d <= closed \/ (\E k \in NewReversed(s, d) : k[2] <= closed)
         THEN "ledgerRejected"
    ELSE "success"
CashState(s, d, x, n) ==
    [s EXCEPT !.flows = CashAfter(s, d, x), !.balance = Running(CashAfter(s, d, x), 5),
       !.customerGL = Append(@, Flow(d, x)), !.reversed = Marked(s, d),
       !.entries = @ \cup ReverseEntries(s.entries, NewReversed(s, d), n),
       !.writes = @ + 1, !.cashTimes = Append(@, n)]
Cash(d, x) ==
    /\ db.writes < 2
    /\ LET outcome == CashResult(db, d, x) IN
        /\ last' = Event(outcome, d, x, db)
        /\ db' = IF outcome = "success" THEN CashState(db, d, x, step + 1) ELSE db

JobRows(s, n) ==
    {Accrual(1, d, n, Earned(s.flows, d)) :
      d \in {p \in Ends(5) : Cardinality(On(s, p)) = Cardinality({r \in On(s, p) : Key(r) \in s.reversed})
                            /\ Earned(s.flows, p) > 0}}
Job ==
    /\ last' = Event("job", 5, 0, db)
    /\ LET rows == JobRows(db, step + 1) IN
        db' = [db EXCEPT !.accrual = @ \cup rows, !.entries = @ \cup Legs(rows, db.mapping, step + 1),
          !.jobs = @ \cup {step + 1}]
MappingChange ==
    /\ db.mapping = 1
    /\ db' = [db EXCEPT !.mapping = 2]
    /\ last' = Event("mapping", 0, 0, db)
Next ==
    \/ /\ step < MaxSteps
       /\ step' = step + 1
       /\ UNCHANGED <<scenario, closed>>
       /\ (Job \/ MappingChange \/ (\E d \in Days : \E x \in Amounts(d) : Cash(d, x)))
    \/ /\ step = MaxSteps
       /\ UNCHANGED Vars

FlowType == [day : Days, cents : -300..200]
RowType == [account : 1..2, day : Days, generation : 0..MaxSteps, value : 1..30]
GLType == [key : (1..2) \X Days \X (0..MaxSteps), debit : 1..4,
           credit : 1..4, value : 1..30, stamp : 0..MaxSteps, mirror : BOOLEAN]
Typed(s) ==
    /\ Len(s.flows) \in 1..4
    /\ \A i \in 1..Len(s.flows) : s.flows[i] \in FlowType
    /\ Len(s.customerGL) \in 1..4
    /\ \A i \in 1..Len(s.customerGL) : s.customerGL[i] \in FlowType
    /\ s.balance \in 0..401
    /\ s.accrual \subseteq RowType
    /\ s.reversed \subseteq Keys(s.accrual)
    /\ s.entries \subseteq GLType
    /\ s.mapping \in 1..2
    /\ s.writes \in 0..2
    /\ Len(s.cashTimes) = s.writes
    /\ s.jobs \subseteq 1..MaxSteps
TypeOK ==
    /\ scenario \in Modes
    /\ closed \in {0, 2}
    /\ step \in 0..MaxSteps
    /\ Typed(db)
    /\ Typed(last.before)
    /\ last.kind \in {"init", "success", "pivotRejected", "fundsRejected", "ledgerRejected", "job", "mapping"}
    /\ last.day \in 0..5
    /\ last.amount \in -300..100

Success == last.kind = "success"
JobDone == last.kind = "job"
Before == last.before
Due == Affected(Before, last.day)
Previous == Prior(Before, last.day)
Preserved(rs) == \A r \in rs : r \in Open(db) /\ Booked(db, r) = Booked(Before, r)
Retired(rs) == \A r \in rs : r \in db.accrual /\ Key(r) \in db.reversed
FullDeposit == Success /\ ~Limited /\ last.amount > 0 /\ Due # {}
FullWithdrawal == Success /\ ~Limited /\ last.amount < 0 /\ Due # {}
LimitedDeposit == Success /\ Limited /\ last.amount > 0 /\ Due # {}
LimitedWithdrawal == Success /\ Limited /\ last.amount < 0 /\ Due # {}

FullDepositOK == FullDeposit => Retired(Due)
FullDepositUnreached == ~FullDeposit
FullWithdrawalOK == FullWithdrawal => Retired(Due)
FullWithdrawalUnreached == ~FullWithdrawal
LimitedDepositOK == LimitedDeposit => Retired(Due)
LimitedDepositUnreached == ~LimitedDeposit
LimitedWithdrawalOK == LimitedWithdrawal => Retired(Due)
LimitedWithdrawalUnreached == ~LimitedWithdrawal

EarlierTrigger == Success /\ Previous # {}
EarlierOK == EarlierTrigger => Preserved(Previous)
EarlierUnreached == ~EarlierTrigger
PeerTrigger == Success /\ Open(Before) \ Main(Open(Before)) # {}
PeerOK == PeerTrigger =>
    /\ Preserved(Open(Before) \ Main(Open(Before)))
    /\ {j \in db.entries : j.key[1] = 2} = {j \in Before.entries : j.key[1] = 2}
PeerUnreached == ~PeerTrigger

NoDue == Success /\ Due = {}
NoDueOK == NoDue => db.entries = Before.entries /\ db.reversed = Before.reversed
NoDueUnreached == ~NoDue
Already == Success /\ (\E r \in Main(Before.accrual) : r.day >= last.day /\ Key(r) \in Before.reversed)
AlreadyOK == Already => \A r \in Before.accrual :
    Key(r) \in Before.reversed => Mirrors(db, r) = Mirrors(Before, r)
AlreadyUnreached == ~Already

MirrorTrigger == Success /\ ~Limited /\ Due # {}
Mirrored(r) ==
    /\ Cardinality(Booked(Before, r)) = 1
    /\ Cardinality(Mirrors(db, r)) = 1
    /\ \A j \in Booked(Before, r) : \A m \in Mirrors(db, r) :
        m.value = j.value /\ m.debit = j.credit /\ m.credit = j.debit
MirrorOK == MirrorTrigger => \A r \in Due : Mirrored(r)
MirrorUnreached == ~MirrorTrigger
MovedTrigger == Success /\ ~Limited /\ (\E r \in Due : \E j \in Booked(Before, r) : j.debit # Before.mapping)
MovedOK == MovedTrigger => \A r \in Due :
    (\E j \in Booked(Before, r) : j.debit # Before.mapping) => Mirrored(r)
MovedUnreached == ~MovedTrigger

BalanceOK == Success =>
    /\ db.balance = Before.balance + last.amount
    /\ db.balance = Origin(db.flows, 5)
    /\ db.customerGL = Append(Before.customerGL, Flow(last.day, last.amount))
BalanceUnreached == ~Success

WriteAttempt == last.kind \in {"success", "pivotRejected", "fundsRejected", "ledgerRejected"}
EarlyPivot == WriteAttempt /\ Limited /\ LastPaid > 0 /\ last.day < LastPaid - DaysAllowed
EarlyPivotOK == EarlyPivot => last.kind = "pivotRejected" /\ db = Before
EarlyPivotUnreached == ~EarlyPivot
AtCutoff(grace) ==
    /\ WriteAttempt /\ Limited /\ LastPaid > 0 /\ DaysAllowed = grace
    /\ last.day = LastPaid - grace /\ last.amount > 0
UnrelaxedOK == AtCutoff(0) => Success
UnrelaxedUnreached == ~AtCutoff(0)
RelaxedOK == AtCutoff(1) => Success
RelaxedUnreached == ~AtCutoff(1)
FundsTrigger == WriteAttempt /\ last.amount < 0 /\ last.day >= Cutoff
                /\ (\E d \in last.day..5 : Origin(Before.flows, d) + last.amount < 0)
FundsOK == FundsTrigger => last.kind = "fundsRejected" /\ db = Before
FundsUnreached == ~FundsTrigger
ClosureTrigger == WriteAttempt /\ ~Limited /\ last.day <= closed /\ last.amount > 0
ClosureOK == ClosureTrigger => last.kind = "ledgerRejected" /\ db = Before
ClosureUnreached == ~ClosureTrigger

LiveOn(s, d) == {r \in Main(Open(s)) : r.day = d}
GLOn(s, d) == {e \in s.entries : e.key[1] = 1 /\ e.key[2] = d}
RECURSIVE SumRows(_), Net(_, _)
SumRows(items) ==
    IF items = {} THEN 0
    ELSE LET item == CHOOSE v \in items : TRUE IN item.value + SumRows(items \ {item})
Net(items, gl) ==
    IF items = {} THEN 0
    ELSE LET j == CHOOSE v \in items : TRUE IN
        (IF j.debit = gl THEN j.value ELSE 0) - (IF j.credit = gl THEN j.value ELSE 0)
        + Net(items \ {j}, gl)
NetFor(s, d, gl) == Net(GLOn(s, d), gl)
Netted(s, d, expected) ==
    /\ SumRows(LiveOn(s, d)) = expected
    /\ NetFor(s, d, 1) + NetFor(s, d, 2) = expected
    /\ NetFor(s, d, 3) + NetFor(s, d, 4) = -expected
    /\ NetFor(s, d, 1) + NetFor(s, d, 3) = 0
    /\ NetFor(s, d, 2) + NetFor(s, d, 4) = 0

WasRetired(d) == \E r \in On(Before, d) : Key(r) \in Before.reversed
ReplacementDates == {d \in Ends(5) : WasRetired(d)
    /\ LiveOn(Before, d) = {} /\ RuleEarned(db.flows, d) > 0}
ReplacementOK == (JobDone /\ ReplacementDates # {}) =>
    \A d \in ReplacementDates : Cardinality(LiveOn(db, d)) = 1 /\ Netted(db, d, RuleEarned(db.flows, d))
ReplacementUnreached == ~(JobDone /\ ReplacementDates # {})
ZeroClose == JobDone /\ Monthly /\ db.writes > 0 /\ Origin(db.flows, 5) = 0 /\ RuleEarned(db.flows, 5) > 0
ZeroCloseOK == ZeroClose => Netted(db, 5, RuleEarned(db.flows, 5))
ZeroCloseUnreached == ~ZeroClose
ZeroDates == {d \in Ends(5) : On(Before, d) # {} /\ RuleEarned(db.flows, d) = 0}
ZeroOK == (JobDone /\ ZeroDates # {}) => \A d \in ZeroDates : Netted(db, d, 0) /\ LiveOn(db, d) = {}
ZeroUnreached == ~(JobDone /\ ZeroDates # {})

UniqueOK == JobDone => \A d \in Days : Cardinality(LiveOn(db, d)) <= 1
UniqueUnreached == ~JobDone
DailyRecompute == JobDone /\ ~Monthly /\ db.writes > 0
FullDailyOK == DailyRecompute /\ ~Limited => \A d \in Ends(5) : Netted(db, d, RuleEarned(db.flows, d))
FullDailyUnreached == ~(DailyRecompute /\ ~Limited)
LimitedDailyOK == DailyRecompute /\ Limited => \A d \in Ends(5) : Netted(db, d, RuleEarned(db.flows, d))
LimitedDailyUnreached == ~(DailyRecompute /\ Limited)
Repeat ==
    /\ JobDone /\ db.writes = 2
    /\ \E j \in Before.jobs : db.cashTimes[1] < j /\ j < db.cashTimes[2]
    /\ \E j \in Before.jobs : db.cashTimes[2] < j
RepeatOK == Repeat => \A d \in Ends(5) :
    Cardinality(LiveOn(db, d)) <= 1 /\ Netted(db, d, RuleEarned(db.flows, d))
RepeatUnreached == ~Repeat

====
