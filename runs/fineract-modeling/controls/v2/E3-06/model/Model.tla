------------------------------ MODULE Model ------------------------------
EXTENDS Integers, Sequences, FiniteSets, TLC

VARIABLES scenario, pc, pass, db, loaded, result, outcome

Min(a,b) == IF a <= b THEN a ELSE b
Max(a,b) == IF a >= b THEN a ELSE b
Abs(n) == Max(n,-n)
Sign(n) == IF n < 0 THEN -1 ELSE 1
RDiv(n,d) == Sign(n) * ((Abs(n) \div d) +
    (IF 2 * (Abs(n) % d) >= d THEN 1 ELSE 0))
MulDiv(a,b,d) == Sign(a) * ((Abs(a) \div d) * b + RDiv((Abs(a) % d) * b,d))
Scale == 1000
SeqToSet(s) == {s[i] : i \in 1..Len(s)}
Reverse(s) == [i \in 1..Len(s) |-> s[Len(s)-i+1]]

Months == 0..59
Year(m) == 2023 + (m \div 12)
Month(m) == 1 + (m % 12)
Days(m) == CASE Month(m) \in {4,6,9,11} -> 30
                [] Month(m) = 2 -> IF Year(m) % 4 = 0 THEN 29 ELSE 28
                [] OTHER -> 31
RECURSIVE First(_)
First(m) == IF m = 0 THEN 1 ELSE First(m-1) + Days(m-1)
Date(y,m,d) == First((y-2023)*12+m-1)+d-1
M(d) == CHOOSE m \in Months: First(m) <= d /\ d < First(m+1)
Last(m) == First(m+1)-1
Jan(d) == Date(2025,1,d)
Feb(d) == Date(2025,2,d)
Mar(d) == Date(2025,3,d)

Interval(a,b) == [lo |-> a, hi |-> b]
DaysIn(p) == Max(0,p.hi-p.lo+1)
Occurs(t,p) == p.lo <= t /\ t <= p.hi

Customer == {"deposit","withdrawal","tax","transfer"}
Kinds == Customer \cup {"positive","negative"}
Row(i,d,sub,kind,amount) == [id |-> i, day |-> d, submitted |-> sub,
    kind |-> kind, amount |-> amount, revoked |-> FALSE,
    balance |-> 0, od |-> 0, fresh |-> FALSE]
CustomerRow(i,d,n) == Row(i,d,d,IF n<0 THEN "withdrawal" ELSE "deposit",Abs(n))
LastTax(i,d,n) == Row(i,d,d,"tax",n)
Interest(t) == t.kind \in {"positive","negative"}
Credit(t) == t.kind \in {"deposit","positive"}
NonPost(t) == ~t.revoked /\ ~Interest(t)
TxSigned(t) == IF t.revoked THEN 0 ELSE (IF Credit(t) THEN t.amount ELSE -t.amount)
FirstMatch(rows, pred(_)) == IF \E i \in 1..Len(rows): pred(rows[i])
    THEN CHOOSE i \in 1..Len(rows): pred(rows[i]) /\ \A j \in 1..(i-1): ~pred(rows[j])
    ELSE 0

InOrder(a,b) == \/ a.day < b.day
                \/ a.day = b.day /\ a.submitted < b.submitted
                \/ a.day = b.day /\ a.submitted = b.submitted /\ a.id <= b.id
RECURSIVE Insert(_, _), Sorted(_), Sum(_), MaxId(_)
Insert(t,rows) == IF Len(rows)=0 THEN <<t>> ELSE
    IF InOrder(t,Head(rows)) THEN <<t>> \o rows ELSE <<Head(rows)>> \o Insert(t,Tail(rows))
Sorted(rows) == IF Len(rows)=0 THEN <<>> ELSE Insert(Head(rows),Sorted(Tail(rows)))
Sum(rows) == IF Len(rows)=0 THEN 0 ELSE Head(rows)+Sum(Tail(rows))
SumBy(rows, value(_)) == Sum([i \in 1..Len(rows) |-> value(rows[i])])
MaxId(rows) == IF Len(rows)=0 THEN 0 ELSE Max(Head(rows).id,MaxId(Tail(rows)))

