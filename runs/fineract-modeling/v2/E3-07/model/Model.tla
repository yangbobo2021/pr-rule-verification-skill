------------------------------ MODULE Model ------------------------------
EXTENDS Integers, Sequences, FiniteSets

VARIABLES scenario, pc, clock, settings, ledger, observation
vars == <<scenario, pc, clock, settings, ledger, observation>>

Accounts == 1..2
Days == 1..4
EmptyAccount == [rows |-> <<>>, balance |-> 0, till |-> 0]
InitialSettings == [restricted |-> FALSE, relax |-> FALSE, n |-> 1,
                    closure |-> 0, remap |-> FALSE, globalLimit |-> FALSE,
                    receivable |-> TRUE]
EmptyEvent == [kind |-> "none", account |-> 1, day |-> 0, amount |-> 0]
E(k,a,d,x) == [kind |-> k, account |-> a, day |-> d, amount |-> x]
Tx(d,x) == E("cash",1,d,x)
Job(a) == E("job",a,0,0)
Tick(d) == E("clock",1,d,0)
Config(restricted,relax) == E("mode",1,restricted,relax)
Dep == Tx(1,100000)
History == <<Dep,Job(1)>>
PivotHistory == <<Dep,Job(1),Tick(2),Tx(2,10000),Job(1),
                   Tick(3),E("post",1,3,0),Tx(3,100000),Job(1)>>
OneDaySecond == <<E("cash",2,1,100000),Job(2)>>
Repeat == <<"fullRebuilt","fullDelayed">>
Restricted == {"noPivotDeposit","noPivotWithdrawal","softEqualDeposit",
               "softEqualWithdrawal","softBefore","softAfter","softMissingOpening","hardEqualDeposit",
               "hardEqualWithdrawal","hardBefore"}
Average == {"averageZeroClose","averageStaleSpan","averageOverlap","averageZeroAmount"}
Scenarios == Restricted \cup Average \cup
  {"fullRebuilt","fullDelayed","fullWithdraw","rangeWithdraw","rangeDeposit",
   "laterDate","insufficient","closed","globallyLimited","future",
   "negative","noMapping","enumMismatch","boundedDeposit","closedJob","closedAfterMirror"}

Script(s) ==
 CASE s = "fullRebuilt" -> History \o OneDaySecond \o
        <<E("remap",1,0,0),Tx(1,50000),Job(1),Tx(1,-25000),Job(1),Job(1)>>
 [] s = "fullDelayed" -> History \o <<Tx(1,50000),Tx(1,-25000),Job(1),Job(1)>>
 [] s = "fullWithdraw" -> History \o <<Tx(1,-100000),Job(1),Job(1)>>
 [] s \in {"rangeWithdraw","rangeDeposit"} -> History \o OneDaySecond \o
        <<Tick(2),Tx(2,10000),Job(1),Tick(3),Tx(3,10000),Job(1),
          Tx(2,IF s = "rangeWithdraw" THEN -25000 ELSE 50000),Job(1),Job(1)>>
 [] s = "laterDate" -> History \o <<Tick(2),Tx(2,50000),Job(1)>>
 [] s = "insufficient" -> History \o <<Tx(1,-101000)>>
 [] s = "closed" -> History \o <<E("close",1,1,0),Tx(1,50000),Tx(1,-25000)>>
 [] s = "closedAfterMirror" -> History \o <<Tx(1,-100000),Tick(2),Tx(2,100000),Job(1),
                                            E("close",1,1,0),Tx(1,50000)>>
 [] s = "closedJob" -> History \o <<Tick(2),E("close",1,2,0),Job(1)>>
 [] s = "globallyLimited" -> History \o <<Tick(2),E("global",1,0,0),Tx(1,50000)>>
 [] s = "future" -> History \o <<Tx(2,-25000)>>
 [] s = "negative" -> <<Tx(1,-50000),Job(1),Tx(1,100000),Job(1),Job(1)>>
 [] s = "noMapping" -> <<Tx(1,-50000),Job(1),E("removeMapping",1,0,0),Tx(1,100000),Job(1)>>
 [] s = "enumMismatch" -> <<Dep,Job(1)>>
 [] s = "boundedDeposit" -> History \o <<Tick(2),Tx(1,50000),Job(1)>>
 [] s = "averageZeroClose" -> <<Tick(2),Dep,Job(1),Tx(2,-100000),Job(1),Job(1)>>
 [] s = "averageStaleSpan" -> <<Tick(2),Dep,Job(1),Tx(2,50000),Tick(3),Job(1)>>
 [] s = "averageOverlap" -> History \o <<Tick(2),Tx(2,-100000),Job(1),Job(1)>>
 [] s = "averageZeroAmount" -> <<Tick(2),Dep,Job(1),Tx(1,-100000),Job(1)>>
 [] s = "noPivotDeposit" -> History \o <<Config(1,1),Tx(1,50000),Job(1)>>
 [] s = "noPivotWithdrawal" -> History \o <<Config(1,0),Tx(1,-25000),Job(1)>>
 [] s = "softEqualDeposit" -> PivotHistory \o <<Config(1,1),Tx(2,50000),Job(1)>>
 [] s = "softEqualWithdrawal" -> PivotHistory \o <<Config(1,1),Tx(2,-25000),Job(1)>>
 [] s = "softBefore" -> PivotHistory \o <<Config(1,1),Tx(1,50000),Tx(1,-25000)>>
 [] s = "softMissingOpening" -> <<Tick(2),Tx(2,100000),Job(1),Tick(3),E("post",1,3,0),
                                    Tx(3,100000),Job(1),Config(1,1),Tx(2,50000),Job(1)>>
 [] s = "softAfter" -> PivotHistory \o <<Config(1,1),Tx(3,50000),Job(1)>>
 [] s = "hardEqualDeposit" -> PivotHistory \o <<Config(1,0),Tx(3,50000),Job(1)>>
 [] s = "hardEqualWithdrawal" -> PivotHistory \o <<Config(1,0),Tx(3,-25000),Job(1)>>
 [] s = "hardBefore" -> PivotHistory \o <<Config(1,0),Tx(2,50000),Tx(2,-25000)>>
 [] OTHER -> <<>>

Abs(x) == IF x < 0 THEN -x ELSE x
RealCash(r) == r.kind = "cash"
Accrued(r) == r.kind = "accrual"
Posted(r) == r.kind = "posting"
BalanceDelta(r) == IF r.reversed \/ Accrued(r) THEN 0 ELSE r.amount
Ids(rows) == 1..Len(rows)
AccountState(a) == ledger[a]
Active(rows) == {i \in Ids(rows) : ~rows[i].reversed}
AccrualIds(rows) == {i \in Ids(rows) : Accrued(rows[i])}
ActiveAccrual(rows) == Active(rows) \cap AccrualIds(rows)
Between(x,l,h) == l <= x /\ x <= h
Min(x,y) == IF x <= y THEN x ELSE y
Max(x,y) == IF x >= y THEN x ELSE y
RECURSIVE Sum(_,_)
Sum(index,values) ==
 IF index = {} THEN 0 ELSE
  LET i == CHOOSE j \in index : TRUE
  IN values[i] + Sum(index \ {i}, values)

Pair(dr,cr,m) ==
 IF m = 0 THEN <<>> ELSE <<[gl |-> dr, debit |-> m], [gl |-> cr, debit |-> -m]>>
Mirror(entries) == [j \in Ids(entries) |-> [entries[j] EXCEPT !.debit = -@]]
Booking(kind,m,remapped) ==
 CASE kind = "cash" /\ m > 0 -> Pair(1,2,m)
 [] kind = "cash" -> Pair(2,1,-m)
 [] kind = "posting" -> Pair(3,2,m)
 [] m > 0 -> IF remapped THEN Pair(15,16,m) ELSE Pair(11,12,m)
 [] OTHER -> IF remapped THEN Pair(17,18,-m) ELSE Pair(13,14,-m)

Row(k,d,m,remapped,running) ==
 [kind |-> k, day |-> d, amount |-> m, reversed |-> FALSE,
  finish |-> 0, days |-> 0, run |-> running, journal |-> Booking(k,m,remapped)]

Before(rows,i,j) ==
 rows[i].day < rows[j].day \/ (rows[i].day = rows[j].day /\ i < j)
RECURSIVE Ordered(_,_)
Ordered(rows,indices) ==
 IF indices = {} THEN <<>> ELSE
   LET i == CHOOSE n \in indices : \A m \in indices \ {n} : Before(rows,n,m)
   IN <<i>> \o Ordered(rows,indices \ {i})

RECURSIVE Recalculate(_,_ ,_,_)
Recalculate(rows,ordered,opening,today) ==
 IF ordered = <<>> THEN rows ELSE
  LET i == Head(ordered)
      r == rows[i]
      rest == Tail(ordered)
      balance == opening + BalanceDelta(r)
      later == SelectSeq(rest,LAMBDA j: ~rows[j].reversed /\ ~Posted(rows[j]))
      stop == IF later = <<>> THEN today ELSE rows[Head(later)].day - 1
      updated == IF r.reversed THEN [r EXCEPT !.finish=0, !.days=0, !.run=0]
                 ELSE IF Posted(r) THEN [r EXCEPT !.run=balance]
                 ELSE [r EXCEPT !.finish=Max(r.day,stop), !.days=stop-r.day+1, !.run=balance]
  IN Recalculate([rows EXCEPT ![i]=updated],rest,balance,today)