RECURSIVE Reprice(_, _, _, _)
Reprice(rows,opening,next,clone) ==
    IF Len(rows)=0 THEN [kept |-> <<>>, added |-> <<>>, close |-> opening, next |-> next]
    ELSE LET t == Head(rows)
             change == TxSigned(t)
             ending == opening+change
             od == IF t.revoked THEN 0 ELSE IF change>=0 THEN Min(Max(0,-opening),change)
                   ELSE IF opening<0 THEN -change ELSE Max(0,-ending)
             replace == (clone="dto" \/ (clone="entity" /\ t.od#0)) /\ ~t.revoked /\ ~t.fresh /\ od#t.od
             kept == [t EXCEPT !.balance=ending, !.od=od, !.revoked=t.revoked \/ replace]
             replacement == [kept EXCEPT !.id=next, !.revoked=FALSE, !.fresh=TRUE]
             remaining == Reprice(Tail(rows),ending,next+(IF replace THEN 1 ELSE 0),clone)
         IN [kept |-> <<kept>> \o remaining.kept,
             added |-> (IF replace THEN <<replacement>> ELSE <<>>) \o remaining.added,
             close |-> remaining.close, next |-> remaining.next]
Recalculated(rows,opening,next) ==
    LET r == Reprice(Sorted(rows),opening,next,"dto") IN
    [rows |-> r.kept \o r.added, next |-> r.next]

One(day,n) == <<CustomerRow(1,day,n)>>
Pair(d1,a,d2,b) == <<CustomerRow(1,d1,a),CustomerRow(2,d2,b)>>
Both(last) == <<CustomerRow(1,Jan(29),360000),CustomerRow(2,Jan(30),-720000),
                CustomerRow(3,Jan(31),last)>>
NegFirst == <<CustomerRow(1,Jan(29),-360000),CustomerRow(2,Jan(30),720000)>>

Scenarios ==
    {"ordinary","overdraw","noRows","zero","bothPositive","bothNegative","bothZero","negFirst",
     "bounded","notYet","carryPos","carryNeg","carryGap","yearCarry","oldSameMonth",
     "quarter","halfYear","annual","anniversary","dailyBucket","sameDay","rate365","differentRate",
     "positiveThreshold","negativeThreshold","negativeAbove","dailyCompound","average",
     "contamination","matchUpdate","cloneUnaffected","correctionZero","correctionEmpty","noMappingPositive",
     "noMappingNegative","receivableFk","pivotSolo","pivotPair","pivotReverse","pivotFk","fiscalLeap",
     "newTax","taxCorrection","versionConflict","zeroRates","nonOverdraft","transfer"}

Inputs(s) ==
    CASE s="noRows" -> <<>>
      [] s="zero" -> Pair(Jan(31),360000,Jan(31),-360000)
      [] s \in {"overdraw","noMappingNegative","receivableFk","negativeThreshold"} -> One(Jan(31),-360000)
      [] s="negativeAbove" -> One(Jan(31),-360001)
      [] s \in {"bothPositive","bounded","matchUpdate","pivotPair"} -> Both(720000)
      [] s \in {"bothZero","cloneUnaffected"} -> Both(360000)
      [] s \in {"correctionZero","correctionEmpty"} -> Pair(Jan(30),360000,Jan(31),-720000)
      [] s \in {"bothNegative","dailyBucket","differentRate"} -> Pair(Jan(29),360000,Jan(30),-720000)
      [] s \in {"negFirst","pivotReverse"} -> NegFirst
      [] s="carryNeg" -> One(Jan(31),-360000)
      [] s="carryGap" -> Pair(Jan(31),360000,Feb(2),360000)
      [] s="yearCarry" -> One(Date(2025,12,31),360000)
      [] s="oldSameMonth" -> Pair(Jan(31),360000,Feb(1),-360000)
      [] s \in {"quarter","halfYear","annual","anniversary"} -> One(Feb(1),360000)
      [] s="sameDay" -> Pair(Jan(31),-360000,Jan(31),720000)
      [] s="contamination" -> Pair(Jan(30),36000000,Jan(31),-36000100)
      [] s="average" -> Pair(Jan(30),100000,Jan(31),200000)
      [] s="dailyCompound" -> Pair(Jan(29),360000,Jan(31),360000)
      [] s="fiscalLeap" -> One(Date(2023,1,31),360000)
      [] s="transfer" -> <<CustomerRow(1,Jan(30),360000),Row(2,Jan(31),Jan(31),"transfer",100)>>
      [] OTHER -> One(Jan(31),360000)

Activation(s) == CASE s \in {"quarter","halfYear","annual"} -> Jan(1)
    [] s="anniversary" -> Jan(15)
    [] s="noRows" -> Jan(31)
    [] OTHER -> Head(Inputs(s)).day
Mode(s) == CASE s \in {"dailyBucket","transfer"} -> "day" [] s \in {"quarter","fiscalLeap"} -> "quarter"
    [] s="halfYear" -> "half" [] s="annual" -> "year" [] s="anniversary" -> "anniversary"
    [] OTHER -> "month"
UsesPivot(s) == s \in {"pivotSolo","pivotPair","pivotReverse","pivotFk"}
Config(s) == [start |-> Activation(s), cycle |-> Mode(s),
    owed |-> s \notin {"noMappingPositive","noMappingNegative","receivableFk"},
    allow |-> s#"nonOverdraft", onEnd |-> s \notin {"bounded","notYet"},
    gl |-> s \in {"ordinary","bothPositive","matchUpdate","cloneUnaffected","receivableFk","pivotFk"},
    pivot |-> UsesPivot(s), minPos |-> CASE s="positiveThreshold" -> 360000
        [] s="average" -> 300000 [] OTHER -> 0,
    minNeg |-> IF s \in {"negativeThreshold","negativeAbove"} THEN 360000 ELSE 0,
    rp |-> IF s="zeroRates" THEN 0 ELSE 10,
    rn |-> CASE s="zeroRates" -> 0 [] s="differentRate" -> 20 [] OTHER -> 10,
    denom |-> IF s="rate365" THEN 36500 ELSE 36000,
    compound |-> CASE s="dailyCompound" -> "day" [] s="fiscalLeap" -> "quarter" [] OTHER -> "month",
    average |-> s="average", fy |-> IF s="fiscalLeap" THEN 3 ELSE 1,
    tax |-> s \in {"newTax","taxCorrection"}, transfer |-> s="transfer"]

FirstRun(s) == CASE s \in {"bounded","taxCorrection"} -> Feb(1)
    [] s \in {"carryPos","carryNeg","carryGap"} -> Feb(28)
    [] s="yearCarry" -> Date(2026,1,31) [] s="oldSameMonth" -> Date(2026,1,31)
    [] s="quarter" -> Mar(31) [] s="halfYear" -> Date(2025,6,30)
    [] s="annual" -> Date(2025,12,31) [] s="anniversary" -> Feb(14)
    [] s="fiscalLeap" -> Date(2024,2,29) [] s="dailyBucket" -> Jan(30)
    [] OTHER -> Jan(31)
Twice == {"ordinary","notYet","contamination","noMappingPositive","noMappingNegative",
    "matchUpdate","cloneUnaffected","correctionZero","correctionEmpty","pivotSolo","pivotPair","pivotReverse","versionConflict"}
Business(s,p) == IF p=1 THEN FirstRun(s)
    ELSE IF s="ordinary" THEN (IF p=2 THEN Jan(31) ELSE Feb(1))
    ELSE IF s \in {"pivotSolo","pivotPair","pivotReverse"} THEN Feb(28)
    ELSE Feb(1)
Runs(s) == IF s="ordinary" THEN 3 ELSE IF s \in Twice THEN 2 ELSE 1
Target(s,p) == IF s \in {"carryPos","carryNeg","carryGap"} THEN Feb(28)
    ELSE IF s="dailyBucket" THEN Jan(29)
    ELSE IF s="transfer" THEN Jan(30)
    ELSE IF s="taxCorrection" THEN Jan(31)
    ELSE IF s="fiscalLeap" THEN Date(2023,2,28)
    ELSE IF s="bounded" \/ s="notYet" THEN Feb(1)
    ELSE IF s \in {"pivotSolo","pivotPair","pivotReverse"} /\ p=2 THEN Feb(28)
    ELSE FirstRun(s)

FiscalMonth(m,c,n) == (Month(m)-c.fy+1) % n=0
PostingEnd(lo,c) ==
    LET m == M(lo)
        cycle == c.cycle
        n == CASE cycle="quarter" -> 3 [] cycle="half" -> 6 [] OTHER -> 12
        suitable == {x \in m..(m+n): FiscalMonth(x,c,n) /\
                       (IF cycle="year" THEN Last(x)>=lo ELSE Last(x)>lo)}
    IN CASE cycle="day" -> lo
         [] cycle="month" -> Last(m)
         [] cycle="anniversary" -> First(m+1)+Min(c.start-First(M(c.start))+1,Days(m+1))-2
         [] OTHER -> CHOOSE d \in suitable: \A x \in suitable: d<=x
RECURSIVE Periods(_,_,_)
Periods(lo,up,c) ==
    IF lo>up THEN <<>>
    ELSE LET end == PostingEnd(lo,c)
             hi == IF c.cycle \in {"quarter","half","year"} THEN Last(end) ELSE end
         IN <<Interval(lo,hi)>> \o Periods(hi+1,up,c)
PostDay(p,c) == p.hi + (IF c.onEnd THEN 0 ELSE 1)
Segment(d,n,b) == [day |-> d, count |-> n, base |-> b]

RECURSIVE BalanceSpans(_,_)
BalanceSpans(rows,up) ==
    IF Len(rows)=0 THEN <<>>
    ELSE LET t == Head(rows)
             tail == Tail(rows)
             rawEnd == IF Len(tail)=0 THEN up ELSE Head(tail).day-1
         IN <<[t |-> t, ending |-> Max(rawEnd,t.day), count |-> rawEnd-t.day+1]>>
                 \o BalanceSpans(tail,up)
BalanceFallsWithin(q,p) == Occurs(q.t.day,p) /\ Occurs(q.ending,p)
BalanceSpansBoundary(q,p) == Occurs(p.lo,Interval(q.t.day,q.ending))
                             \/ Occurs(p.hi,Interval(q.t.day,q.ending))
RECURSIVE TakeSegments(_,_,_,_)
TakeSegments(rows,p,opening,c) ==
    IF Len(rows)=0 THEN [entries |-> <<>>, close |-> opening]
    ELSE LET q == Head(rows)
             t == q.t
             within == BalanceFallsWithin(q,p)
             spans == BalanceSpansBoundary(q,p)
             a == Max(t.day,p.lo)
             b == Min(q.ending,p.hi)
             ends == IF within THEN
                        IF t.kind \in {"deposit","withdrawal","transfer"} THEN t.balance ELSE opening
                     ELSE IF t.day<p.lo THEN opening
                     ELSE IF t.kind="deposit" THEN opening+t.amount
                     ELSE IF t.kind \in {"withdrawal","transfer"} THEN
                            IF opening<0 /\ c.allow THEN t.balance
                            ELSE IF opening>0 \/ c.allow THEN opening-t.amount ELSE t.balance
                     ELSE opening
             count == IF within THEN q.count ELSE IF t.day < p.lo \/ q.ending > p.hi
                        THEN DaysIn(Interval(a,b)) ELSE q.count
             remain == TakeSegments(Tail(rows),p,IF within \/ spans THEN ends ELSE opening,c)
         IN [entries |-> (IF within \/ spans THEN <<Segment(a,count,ends)>> ELSE <<>>) \o remain.entries,
             close |-> remain.close]

AddBucket(rows,p,opening,kind,up,c) ==
    IF Len(rows)=0 THEN [periods |-> <<>>, close |-> opening]
    ELSE LET selected == TakeSegments(rows,p,opening,c)
             entries == IF Len(selected.entries)=0
                        THEN <<Segment(p.lo,DaysIn(Interval(p.lo,Min(up,p.hi))),opening)>>
                        ELSE selected.entries
             moved == c.transfer /\ \E q \in SeqToSet(rows): q.t.kind="transfer" /\ q.t.day=p.hi+1
         IN [periods |-> IF opening=0 /\ selected.close=0 THEN <<>>
                         ELSE <<[span |-> p, kind |-> kind, entries |-> entries, transferred |-> moved]>>,
             close |-> selected.close]
DayOf(q) == q.t.day
RECURSIVE Buckets(_,_,_,_,_)
Buckets(ps,spans,opening,up,c) ==
    IF Len(ps)=0 THEN <<>>
    ELSE LET p == Head(ps)
             matching == SelectSeq(spans,LAMBDA q: q.t.balance#0 /\
                          (BalanceFallsWithin(q,p) \/ BalanceSpansBoundary(q,p)))
             primaryNegative == IF Len(matching)=0 THEN FALSE ELSE Head(matching).t.balance<0
             positive == SelectSeq(matching,LAMBDA q: q.t.balance>0)
             negative == SelectSeq(matching,LAMBDA q: q.t.balance<0)
             split == c.allow /\ c.owed
             a == AddBucket(IF ~split THEN spans ELSE IF primaryNegative THEN negative ELSE positive,
                    p,opening,IF split /\ primaryNegative THEN "negative" ELSE "positive",up,c)
             b == AddBucket(IF ~split THEN <<>> ELSE IF primaryNegative THEN positive ELSE negative,
                    p,a.close,IF primaryNegative THEN "positive" ELSE "negative",up,c)
         IN a.periods \o b.periods \o Buckets(Tail(ps),spans,b.close,up,c)

CompEnd(lo,up,c) ==
    LET m == M(lo)
        suitable == {x \in m..(m+2): FiscalMonth(x,c,3)}
        fiscal == CHOOSE x \in suitable: \A y \in suitable: x<=y
        dateYearMonth == (Year(M(up))-2023)*12+Month(fiscal)-1
        requestedDays == Days(dateYearMonth)
    IN IF c.compound="quarter" THEN
          [end |-> First(fiscal)+requestedDays-1, valid |-> requestedDays<=Days(fiscal)]
       ELSE [end |-> Last(m), valid |-> TRUE]

RECURSIVE CompWindows(_,_,_,_)
CompWindows(lo,hi,up,c) ==
    IF lo>hi THEN <<>>
    ELSE IF c.compound="day" THEN <<[span |-> Interval(lo,hi), compound |-> TRUE, valid |-> TRUE]>>
    ELSE LET end == CompEnd(lo,up,c)
             h == Min(hi,end.end)
         IN <<[span |-> Interval(lo,h), compound |-> h=end.end, valid |-> end.valid]>>
             \o CompWindows(h+1,hi,up,c)
Clip(e,p,up) == LET a == Max(e.day,p.lo)
                     b == Min(e.day+e.count-1,Min(p.hi,up))
                 IN Segment(a,DaysIn(Interval(a,b)),e.base)
InWindow(e,p) == Occurs(e.day,p) \/ (e.day<=p.lo /\ p.lo<e.day+e.count)
WEntries(row,window,up,c) == LET p == window.span
    IN IF c.compound="day" THEN
          [i \in 1..Len(row.entries) |->
             LET e == row.entries[i]
             IN Clip(e,IF InWindow(e,p) \/ (e.day<=p.hi /\ p.hi<e.day+e.count) THEN p
                       ELSE Interval(p.lo,up),up)]
       ELSE LET es == SelectSeq(row.entries,LAMBDA e: InWindow(e,p) \/ (e.day<=p.hi /\ p.hi<e.day+e.count))
            IN [i \in 1..Len(es) |-> Clip(es[i],p,up)]

Rate(c,b,k,n) ==
    LET whole == b+k \div Scale
    IN IF whole>=n*c.minPos THEN c.rp ELSE IF whole < -n*c.minNeg THEN c.rn ELSE 0
InterestUnits(b,k,n,c) ==
    LET rateDays == n*Rate(c,b,k,1)
        magnitude == Abs(b)
        fraction == (magnitude % c.denom)*rateDays
        principal == Sign(b)*(((magnitude \div c.denom)*rateDays+fraction \div c.denom)*Scale+
                       RDiv((fraction % c.denom)*Scale,c.denom))
    IN principal+MulDiv(k,rateDays,c.denom)
RECURSIVE DailyInterest(_,_,_,_), DailyRows(_,_,_)
DailyInterest(b,k,n,c) == IF n<=0 THEN 0 ELSE
    LET today == InterestUnits(b,k,1,c)
    IN today+DailyInterest(b,k+today,n-1,c)
DailyRows(es,k,c) == IF Len(es)=0 THEN 0 ELSE
    LET amt == DailyInterest(Head(es).base,k,Head(es).count,c)
    IN amt+DailyRows(Tail(es),k+amt,c)
WindowInterest(es,k,c) ==
    CASE c.compound="day" -> DailyRows(es,k,c)
      [] c.average ->
          LET n == SumBy(es,LAMBDA e: e.count)
              b == SumBy(es,LAMBDA e: e.base*e.count)
              rp == Rate(c,b,k*n,n)
          IN IF n=0 THEN 0 ELSE
               (LET rateCfg == [c EXCEPT !.rp=rp, !.rn=rp, !.minPos=0, !.minNeg=0]
                IN InterestUnits(b,k*n,1,rateCfg))
      [] OTHER -> SumBy(es,LAMBDA e: InterestUnits(e.base,k,e.count,c))

RECURSIVE ApplyWindows(_,_,_,_,_,_), Calculate(_,_,_,_,_)
ApplyWindows(ws,row,k,pending,up,c) ==
    IF Len(ws)=0 THEN [earned |-> 0, carry |-> k, pending |-> pending, valid |-> TRUE]
    ELSE LET w == Head(ws)
             earned == WindowInterest(WEntries(row,w,up,c),k,c)
             after == pending+earned
             rem == ApplyWindows(Tail(ws),row,k+(IF w.compound THEN after ELSE 0),
                        IF w.compound THEN 0 ELSE after,up,c)
         IN [earned |-> earned+rem.earned, carry |-> rem.carry, pending |-> rem.pending,
             valid |-> w.valid /\ rem.valid]
Calculate(rows,k,pending,up,c) ==
    IF Len(rows)=0 THEN [interest |-> <<>>, valid |-> TRUE]
    ELSE LET row == Head(rows)
             w == ApplyWindows(CompWindows(row.span.lo,row.span.hi,up,c),row,k,pending,up,c)
             tail == Calculate(Tail(rows),w.carry,w.pending,up,c)
         IN [interest |-> <<[span |-> row.span, date |-> PostDay(row.span,c),
                             kind |-> row.kind, amount |-> RDiv(w.earned,Scale),
                             entries |-> row.entries, transferred |-> row.transferred]>> \o tail.interest,
             valid |-> w.valid /\ tail.valid]

Total(rows,kind) == SumBy(SelectSeq(rows,LAMBDA t: ~t.revoked /\ t.kind=kind),LAMBDA t: t.amount)
Balance(rows) == SumBy(rows,TxSigned)
EmptyLoad == [eligible |-> FALSE, rows |-> <<>>, opening |-> 0, start |-> 0,
               version |-> 0, before |-> <<>>, totalP |-> 0, totalN |-> 0, totalTax |-> 0]
EmptyResult == [rows |-> <<>>, interest |-> <<>>, next |-> 0,
                valid |-> TRUE, computed |-> FALSE]
Seed(s) ==
    LET source == IF s="taxCorrection" THEN
                    Inputs(s) \o <<Row(2,Jan(31),Jan(31),"positive",100),LastTax(3,Jan(31),10),
                    [CustomerRow(4,Jan(31),360000) EXCEPT !.submitted=Feb(1)]>>
                  ELSE Inputs(s)
        seed == Reprice(source,0,Len(source)+1,"seed")
    IN [rows |-> seed.kept, balance |-> seed.close,
        posted |-> IF s="taxCorrection" THEN Jan(31) ELSE 0, version |-> 0,
        next |-> seed.next, gl |-> {}, totalP |-> Total(seed.kept,"positive"),
        totalN |-> Total(seed.kept,"negative"), totalTax |-> Total(seed.kept,"tax")]

Read(s,prior,p) ==
    LET c == Config(s)
        up == Business(s,p)
        source == IF c.pivot THEN SelectSeq(prior.rows,LAMBDA t: t.day>=Max(prior.posted,c.start))
                  ELSE prior.rows
        pivotIndex == IF c.pivot /\ prior.posted#0
                      THEN FirstMatch(source,LAMBDA t: Interest(t) /\ ~t.revoked) ELSE 0
        visible == IF c.pivot /\ prior.posted#0 THEN
                    IF pivotIndex=0 THEN <<>> ELSE SubSeq(source,pivotIndex+1,Len(source))
                   ELSE source
        opening == IF pivotIndex=0 THEN 0 ELSE source[pivotIndex].balance
    IN [eligible |-> Len(source)>0 /\ prior.posted<up,
        rows |-> visible, opening |-> opening, version |-> prior.version,
        start |-> IF c.pivot /\ prior.posted#0 THEN prior.posted ELSE c.start,
        before |-> prior.rows, totalP |-> prior.totalP, totalN |-> prior.totalN, totalTax |-> prior.totalTax]

FindPosting(rows,f,c) == FirstMatch(rows,LAMBDA t: ~t.revoked /\ Interest(t) /\ t.day=f.date /\
                                  (~c.allow \/ t.kind=f.kind))
RECURSIVE Plan(_,_,_,_,_,_,_)
Plan(rows,payments,n,up,c,originalTax,changed) ==
    IF Len(payments)=0 THEN [rows |-> rows, next |-> n, changed |-> changed]
    ELSE LET f == Head(payments)
             i == FindPosting(rows,f,c)
             same == IF i=0 THEN FALSE ELSE TxSigned(rows[i])=f.amount
             tax == IF i=0 THEN 0 ELSE FirstMatch(rows,LAMBDA t: t.id \in originalTax /\ t.day=f.date)
             old == IF i=0 THEN rows ELSE [rows EXCEPT ![i].revoked=TRUE]
             reversed == IF tax=0 THEN old ELSE [old EXCEPT ![tax].revoked=TRUE]
             newRow == [Row(n,f.date,up,IF f.amount>=0 THEN "positive" ELSE "negative",Abs(f.amount))
                           EXCEPT !.fresh=TRUE]
         IN IF f.date>up \/ same THEN Plan(rows,Tail(payments),n,up,c,originalTax,changed)
            ELSE Plan(Append(reversed,newRow),Tail(payments),n+1,up,c,originalTax,TRUE)

Compute(s,l,prior,p) ==
    LET c == Config(s)
        up == Business(s,p)
        first == Recalculated(l.rows,l.opening,prior.next)
        ps == Periods(l.start,up,c)
        starting == IF l.start=c.start THEN 0 ELSE l.opening
        contributionRows == BalanceSpans(SelectSeq(Sorted(first.rows),NonPost),up)
        payments == Calculate(Buckets(ps,contributionRows,starting,up,c),0,0,up,c)
        taxIds == {t.id: t \in {x \in SeqToSet(first.rows): ~x.revoked /\ x.kind="tax"}}
        plan == Plan(first.rows,payments.interest,first.next,up,c,taxIds,FALSE)
        final == IF plan.changed THEN Recalculated(plan.rows,l.opening,plan.next)
                 ELSE [rows |-> plan.rows, next |-> plan.next]
    IN IF ~l.eligible \/ ~(c.rp>0 \/ (c.allow /\ c.rn>0)) THEN
          [EmptyResult EXCEPT !.rows=l.rows, !.next=prior.next]
       ELSE [rows |-> final.rows, interest |-> payments.interest, next |-> final.next,
             valid |-> payments.valid, computed |-> TRUE]

NewRows(r) == SelectSeq(r.rows,LAMBDA t: t.fresh /\ t.amount#0)
GLFailure(c,newRows) == c.gl /\ (c.pivot \/ \E t \in SeqToSet(newRows): t.kind="negative" /\ ~c.owed)
Status(s,l,r,prior) ==
    CASE ~l.eligible -> "skipped"
      [] ~r.valid -> "calendar"
      [] Len(NewRows(r))=0 -> "emptyBatch"
      [] prior.version#l.version -> "version"
      [] GLFailure(Config(s),NewRows(r)) -> "journal"
      [] OTHER -> "committed"

FindLatest(rows,default) ==
    LET idx == FirstMatch(Reverse(rows),LAMBDA t: Interest(t) /\ ~t.revoked)
    IN IF idx=0 THEN default ELSE Reverse(rows)[idx].day
Commit(s,l,r,prior,p) ==
    LET c == Config(s)
        kept == SelectSeq(prior.rows,LAMBDA t: \A v \in SeqToSet(l.rows): t.id#v.id)
        visible == SelectSeq(r.rows,LAMBDA t: ~t.fresh \/ t.amount#0)
        back == [i \in 1..Len(visible) |-> [visible[i] EXCEPT !.fresh=FALSE]]
        rows == Sorted(kept \o back)
        acctP == Total(r.rows,"positive")
        acctN == Total(r.rows,"negative")
        tax == Total(r.rows,"tax")
        deposit == Total(r.rows,"deposit")
        withdrawal == Total(r.rows,"withdrawal")+Total(r.rows,"transfer")
        preP == Total(l.rows,"positive")
        preN == Total(l.rows,"negative")
        preTax == Total(l.rows,"tax")
        links == IF c.gl THEN prior.gl \cup {t.id: t \in SeqToSet(NewRows(r))} ELSE prior.gl
    IN [rows |-> rows,
        balance |-> IF c.pivot THEN l.opening+deposit+acctP-withdrawal-tax-acctN ELSE Balance(rows),
        posted |-> FindLatest(r.rows,IF prior.posted=0 THEN Business(s,p) ELSE prior.posted),
        version |-> prior.version+1, next |-> r.next, gl |-> links,
        totalP |-> IF c.pivot THEN prior.totalP+preP+acctP ELSE acctP,
        totalN |-> IF c.pivot THEN prior.totalN+preN+acctN ELSE acctN,
        totalTax |-> IF c.pivot THEN prior.totalTax+preTax+tax ELSE tax]

Correction(s) == s \in {"matchUpdate","cloneUnaffected","correctionZero","correctionEmpty"}
Extra(s) == CASE s="correctionZero" -> 360000
    [] s \in {"matchUpdate","cloneUnaffected","taxCorrection"} -> 360000
    [] s \in {"pivotPair","pivotReverse"} -> 360000
    [] OTHER -> 0
AfterInput(s,prior) ==
    IF s="correctionEmpty" THEN
        LET edited == [i \in 1..Len(prior.rows) |-> IF prior.rows[i].id=2
                       THEN [prior.rows[i] EXCEPT !.revoked=TRUE] ELSE prior.rows[i]]
            priced == Reprice(edited,0,prior.next,"entity")
            entities == priced.kept \o priced.added
            kept == [i \in 1..Len(entities) |-> [entities[i] EXCEPT !.fresh=FALSE]]
        IN [prior EXCEPT !.rows=Sorted(kept), !.balance=priced.close,
                         !.next=priced.next, !.version=@+1]
    ELSE IF Extra(s)=0 THEN prior ELSE
        LET pivotNew == s \in {"pivotPair","pivotReverse"}
            day == IF pivotNew THEN Feb(1) ELSE Jan(31)
            extra == [CustomerRow(prior.next,day,Extra(s)) EXCEPT !.submitted=Feb(1)]
            seed == Reprice(Sorted(prior.rows \o <<extra>>),0,prior.next+1,"seed")
        IN [prior EXCEPT !.rows=seed.kept, !.balance=seed.close, !.next=seed.next, !.version=@+1]

Init ==
    /\ scenario \in Scenarios
    /\ pc="ready"
    /\ pass=1
    /\ db=Seed(scenario)
    /\ loaded=EmptyLoad
    /\ result=EmptyResult
    /\ outcome="pending"

Load ==
    /\ pc="ready"
    /\ loaded'=Read(scenario,db,pass)
    /\ pc'="loaded"
    /\ UNCHANGED <<scenario,pass,db,result,outcome>>
Run ==
    /\ pc="loaded"
    /\ result'=Compute(scenario,loaded,db,pass)
    /\ pc'="calculated"
    /\ UNCHANGED <<scenario,pass,db,loaded,outcome>>
Conflict ==
    /\ pc="calculated"
    /\ scenario="versionConflict" /\ pass=1 /\ loaded.version=db.version
    /\ db'=[db EXCEPT !.version=@+1]
    /\ UNCHANGED <<scenario,pass,pc,loaded,result,outcome>>
Write ==
    /\ pc="calculated"
    /\ ~(scenario="versionConflict" /\ pass=1 /\ loaded.version=db.version)
    /\ outcome'=Status(scenario,loaded,result,db)
    /\ db'=IF outcome'="committed" THEN Commit(scenario,loaded,result,db,pass) ELSE db
    /\ pc'="readback"
    /\ UNCHANGED <<scenario,pass,loaded,result>>
Again ==
    /\ pc="readback" /\ pass<Runs(scenario)
    /\ pc'="ready"
    /\ pass'=pass+1
    /\ db'=IF pass=1 THEN AfterInput(scenario,db) ELSE db
    /\ loaded'=EmptyLoad
    /\ result'=EmptyResult
    /\ outcome'="pending"
    /\ UNCHANGED scenario
Stop == /\ pc="readback" /\ pass=Runs(scenario)
        /\ UNCHANGED <<scenario,pc,pass,db,loaded,result,outcome>>
Next == Load \/ Run \/ Conflict \/ Write \/ Again \/ Stop

RowOK(t) == t.id \in 1..100 /\ t.day \in 1..1461 /\ t.submitted \in 1..1461 /\
    t.kind \in Kinds /\ t.amount \in 0..40000000 /\ t.balance \in Int /\ t.od \in Nat /\
    t.revoked \in BOOLEAN /\ t.fresh \in BOOLEAN
UniqueIDs(rows) == \A i,j \in 1..Len(rows): i#j => rows[i].id#rows[j].id
TypeOK ==
    /\ scenario \in Scenarios /\ pass \in 1..Runs(scenario)
    /\ pc \in {"ready","loaded","calculated","readback"}
    /\ outcome \in {"pending","skipped","calendar","emptyBatch","version","journal","committed"}
    /\ \A t \in SeqToSet(db.rows): RowOK(t) /\ ~t.fresh
    /\ \A t \in SeqToSet(loaded.rows) \cup SeqToSet(result.rows): RowOK(t)
    /\ UniqueIDs(db.rows) /\ UniqueIDs(result.rows)
    /\ db.balance \in Int /\ db.version \in Nat /\ db.next \in 1..100
    /\ db.gl \subseteq {t.id: t \in SeqToSet(db.rows)}


Observed == pc="readback"
At(s) == Observed /\ scenario=s
AtFirst(set) == Observed /\ pass=1 /\ scenario \in set
TargetDay == Target(scenario,pass)
EndDay == TargetDay-(IF Config(scenario).onEnd THEN 0 ELSE 1)
RuleStart(s,p) ==
    CASE s="dailyBucket" -> Jan(29)
      [] s="transfer" -> Jan(30)
      [] s \in {"quarter","halfYear","annual","anniversary","fiscalLeap"} -> Activation(s)
      [] OTHER -> Max(Activation(s),First(M(Target(s,p)-(IF Config(s).onEnd THEN 0 ELSE 1))))
RuleRows(s,p) ==
    IF p>1 /\ s="correctionEmpty" THEN <<Head(Inputs(s))>>
    ELSE IF (p>1 \/ s="taxCorrection") /\ Extra(s)#0 THEN Append(Inputs(s),
           CustomerRow(99,IF s \in {"pivotPair","pivotReverse"} THEN Feb(1) ELSE Jan(31),Extra(s)))
    ELSE Inputs(s)
RawBalance(s,p,d) == Balance(SelectSeq(RuleRows(s,p),LAMBDA t: t.day<=d))
RuleDay(s,p,d,kind) ==
    LET b == RawBalance(s,p,d)
    IN IF (kind="positive" /\ b>0) \/ (kind="negative" /\ b<0) THEN b ELSE 0
RECURSIVE RuleFold(_,_,_,_,_,_,_,_)
RuleFold(s,p,d,lo,hi,kind,carry,pending) ==
    IF d>hi THEN 0
    ELSE LET c == Config(s)
             base == RuleDay(s,p,d,kind)
             unit == IF base=0 THEN 0 ELSE InterestUnits(base,carry,1,c)
             endBoundary == c.compound="day" \/ d=Last(M(d))
             accum == pending+unit
         IN (IF d>=lo THEN unit ELSE 0)+
            RuleFold(s,p,d+1,lo,hi,kind,carry+(IF endBoundary THEN accum ELSE 0),
                     IF endBoundary THEN 0 ELSE accum)
RuleAmount(s,p,kind) ==
    IF s="average" THEN 0
    ELSE RDiv(RuleFold(s,p,Activation(s),RuleStart(s,p),
                  Target(s,p)-(IF Config(s).onEnd THEN 0 ELSE 1),kind,0,0),Scale)
ExpectedP == RuleAmount(scenario,pass,"positive")
ExpectedN == -RuleAmount(scenario,pass,"negative")
Active(rows,day,kind) == SelectSeq(rows,LAMBDA t: ~t.revoked /\ t.day=day /\ t.kind=kind)
ObservedP == Active(db.rows,TargetDay,"positive")
ObservedN == Active(db.rows,TargetDay,"negative")
Amounts(rows) == SumBy(rows,LAMBDA t: t.amount)
ExpectedRows(rows,amount) == Len(rows)=(IF amount=0 THEN 0 ELSE 1) /\ Amounts(rows)=amount

ActualDay(d,kind) ==
    LET parts == SelectSeq(result.interest,LAMBDA a: a.date=TargetDay /\ a.kind=kind)
    IN SumBy(parts,LAMBDA a: SumBy(a.entries,LAMBDA e:
                 IF e.day<=d /\ d<e.day+e.count THEN e.base ELSE 0))
ActualCount(d,kind) ==
    LET parts == SelectSeq(result.interest,LAMBDA a: a.date=TargetDay /\ a.kind=kind)
    IN SumBy(parts,LAMBDA a: SumBy(a.entries,LAMBDA e:
                 IF e.day<=d /\ d<e.day+e.count THEN 1 ELSE 0))
TraceFits ==
    \A d \in RuleStart(scenario,pass)..EndDay, k \in {"positive","negative"}:
      LET b == RuleDay(scenario,pass,d,k)
      IN ActualDay(d,k)=b /\ ActualCount(d,k)=(IF b=0 THEN 0 ELSE 1)

SingleCase == AtFirst({"ordinary","overdraw","sameDay","rate365","positiveThreshold","negativeAbove"})
SingleUnreached == ~SingleCase
SingleInterest == SingleCase => ExpectedRows(ObservedP,ExpectedP) /\ ExpectedRows(ObservedN,ExpectedN)
MixedCase == AtFirst({"bothPositive","bothNegative","bothZero","negFirst","differentRate","contamination"})
MixedUnreached == ~MixedCase
MixedInterest == MixedCase => ExpectedRows(ObservedP,ExpectedP) /\ ExpectedRows(ObservedN,ExpectedN)
BalancedCase == AtFirst({"bothPositive","bothNegative","bothZero","negFirst","differentRate"})
BalancedUnreached == ~BalancedCase
BalancedNet == BalancedCase => db.balance=RawBalance(scenario,pass,Business(scenario,pass))+ExpectedP-ExpectedN
ZeroCase == AtFirst({"zero","negativeThreshold","oldSameMonth","zeroRates"})
ZeroUnreached == ~ZeroCase
ZeroExcluded == ZeroCase => ExpectedRows(ObservedP,0) /\ ExpectedRows(ObservedN,0)
OpenCase == AtFirst({"carryPos","carryNeg","carryGap","yearCarry"})
OpenUnreached == ~OpenCase
OpeningDays == OpenCase => TraceFits
OpeningAmounts == OpenCase => ExpectedRows(ObservedP,ExpectedP) /\ ExpectedRows(ObservedN,ExpectedN)
MonthCase == AtFirst({"bounded","sameDay","bothPositive","bothNegative","bothZero"})
MonthUnreached == ~MonthCase
ActualEod == MonthCase => TraceFits
CalendarCase == AtFirst({"quarter","halfYear","annual","anniversary","dailyBucket","oldSameMonth","yearCarry"})
CalendarUnreached == ~CalendarCase
CalendarOwnership == CalendarCase => TraceFits
CalendarInterest == CalendarCase => ExpectedRows(ObservedP,ExpectedP) /\ ExpectedRows(ObservedN,ExpectedN)
DueCase == At("notYet")
DueUnreached == ~DueCase
OnDueDate == DueCase => IF pass=1 THEN Len(ObservedP)=0 /\ Len(ObservedN)=0
                        ELSE ExpectedRows(ObservedP,ExpectedP) /\ ExpectedRows(ObservedN,ExpectedN)
LeapCase == At("fiscalLeap")
LeapUnreached == ~LeapCase
LeapCompletes == LeapCase => outcome="committed"
ConfigCase == AtFirst({"rate365","differentRate","positiveThreshold","negativeThreshold",
                         "negativeAbove","average","dailyCompound","zeroRates","nonOverdraft"})
ConfigUnreached == ~ConfigCase
ConfigAmounts == ConfigCase => ExpectedRows(ObservedP,ExpectedP) /\ ExpectedRows(ObservedN,ExpectedN)
ReplayCase == Observed /\ pass>1 /\ scenario \in {"ordinary","contamination","noMappingPositive","noMappingNegative"}
ReplayUnreached == ~ReplayCase
ActiveInterest(rows) == {t \in SeqToSet(rows): Interest(t) /\ ~t.revoked}
Fingerprints(rows) == {[id |-> t.id, date |-> t.day, kind |-> t.kind, amount |-> t.amount]:
                       t \in ActiveInterest(rows)}
Idempotent == ReplayCase => Fingerprints(db.rows)=Fingerprints(loaded.before)

CorrectionCase == Observed /\ pass=2 /\ Correction(scenario)
CorrectionUnreached == ~CorrectionCase
ids(rows) == {t.id: t \in SeqToSet(rows)}
CorrectAmounts == CorrectionCase => ExpectedRows(ObservedP,ExpectedP) /\ ExpectedRows(ObservedN,ExpectedN)
UnaffectedRetained == CorrectionCase =>
    \A k \in {"positive","negative"}:
      LET old == Active(loaded.before,TargetDay,k)
          after == Active(db.rows,TargetDay,k)
          should == IF k="positive" THEN ExpectedP ELSE ExpectedN
      IN IF Amounts(old)=should THEN ids(old)=ids(after)
         ELSE ids(old) \cap ids(after)={} /\ \A t \in SeqToSet(old): t.id \notin ids(after)
UnchangedJournal == Observed /\ pass=2 /\ scenario \in {"matchUpdate","cloneUnaffected"} =>
    \A t \in SeqToSet(Active(loaded.before,TargetDay,"negative")):
        t.id \in db.gl /\ t.id \in ids(ObservedN)
UnchangedJournalUnreached == ~(Observed /\ pass=2 /\ scenario \in {"matchUpdate","cloneUnaffected"})
LegacyCase == AtFirst({"noMappingPositive","noMappingNegative"})
LegacyUnreached == ~LegacyCase
LegacySingle == LegacyCase => LET net == ExpectedP-ExpectedN
                              IN ExpectedRows(ObservedP,Max(0,net)) /\ ExpectedRows(ObservedN,Max(0,-net)) /\
                                 db.balance=RawBalance(scenario,pass,Business(scenario,pass))+net
LegacyGlCase == At("receivableFk")
LegacyGlUnreached == ~LegacyGlCase
LegacyWithAccounting == LegacyGlCase => ExpectedRows(ObservedN,ExpectedN) /\
                db.balance=RawBalance(scenario,pass,Business(scenario,pass))-ExpectedN
PivotCase == Observed /\ pass=2 /\ scenario \in {"pivotSolo","pivotPair","pivotReverse"}
PivotUnreached == ~PivotCase
PivotRetainsAndPays == PivotCase =>
    /\ ExpectedRows(ObservedP,ExpectedP) /\ ExpectedRows(ObservedN,ExpectedN)
    /\ {t.id : t \in ActiveInterest(loaded.before)} \subseteq {t.id : t \in ActiveInterest(db.rows)}
    /\ db.balance=Balance(db.rows)
PivotGlCase == At("pivotFk")
PivotGlUnreached == ~PivotGlCase
PivotWithAccounting == PivotGlCase => ExpectedRows(ObservedP,ExpectedP) /\ outcome="committed"
JournalRollbackCase == Observed /\ scenario \in {"pivotFk","receivableFk"}
JournalRollbackUnreached == ~JournalRollbackCase
AtomicOnJournalError == JournalRollbackCase => outcome="journal" /\ db.rows=loaded.before /\ db.gl={}
VersionCase == At("versionConflict") /\ pass=1
VersionUnreached == ~VersionCase
AtomicOnVersionChange == VersionCase => outcome="version" /\ db.rows=loaded.before /\ db.gl={}
RetryVersionCase == At("versionConflict") /\ pass=2
RetryVersionUnreached == ~RetryVersionCase
LaterRunPays == RetryVersionCase => ExpectedRows(ObservedP,ExpectedP) /\ outcome="committed"
TaxCase == At("newTax")
TaxUnreached == ~TaxCase
TaxTreatment == TaxCase => ExpectedRows(Active(db.rows,TargetDay,"tax"),RDiv(ExpectedP,10)) /\
                            db.balance=RawBalance(scenario,pass,Business(scenario,pass))+ExpectedP-RDiv(ExpectedP,10)
TransferCase == At("transfer")
TransferUnreached == ~TransferCase
TransferIdentity(rows) == {[id |-> t.id, amount |-> t.amount] :
                            t \in SeqToSet(Active(rows,Jan(31),"transfer"))}
PreserveTransfer == TransferCase => TransferIdentity(db.rows)=TransferIdentity(loaded.before)
NoRowsCase == At("noRows")
NoRowsUnreached == ~NoRowsCase
NoUnfundedPosting == NoRowsCase => outcome="skipped" /\ Len(db.rows)=0

MixedControlCase == AtFirst({"bothPositive","bothNegative","bothZero","negFirst","differentRate"})
MixedControlUnreached == ~MixedControlCase
MixedControl == MixedControlCase => ExpectedRows(ObservedP,ExpectedP) /\ ExpectedRows(ObservedN,ExpectedN)
CorrectionControlCase == At("matchUpdate") /\ pass=2
CorrectionControlUnreached == ~CorrectionControlCase
CorrectionControl == CorrectionControlCase =>
    /\ ExpectedRows(ObservedP,ExpectedP) /\ ExpectedRows(ObservedN,ExpectedN)
    /\ ids(Active(loaded.before,TargetDay,"negative"))=ids(ObservedN)
    /\ ids(Active(loaded.before,TargetDay,"positive")) \cap ids(ObservedP)={}
RemoveZeroCase == Observed /\ pass=2 /\ scenario \in {"correctionZero","correctionEmpty"}
RemoveZeroUnreached == ~RemoveZeroCase
RemoveZero == RemoveZeroCase => ExpectedRows(ObservedN,0)
PivotSummaryCase == Observed /\ pass=2 /\ scenario \in {"pivotPair","pivotReverse"}
PivotSummaryUnreached == ~PivotSummaryCase
PivotSummaryCorrect == PivotSummaryCase =>
    db.totalP=Total(db.rows,"positive") /\ db.totalN=Total(db.rows,"negative") /\ db.balance=Balance(db.rows)
TaxCorrectionCase == At("taxCorrection")
TaxCorrectionUnreached == ~TaxCorrectionCase
TaxCorrectionTreatment == TaxCorrectionCase =>
    /\ ExpectedRows(Active(db.rows,TargetDay,"tax"),RDiv(ExpectedP,10))
    /\ db.balance=RawBalance(scenario,pass,Business(scenario,pass))+ExpectedP-RDiv(ExpectedP,10)

=============================================================================