RECURSIVE PostingDate(_,_)
PostingDate(rows,indices) ==
 IF indices = {} THEN 0 ELSE
  LET i == CHOOSE j \in indices : TRUE
      d == IF ~rows[i].reversed /\ Posted(rows[i]) THEN rows[i].day ELSE 0
  IN Max(d,PostingDate(rows,indices \ {i}))

FullPosting(rows) == PostingDate(rows,Ids(rows))
Cutoff(rows,cfg) ==
 LET p == FullPosting(rows)
 IN IF cfg.restricted /\ p # 0 THEN p - (IF cfg.relax THEN cfg.n ELSE 0) ELSE 0
Scope(rows,cutoff) == {i \in Ids(rows) : rows[i].day >= cutoff}
RECURSIVE LastId(_)
LastId(ids) ==
 IF ids = {} THEN 0 ELSE
 LET i == CHOOSE j \in ids : TRUE
 IN Max(i,LastId(ids \ {i}))
PivotOpening(rows,c,cfg) ==
 LET possible == {i \in Active(rows) : rows[i].day = c-1}
     last == LastId(possible)
 IN IF cfg.restricted /\ cfg.relax /\ c > 0 /\ last > 0 THEN rows[last].run ELSE 0

ReverseRows(rows,ids) ==
 [i \in Ids(rows) |-> IF i \in ids THEN [rows[i] EXCEPT !.reversed=TRUE] ELSE rows[i]]
ChangedRows(before,after) ==
 {i \in Ids(after) : IF i > Len(before) THEN TRUE ELSE ~before[i].reversed /\ after[i].reversed}
MirrorChanged(before,after,changed) ==
 [i \in Ids(after) |-> IF i \in changed /\ i <= Len(before)
                        THEN [after[i] EXCEPT !.journal=@ \o Mirror(before[i].journal)]
                        ELSE after[i]]
OpenLedger(rows,ids,cfg) == \A i \in ids : rows[i].day > cfg.closure

Rounded(x) == IF x >= 0 THEN (x+500) \div 1000 ELSE -((500-x) \div 1000)
PerSegment(r,l,h) ==
 r.finish > 0 /\
 ((Between(r.day,l,h) /\ Between(r.finish,l,h)) \/
  Between(l,r.day,r.finish) \/ Between(h,r.day,r.finish))
AddWithdrawal(r,opening,overdraft) ==
 IF opening > 0 \/ overdraft THEN opening + r.amount ELSE r.run

RECURSIVE Consume(_,_ ,_,_,_,_)
Consume(rows,ordered,l,h,opening,overdraft) ==
 IF ordered = <<>> THEN [closing |-> opening, weighted |-> 0] ELSE
  LET r == rows[Head(ordered)]
      fits == Between(r.day,l,h) /\ Between(r.finish,l,h)
      next == IF ~RealCash(r) THEN opening
              ELSE IF fits /\ r.amount > 0 THEN opening + r.amount
              ELSE IF (fits \/ l <= r.day) /\ r.amount < 0 THEN AddWithdrawal(r,opening,overdraft)
              ELSE opening
      duration == IF fits THEN r.days ELSE Min(r.finish,h)-Max(r.day,l)+1
      rest == Consume(rows,Tail(ordered),l,h,next,overdraft)
  IN [closing |-> rest.closing, weighted |-> next * duration + rest.weighted]

Period(rows,l,h,opening,overdraft) ==
 LET relevant == {i \in Active(rows): ~Posted(rows[i]) /\ PerSegment(rows[i],l,h)}
 IN IF relevant = {} THEN [closing |-> opening, weighted |-> opening*(h-l+1)]
    ELSE Consume(rows,Ordered(rows,relevant),l,h,opening,overdraft)

Overdraft(s) == s \in {"negative","noMapping"}
RECURSIVE Intervals(_,_ ,_,_,_,_)
Intervals(rows,l,h,opening,s,daily) ==
 IF l > h THEN <<>> ELSE
  LET stop == IF daily THEN l ELSE h
      actual == Period(rows,l,stop,opening,Overdraft(s))
      interest == IF s = "enumMismatch" THEN 0 ELSE Rounded(actual.weighted)
  IN <<[day |-> stop, amount |-> interest, closing |-> actual.closing]>>
     \o Intervals(rows,stop+1,h,actual.closing,s,daily)

RECURSIVE AppendAccruals(_,_ ,_,_)
AppendAccruals(before,after,periods,cfg) ==
 IF periods = <<>> THEN after ELSE
 LET p == Head(periods)
     all == {i \in AccrualIds(before) : before[i].day=p.day}
     reversed == all \ Active(before)
     writes == p.amount # 0 /\ (all={} \/ (reversed # {} /\ Cardinality(all)=Cardinality(reversed)))
     updated == IF writes THEN Append(after,Row("accrual",p.day,p.amount,cfg.remap,p.closing)) ELSE after
 IN AppendAccruals(before,updated,Tail(periods),cfg)

Result(state,outcome) == [state |-> state, outcome |-> outcome]
JobResult(a,s,cfg,today) ==
 IF (Overdraft(s) /\ ~cfg.receivable) \/ a.till > today THEN Result(a,"skipped") ELSE
 LET from == IF a.till=0 THEN 1 ELSE a.till
     periods == Intervals(a.rows,from,today,0,s,s \notin Average)
     new == AppendAccruals(a.rows,a.rows,periods,cfg)
     ids == ChangedRows(a.rows,new)
 IN IF OpenLedger(new,ids,cfg)
    THEN Result([a EXCEPT !.rows=new, !.till=from],"ok")
    ELSE Result(a,"closed")

PostingResultRows(rows,from,p,opening,cfg) ==
 LET interest == Rounded(Period(rows,from,p-1,opening,FALSE).weighted)
     prev == {i \in Active(rows): Posted(rows[i]) /\ rows[i].day=p}
     unchanged == \E i \in prev: rows[i].amount=interest
 IN IF unchanged THEN rows ELSE Append(ReverseRows(rows,prev),Row("posting",p,interest,cfg.remap,0))

Post(a,e,cfg,today) ==
 LET fresh == Recalculate(a.rows,Ordered(a.rows,Ids(a.rows)),0,today)
     new == PostingResultRows(fresh,1,e.day,0,cfg)
     rebalanced == Recalculate(new,Ordered(new,Ids(new)),0,today)
     ids == ChangedRows(a.rows,rebalanced)
     terms == [i \in Ids(rebalanced) |-> BalanceDelta(rebalanced[i])]
 IN IF OpenLedger(rebalanced,ids,cfg)
    THEN Result([a EXCEPT !.rows=MirrorChanged(a.rows,rebalanced,ids),
                          !.balance=Sum(Ids(rebalanced),terms)],"ok")
    ELSE Result(a,"closed")

RECURSIVE MinRunning(_,_ ,_)
MinRunning(rows,ordered,opening) ==
 IF ordered = <<>> THEN opening ELSE
 LET b == opening + BalanceDelta(rows[Head(ordered)])
 IN Min(b,MinRunning(rows,Tail(ordered),b))

CashBooking(amount,closing) ==
 LET opening == closing-amount
     od == IF amount > 0 THEN Min(amount,Max(0,-opening))
           ELSE IF opening >= 0 THEN Max(0,-closing) ELSE 0
 IN IF amount > 0 THEN Pair(1,4,od) \o Pair(1,2,amount-od)
    ELSE Pair(4,1,od) \o Pair(2,1,-amount-od)

Cash(a,e,s,cfg,today) ==
 LET d == e.day
     p == FullPosting(a.rows)
     c == Cutoff(a.rows,cfg)
     allowedIds == Scope(a.rows,c)
     opening == PivotOpening(a.rows,c,cfg)
 IN IF cfg.globalLimit /\ d < today THEN Result(a,"global")
    ELSE IF d < c THEN Result(a,"pivot")
    ELSE IF d < 1 \/ d > today THEN Result(a,"date")
    ELSE IF cfg.restricted /\ p # 0 /\ d < p-cfg.n THEN Result(a,"domainPivot")
    ELSE
     LET reversals == IF cfg.restricted THEN {} ELSE {i \in AccrualIds(a.rows): a.rows[i].day>=d}
         raw == Append(ReverseRows(a.rows,reversals),Row("cash",d,e.amount,cfg.remap,0))
         selected == allowedIds \cup {Len(raw)}
         adjusted == Recalculate(raw,Ordered(raw,selected),opening,today)
         repost == p # 0 /\ d < p
         repStart == IF cfg.restricted /\ cfg.relax /\ c > 0 THEN c ELSE 1
         repriced == IF repost THEN PostingResultRows(adjusted,repStart,p,opening,cfg) ELSE adjusted
         savingsIds == selected \cup (Len(adjusted)+1..Len(repriced))
         rebalanced == IF repriced # adjusted
                       THEN Recalculate(repriced,Ordered(repriced,savingsIds),opening,today)
                       ELSE repriced
         new == [rebalanced EXCEPT ![Len(raw)].journal=CashBooking(e.amount,rebalanced[Len(raw)].run)]
         sent == ChangedRows(a.rows,new) \cap savingsIds
         terms == [i \in Ids(new) |-> BalanceDelta(new[i])]
         endBalance == opening + Sum(savingsIds,terms)
         tooLow == e.amount<0 /\
                  (IF Overdraft(s) THEN endBalance < -100000
                   ELSE MinRunning(new,Ordered(new,savingsIds),opening)<0)
     IN IF tooLow THEN Result(a,"balance")
        ELSE IF ~OpenLedger(new,sent,cfg) THEN Result(a,"closed")
        ELSE Result([a EXCEPT !.rows=MirrorChanged(a.rows,new,sent), !.balance=endBalance],"ok")

Init ==
 /\ scenario \in Scenarios
 /\ pc=1
 /\ clock=1
 /\ settings=InitialSettings
 /\ ledger=[a \in Accounts |-> EmptyAccount]
 /\ observation=[event |-> EmptyEvent, before |-> ledger, outcome |-> "none"]

Next ==
 LET script == Script(scenario)
 IN IF pc > Len(script) THEN UNCHANGED vars ELSE
  LET e == script[pc]
      old == ledger[e.account]
      result == CASE e.kind="cash" -> Cash(old,e,scenario,settings,clock)
                  [] e.kind="job" -> JobResult(old,scenario,settings,clock)
                  [] e.kind="post" -> Post(old,e,settings,clock)
                  [] OTHER -> Result(old,"config")
  IN /\ UNCHANGED scenario
     /\ pc'=pc+1
     /\ clock'=IF e.kind="clock" THEN e.day ELSE clock
     /\ settings'=
        CASE e.kind="mode" -> [settings EXCEPT !.restricted=e.day=1, !.relax=e.amount=1]
        [] e.kind="close" -> [settings EXCEPT !.closure=e.day]
        [] e.kind="remap" -> [settings EXCEPT !.remap=TRUE]
        [] e.kind="global" -> [settings EXCEPT !.globalLimit=TRUE]
        [] e.kind="removeMapping" -> [settings EXCEPT !.receivable=FALSE]
        [] OTHER -> settings
     /\ ledger'=[ledger EXCEPT ![e.account]=result.state]
     /\ observation'=[event |-> e, before |-> ledger, outcome |-> result.outcome]

RowOK(r) ==
 /\ r.kind \in {"cash","posting","accrual"}
 /\ r.day \in Days
 /\ r.amount \in -1000000..1000000
 /\ r.reversed \in BOOLEAN
 /\ r.finish \in 0..4
 /\ r.days \in 0..4
 /\ r.run \in -1000000..1000000
 /\ Len(r.journal) <= 4
 /\ \A j \in Ids(r.journal):
      r.journal[j].gl \in {1,2,3,4,11,12,13,14,15,16,17,18} /\
      r.journal[j].debit \in -1000000..1000000
AccountOK(a) ==
 /\ Len(a.rows) <= 20
 /\ \A i \in Ids(a.rows): RowOK(a.rows[i])
 /\ a.balance \in -1000000..1000000
 /\ a.till \in 0..4
TypeOK ==
 /\ scenario \in Scenarios
 /\ pc \in 1..(Len(Script(scenario))+1)
 /\ clock \in Days
 /\ settings.restricted \in BOOLEAN
 /\ settings.relax \in BOOLEAN
 /\ settings.n=1
 /\ settings.closure \in 0..4
 /\ settings.remap \in BOOLEAN
 /\ settings.globalLimit \in BOOLEAN
 /\ settings.receivable \in BOOLEAN
 /\ DOMAIN ledger=Accounts
 /\ DOMAIN observation.before=Accounts
 /\ \A a \in Accounts: AccountOK(ledger[a]) /\ AccountOK(observation.before[a])
 /\ observation.event.account \in Accounts
 /\ observation.outcome \in {"none","config","ok","skipped","balance","closed","pivot","domainPivot","global","date"}

Event == observation.event
Prior == observation.before[Event.account]
Current == ledger[Event.account]
OldRows == Prior.rows
NewRows == Current.rows
CashObserved == Event.kind="cash"
JobObserved == Event.kind="job" /\ Event.account=1
Success == observation.outcome="ok"
OldAffected ==
 {i \in ActiveAccrual(OldRows): OldRows[i].day>=Event.day}
OldEarlier ==
 {i \in ActiveAccrual(OldRows): OldRows[i].day<Event.day}
OldReversed == AccrualIds(OldRows) \ ActiveAccrual(OldRows)
CommittedWithOld == CashObserved /\ Success /\ ActiveAccrual(OldRows) # {}
SameTrace(i) == IF i > Len(NewRows) THEN FALSE
                ELSE NewRows[i].day=OldRows[i].day /\ NewRows[i].kind=OldRows[i].kind /\
                     NewRows[i].amount=OldRows[i].amount
SameOld(i) == SameTrace(i) /\ NewRows[i].journal=OldRows[i].journal /\
              NewRows[i].reversed=OldRows[i].reversed
DayCut == IF ~settings.restricted THEN 0
          ELSE IF scenario \in {"softEqualDeposit","softEqualWithdrawal","softBefore","softAfter","softMissingOpening"} THEN 2
          ELSE IF scenario \in {"hardEqualDeposit","hardEqualWithdrawal","hardBefore"} THEN 3
          ELSE 0
AllowedScenario ==
 scenario \notin {"closed","insufficient","globallyLimited","future"} /\
 (scenario # "closedAfterMirror" \/ settings.closure=0) /\ Event.day >= DayCut
AllowCashTrigger == CashObserved /\ ActiveAccrual(OldRows)#{} /\ AllowedScenario
AllowCash == AllowCashTrigger => Success
AllowCashUnreached == ~AllowCashTrigger
RejectDateTrigger == CashObserved /\ settings.restricted /\ Event.day < DayCut
RejectDate == RejectDateTrigger => observation.outcome="pivot" /\ ledger=observation.before
RejectDateUnreached == ~RejectDateTrigger
BoundaryTrigger == AllowCashTrigger /\ DayCut > 0 /\ DayCut = Event.day
AllowBoundary == BoundaryTrigger => Success
AllowBoundaryUnreached == ~BoundaryTrigger

FullRevTrigger == CommittedWithOld /\ ~settings.restricted /\ OldAffected # {}
RestrictedRevTrigger == CommittedWithOld /\ settings.restricted /\ OldAffected # {}
FullReversal == FullRevTrigger => \A i \in OldAffected: SameTrace(i) /\ NewRows[i].reversed
FullReversalUnreached == ~FullRevTrigger
RestrictedReversal == RestrictedRevTrigger => \A i \in OldAffected: SameTrace(i) /\ NewRows[i].reversed
RestrictedReversalUnreached == ~RestrictedRevTrigger
UnaffectedTrigger == CommittedWithOld /\
 (OldEarlier # {} \/ \E a \in Accounts \ {Event.account}: ActiveAccrual(observation.before[a].rows)#{})
Unaffected == UnaffectedTrigger =>
 /\ \A i \in OldEarlier: SameOld(i)
 /\ \A a \in Accounts \ {Event.account}: ledger[a]=observation.before[a]
UnaffectedUnreached == ~UnaffectedTrigger

GLs == {11,12,13,14,15,16,17,18}
GLValue(entries,gl) ==
 Sum(Ids(entries),[i \in Ids(entries) |-> IF entries[i].gl=gl THEN entries[i].debit ELSE 0])
MirrorTrigger == CommittedWithOld /\ OldAffected # {}
ExactMirror == MirrorTrigger =>
 \A i \in OldAffected:
   /\ SameTrace(i)
   /\ LET old == OldRows[i].journal
          new == NewRows[i].journal
      IN /\ Len(new)=2*Len(old)
         /\ \A j \in Ids(old): new[j]=old[j]
         /\ \A j \in Ids(old): new[Len(old)+j].gl=old[j].gl /\ new[Len(old)+j].debit = -old[j].debit
         /\ \A gl \in GLs: GLValue(new,gl)=0
ExactMirrorUnreached == ~MirrorTrigger
FullMirrorTrigger == MirrorTrigger /\ ~settings.restricted
FullMirror == FullMirrorTrigger => ExactMirror
FullMirrorUnreached == ~FullMirrorTrigger
RemappedMirrorTrigger == FullMirrorTrigger /\ settings.remap
RemappedMirror == RemappedMirrorTrigger => ExactMirror
RemappedMirrorUnreached == ~RemappedMirrorTrigger

NoExtraTrigger == CashObserved /\ Success /\ OldAffected={} /\ AccrualIds(OldRows)#{} 
NoExtra == NoExtraTrigger => AccrualIds(NewRows)=AccrualIds(OldRows) /\
           (\A i \in AccrualIds(OldRows): SameOld(i))
NoExtraUnreached == ~NoExtraTrigger
NoDuplicateMirrorTrigger == CashObserved /\ Success /\ OldReversed#{}
NoDuplicateMirror == NoDuplicateMirrorTrigger => \A i \in OldReversed: SameOld(i)
NoDuplicateMirrorUnreached == ~NoDuplicateMirrorTrigger

BalanceTrigger == CommittedWithOld
PostingNet(rows) ==
 Sum(Ids(rows),[i \in Ids(rows) |-> IF Posted(rows[i]) /\ ~rows[i].reversed THEN rows[i].amount ELSE 0])
CustomerBalance == BalanceTrigger =>
 Current.balance = Prior.balance + Event.amount + PostingNet(NewRows) - PostingNet(OldRows)
CustomerBalanceUnreached == ~BalanceTrigger

RollbackBalanceTrigger == CashObserved /\ scenario="insufficient" /\ Event.amount<0
RollbackBalance == RollbackBalanceTrigger => observation.outcome="balance" /\ ledger=observation.before
RollbackBalanceUnreached == ~RollbackBalanceTrigger
RollbackClosedTrigger == CashObserved /\ scenario \in {"closed","closedAfterMirror"} /\ settings.closure>0
RollbackClosed == RollbackClosedTrigger => observation.outcome="closed" /\ ledger=observation.before
RollbackClosedUnreached == ~RollbackClosedTrigger
ClosedAfterMirrorTrigger == RollbackClosedTrigger /\ scenario="closedAfterMirror" /\
 \E i \in OldAffected: OldRows[i].day > settings.closure
ClosedAfterMirror == ClosedAfterMirrorTrigger => RollbackClosed
ClosedAfterMirrorUnreached == ~ClosedAfterMirrorTrigger
RollbackClosedJobTrigger == JobObserved /\ scenario="closedJob" /\ clock=2
RollbackClosedJob == RollbackClosedJobTrigger => observation.outcome="closed" /\ ledger=observation.before
RollbackClosedJobUnreached == ~RollbackClosedJobTrigger
GlobalTrigger == CashObserved /\ settings.globalLimit
GlobalRejection == GlobalTrigger => observation.outcome="global" /\ ledger=observation.before
GlobalRejectionUnreached == ~GlobalTrigger
FutureTrigger == CashObserved /\ Event.day>clock
FutureRejection == FutureTrigger => observation.outcome="date" /\ ledger=observation.before
FutureRejectionUnreached == ~FutureTrigger

CashTrajectory(rows,d) ==
 Sum(Ids(rows),[i \in Ids(rows) |-> IF RealCash(rows[i]) /\ ~rows[i].reversed /\ rows[i].day<=d
                                   THEN rows[i].amount ELSE 0])
RulePeriod(rows,d) ==
 IF scenario \in Average
 THEN IF d=clock THEN Rounded(Sum(1..d,[day \in 1..d |-> CashTrajectory(rows,day)])) ELSE 0
 ELSE Rounded(CashTrajectory(rows,d))
EffectiveOn(rows,d) == {i \in ActiveAccrual(rows): rows[i].day=d}
EffectiveAt(rows,d) == Sum(EffectiveOn(rows,d),[i \in Ids(rows) |-> rows[i].amount])
EffectiveTotal(rows) == Sum(ActiveAccrual(rows),[i \in Ids(rows) |-> rows[i].amount])
LedgerAccrual(rows,g) ==
 Sum(AccrualIds(rows),[i \in Ids(rows) |-> GLValue(rows[i].journal,g)])

SuccessfulJobTrigger == JobObserved /\ scenario # "closedJob" /\ settings.receivable
JobSuccess == SuccessfulJobTrigger => Success
JobSuccessUnreached == ~SuccessfulJobTrigger
OrdinaryTrigger == JobObserved /\ scenario="fullRebuilt" /\ pc=3
OrdinaryAccrual == OrdinaryTrigger =>
 Cardinality(EffectiveOn(NewRows,1))=1 /\ EffectiveAt(NewRows,1)=100 /\ Current.balance=100000
OrdinaryAccrualUnreached == ~OrdinaryTrigger

CashCount(rows) == Cardinality({i \in Ids(rows):RealCash(rows[i])})
RebuildTrigger == JobObserved /\
 scenario \in {"fullRebuilt","fullDelayed","negative","fullWithdraw","rangeWithdraw","rangeDeposit",
                "averageZeroClose","averageZeroAmount"} /\ CashCount(OldRows)>=2 /\
 (scenario \notin {"rangeWithdraw","rangeDeposit"} \/ CashCount(OldRows)>=4)
RebuildAmount == RebuildTrigger =>
 \A d \in 1..clock:
    /\ EffectiveAt(NewRows,d)=RulePeriod(NewRows,d)
    /\ Cardinality(EffectiveOn(NewRows,d)) = (IF RulePeriod(NewRows,d)=0 THEN 0 ELSE 1)
RebuildAmountUnreached == ~RebuildTrigger

RestrictedJobTrigger == JobObserved /\ settings.restricted /\
 scenario \in {"noPivotDeposit","noPivotWithdrawal"}
RestrictedRecomputed == RestrictedJobTrigger =>
 EffectiveAt(NewRows,1)=RulePeriod(NewRows,1) /\ Cardinality(EffectiveOn(NewRows,1))=1
RestrictedRecomputedUnreached == ~RestrictedJobTrigger
RecomputedPivotTrigger == JobObserved /\ settings.restricted /\ DayCut > 0
HistoricalBalance(rows,d) ==
 Sum(Ids(rows),[i \in Ids(rows) |-> IF rows[i].day<=d THEN BalanceDelta(rows[i]) ELSE 0])
RestrictedRecomputedPivot == RecomputedPivotTrigger =>
 EffectiveAt(NewRows,clock)=Rounded(HistoricalBalance(NewRows,clock)) /\
 Cardinality(EffectiveOn(NewRows,clock))=1
RestrictedRecomputedPivotUnreached == ~RecomputedPivotTrigger

ZeroCloseTrigger == JobObserved /\ scenario="averageZeroClose" /\ CashCount(OldRows)=2 /\
 CashTrajectory(OldRows,clock)=0 /\ RulePeriod(OldRows,clock)#0
ZeroClosingBalance == ZeroCloseTrigger =>
 Cardinality(EffectiveOn(NewRows,clock))=1 /\ EffectiveAt(NewRows,clock)=RulePeriod(OldRows,clock)
ZeroClosingBalanceUnreached == ~ZeroCloseTrigger
ZeroInterestTrigger == JobObserved /\ scenario \in {"averageZeroAmount","fullWithdraw"} /\ CashCount(OldRows)=2
ZeroInterest == ZeroInterestTrigger =>
 ActiveAccrual(NewRows)={} /\ (\A g \in GLs: LedgerAccrual(NewRows,g)=0)
ZeroInterestUnreached == ~ZeroInterestTrigger

UniqueTrigger == JobObserved /\ AccrualIds(OldRows)#{}
OnePerDay == UniqueTrigger => \A d \in Days: Cardinality(EffectiveOn(NewRows,d)) <= 1
OnePerDayUnreached == ~UniqueTrigger

RerunTrigger == JobObserved /\ pc > 2 /\ Script(scenario)[pc-2].kind="job" /\
 Script(scenario)[pc-2].account=Event.account
RerunStable == RerunTrigger => ledger=observation.before
RerunStableUnreached == ~RerunTrigger

ManyTrigger == JobObserved /\ scenario \in {"fullRebuilt","fullDelayed","rangeWithdraw","rangeDeposit","averageOverlap"} /\
 CashCount(OldRows)>=2 /\ (scenario \notin {"rangeWithdraw","rangeDeposit"} \/ CashCount(OldRows)>=4)
RuleTotal(rows) == Sum(1..clock,[d \in 1..clock |-> RulePeriod(rows,d)])
TotalInterest == ManyTrigger => EffectiveTotal(NewRows)=RuleTotal(NewRows)
TotalInterestUnreached == ~ManyTrigger

ExpectedForGL(x,g) ==
 IF x>0 THEN IF g=(IF settings.remap THEN 15 ELSE 11) THEN x
             ELSE IF g=(IF settings.remap THEN 16 ELSE 12) THEN -x ELSE 0
 ELSE IF x<0 THEN IF g=(IF settings.remap THEN 17 ELSE 13) THEN -x
                  ELSE IF g=(IF settings.remap THEN 18 ELSE 14) THEN x ELSE 0
 ELSE 0
TotalGLTrigger == ManyTrigger \/ (JobObserved /\ scenario="negative")
TotalGL == TotalGLTrigger =>
 \A g \in GLs: LedgerAccrual(NewRows,g)=
  Sum(1..clock,[d \in 1..clock |-> ExpectedForGL(RulePeriod(NewRows,d),g)])
TotalGLUnreached == ~TotalGLTrigger

CoverageTrigger == JobObserved /\ CashCount(OldRows)>=2 /\ scenario \in {"boundedDeposit","averageStaleSpan"}
CoverageInterest == CoverageTrigger => EffectiveTotal(NewRows)=RuleTotal(NewRows)
CoverageInterestUnreached == ~CoverageTrigger
CropTrigger == CoverageTrigger /\ scenario="boundedDeposit"
CropInterest == CropTrigger => CoverageInterest
CropInterestUnreached == ~CropTrigger
SpanTrigger == CoverageTrigger /\ scenario="averageStaleSpan"
SpanInterest == SpanTrigger => CoverageInterest
SpanInterestUnreached == ~SpanTrigger
EnumTrigger == JobObserved /\ scenario="enumMismatch"
EnumInterest == EnumTrigger => EffectiveTotal(NewRows)=RuleTotal(NewRows)
EnumInterestUnreached == ~EnumTrigger
MappingTrigger == JobObserved /\ scenario="noMapping" /\ ~settings.receivable
MissingMapping == MappingTrigger => ledger=observation.before /\ observation.outcome="skipped"
MissingMappingUnreached == ~MappingTrigger
=============================================================================
