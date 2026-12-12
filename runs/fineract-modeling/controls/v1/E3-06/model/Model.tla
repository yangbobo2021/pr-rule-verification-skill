------------------------------ MODULE Model ------------------------------
EXTENDS Integers, Sequences, FiniteSets

VARIABLES c, s

Cases == {"onlyNormal", "onlyOverdraft", "mixedPositive", "mixedNegative",
          "mixedZero", "zero", "gap", "pivotGap", "withinMonth", "quarter",
          "year", "alias", "positiveCorrection", "negativeCorrection",
          "taxInitial", "inheritedTax", "zeroCorrection", "noOverdraft", "threshold", "legacy", "legacyDebit", "legacyMixed", "ratesZero",
          "noneDue", "daily", "year365", "sameDay", "pivotActivity", "rounding", "versionConflict"}

Corrections == {"positiveCorrection", "negativeCorrection", "zeroCorrection"}
PivotCases == {"pivotGap", "pivotActivity"}
LegacyCases == {"legacy", "legacyDebit", "legacyMixed"}
CurrentEnd == Corrections \cup {"inheritedTax"}
Reruns == Corrections \cup PivotCases \cup {"versionConflict"} \cup
          {"onlyNormal", "onlyOverdraft", "mixedPositive", "withinMonth", "legacyDebit"}
Kinds == {"deposit", "withdrawal", "regular", "overdraft", "tax"}
InterestKinds == {"regular", "overdraft"}
Scale == 1000

Abs(x) == IF x < 0 THEN -x ELSE x
Min(x,y) == IF x < y THEN x ELSE y
Max(x,y) == IF x < y THEN y ELSE x
RoundDiv(x,d) == IF x < 0 THEN -((2*(-x)+d) \div (2*d))
                 ELSE (2*x+d) \div (2*d)
MulDiv(x,n,d) ==
    LET magnitude == Abs(x)
        ans == (magnitude \div d)*n + RoundDiv((magnitude % d)*n,d)
    IN IF x < 0 THEN -ans ELSE ans

YearDays == IF c \in {"year365", "daily"} THEN 365 ELSE 360
RegularRate == CASE c="ratesZero" -> 0 [] c="year365" -> 29 [] OTHER -> 36
OverdraftRate == IF c="ratesZero" THEN 0 ELSE IF YearDays=365 THEN 73 ELSE 72
ThresholdRegular == IF c = "threshold" THEN 3000 ELSE 0
ThresholdOverdraft == IF c = "threshold" THEN 2900 ELSE 0
Daily == c = "daily"
AllowOverdraft == c # "noOverdraft"
HasMapping == c \notin LegacyCases
Split == AllowOverdraft /\ HasMapping
Pivot == c \in PivotCases
WithTax == c \in {"taxInitial", "inheritedTax"}

Months ==
    CASE c = "alias" -> <<4,35,64,95,125,156,186,217,248,278,309,339,370,401>>
      [] c = "year" -> <<4,35,63>>
      [] OTHER -> <<4,33,64>>
MonthSlot(d) == CHOOSE i \in DOMAIN Months :
    /\ d <= Months[i]
    /\ i = 1 \/ d > Months[i-1]
Month(d) == IF c \in {"alias","year"} THEN ((MonthSlot(d)+10)%12)+1 ELSE MonthSlot(d)
PostEnds == IF c = "quarter" THEN <<33,125>> ELSE Months
PostDate(p) == IF c \in CurrentEnd THEN p.hi ELSE p.hi+1
Interval(a,b) == [lo |-> a, hi |-> b]
In(p,d) == p.lo <= d /\ d <= p.hi
RECURSIVE Periods(_,_,_)
Periods(i,start,limit) ==
    IF i > Len(PostEnds) THEN <<>>
    ELSE LET hi == PostEnds[i]
             p == Interval(start,hi)
         IN IF hi < start THEN Periods(i+1,start,limit)
            ELSE IF PostDate(p) > limit THEN <<>>
            ELSE <<p>> \o Periods(i+1,hi+1,limit)

Entries ==
    CASE c \in {"onlyOverdraft","legacyDebit"} -> <<<<1,-2000>>>>
      [] c = "zero" -> <<<<1,3000>>, <<1,-3000>>>>
      [] c = "noneDue" -> <<<<1,2000>>>>
      [] c \in {"mixedPositive","positiveCorrection"} -> <<<<1,-2000>>, <<3,5000>>>>
      [] c \in {"mixedNegative","negativeCorrection","taxInitial","legacyMixed"} ->
         <<<<1,3000>>, <<3,-5500>>>>
      [] c = "mixedZero" -> <<<<1,3000>>, <<2,-5500>>, <<4,2500>>>>
      [] c = "withinMonth" -> <<<<1,3000>>, <<2,-6000>>, <<3,7000>>>>
      [] c = "quarter" -> <<<<1,3000>>, <<5,-6000>>, <<16,7000>>>>
      [] c = "year" -> <<<<1,3000>>, <<3,-6000>>, <<7,7000>>>>
      [] c = "alias" -> <<<<1,3000>>, <<368,-6000>>, <<369,7000>>>>
      [] c = "threshold" -> <<<<1,3000>>, <<2,-5900>>, <<3,5900>>>>
      [] c = "daily" -> <<<<1,3000>>, <<2,-6000>>, <<3,7000>>>>
      [] c = "year365" -> <<<<1,-3600>>, <<3,7800>>>>
      [] c = "inheritedTax" -> <<<<1,3000>>, <<4,5000>>>>
      [] c = "zeroCorrection" -> <<<<1,-2000>>, <<3,2270>>>>
      [] c = "rounding" -> <<<<1,1270>>, <<3,-3040>>>>
      [] c = "sameDay" -> <<<<1,3000>>, <<1,-6000>>, <<4,6000>>>>
      [] OTHER -> <<<<1,2000>>>>

InitialTill == IF c="inheritedTax" THEN 4 ELSE 0

FirstCut ==
    CASE c = "alias" -> 371
      [] c = "year" -> 36
      [] c \in {"quarter","gap"} -> 34
      [] c = "inheritedTax" -> 5
      [] c \in CurrentEnd -> 4
      [] c = "noneDue" -> 3
      [] OTHER -> 5

SecondCut == IF Pivot THEN 34 ELSE FirstCut+1
ExtraDelta == IF c = "positiveCorrection" THEN 5000
              ELSE IF c = "zeroCorrection" THEN -270
              ELSE IF c = "pivotActivity" THEN -4000
              ELSE -5000

Row(id,d,submitted,k,a,fresh) ==
    [id |-> id, day |-> d, submitted |-> submitted, kind |-> k, amount |-> a,
     rev |-> FALSE, fresh |-> fresh, running |-> 0, od |-> 0]
Cash(id,d,submitted,delta,fresh) ==
    Row(id,d,submitted,IF delta > 0 THEN "deposit" ELSE "withdrawal",Abs(delta),fresh)
Signed(r) == IF r.kind \in {"deposit","regular"} THEN r.amount ELSE -r.amount
LiveTx(r) == ~r.rev
Proper(r) == LiveTx(r) /\ r.kind \in InterestKinds
CashTx(r) == LiveTx(r) /\ r.kind \in {"deposit","withdrawal"}
ByKind(rows,d,k) == SelectSeq(rows,LAMBDA r: LiveTx(r) /\ r.day = d /\ r.kind = k)
RECURSIVE Sum(_)
Sum(seq) == IF Len(seq) = 0 THEN 0 ELSE Head(seq)+Sum(Tail(seq))
Net(rows) == Sum([i \in DOMAIN rows |-> IF LiveTx(rows[i]) THEN Signed(rows[i]) ELSE 0])
Total(rows,k) == Sum([i \in DOMAIN rows |->
                       IF LiveTx(rows[i]) /\ rows[i].kind = k THEN rows[i].amount ELSE 0])

Before(x,y) == x.day < y.day \/
    (x.day = y.day /\ (x.submitted < y.submitted \/ (x.submitted = y.submitted /\ x.id <= y.id)))
RECURSIVE Sorted(_,_)
Sorted(rows,remaining) ==
    IF remaining = {} THEN <<>>
    ELSE LET i == CHOOSE j \in remaining : \A k \in remaining : Before(rows[j],rows[k])
         IN <<i>> \o Sorted(rows,remaining \ {i})
Order(rows) == Sorted(rows,DOMAIN rows)
NextOd(x,r,closed) ==
    LET od == IF x < 0 THEN IF Signed(r)>0 THEN Min(-x,r.amount) ELSE r.amount ELSE 0
    IN IF od=0 THEN Max(0,-closed) ELSE od

NewId(rows) == IF Len(rows)=0 THEN 1 ELSE
    rows[CHOOSE j \in DOMAIN rows : \A i \in DOMAIN rows : rows[j].id >= rows[i].id].id+1

RECURSIVE Running(_,_,_,_)
Running(rows,order,balance,replace) ==
    IF Len(order) = 0 THEN rows
    ELSE LET i == Head(order)
             r == rows[i]
             b == balance + Signed(r)
             od == NextOd(balance,r,b)
             copy == [r EXCEPT !.id = NewId(rows), !.running = b, !.od = od, !.fresh = TRUE]
             update ==
                 IF ~LiveTx(r) THEN rows
                 ELSE IF replace /\ ~r.fresh /\ r.od # od
                      THEN Append([rows EXCEPT ![i].rev = TRUE],copy)
                      ELSE [rows EXCEPT ![i].running = b, ![i].od = od]
         IN Running(update,Tail(order),IF LiveTx(r) THEN b ELSE balance,replace)

TaxOn(value) == IF WithTax /\ value>0 THEN RoundDiv(value,10) ELSE 0
InitialRows ==
    LET rows == IF c="inheritedTax"
                THEN LET p == Entries[1][2]
                         ordinary == MulDiv(p,4*RegularRate,100*YearDays)
                     IN <<Cash(1,1,1,p,FALSE), Row(2,4,4,"regular",ordinary,FALSE),
                          Row(3,4,4,"tax",TaxOn(ordinary),FALSE),
                          Cash(4,4,4,Entries[2][2],FALSE)>>
                ELSE [i \in DOMAIN Entries |-> Cash(i,Entries[i][1],Entries[i][1],Entries[i][2],FALSE)]
    IN Running(rows,Order(rows),0,FALSE)

SqlRead(rows,till) ==
    LET ids == Order(rows)
        ordered == [i \in DOMAIN ids |-> rows[ids[i]]]
    IN SelectSeq(ordered,LAMBDA r: ~Pivot \/ till = 0 \/ r.day >= till)

RECURSIVE DropThroughPosting(_)
DropThroughPosting(rows) ==
    IF Len(rows)=0 THEN [loaded |-> <<>>, base |-> 0]
    ELSE IF Proper(Head(rows)) THEN [loaded |-> Tail(rows), base |-> Head(rows).running]
    ELSE DropThroughPosting(Tail(rows))

Snapshot(rows,till) ==
    LET loaded == SqlRead(rows,till)
    IN IF Pivot /\ till > 0 THEN DropThroughPosting(loaded)
       ELSE [loaded |-> loaded, base |-> 0]

NonInterest(rows) ==
    LET ord == Order(rows)
        sorted == [i \in DOMAIN ord |-> rows[ord[i]]]
    IN SelectSeq(sorted,LAMBDA r: LiveTx(r) /\ r.kind \notin InterestKinds)
Span(d,e,n,b) == [day |-> d, last |-> e, days |-> n, bal |-> b]
Spans(rows,cutoff) ==
    LET non == NonInterest(rows)
    IN [i \in DOMAIN non |->
        LET r == non[i]
            until == IF i < Len(non) THEN non[i+1].day-1 ELSE cutoff
        IN [tx |-> r, last |-> Max(r.day,until), days |-> until-r.day+1]]

Sign(x) == IF x < 0 THEN "overdraft" ELSE "regular"
HasBalanceWithin(a,p) == a.tx.day <= p.hi /\ p.lo <= a.last
Distribution(spans,p) ==
    IF ~Split THEN <<[tag |-> "regular", rows |-> spans]>>
    ELSE LET nonzero == SelectSeq(spans,LAMBDA a: a.tx.running # 0 /\ HasBalanceWithin(a,p))
             first == IF Len(nonzero)=0 THEN "regular" ELSE Sign(Head(nonzero).tx.running)
             second == IF first="regular" THEN "overdraft" ELSE "regular"
             Balances(k) == SelectSeq(nonzero,LAMBDA a: Sign(a.tx.running)=k)
         IN <<[tag |-> first, rows |-> Balances(first)],
              [tag |-> second, rows |-> Balances(second)]>>

RECURSIVE Convert(_,_,_)
Convert(rows,p,opening) ==
    IF Len(rows)=0 THEN [segments |-> <<>>, closing |-> opening]
    ELSE LET a == Head(rows)
             tx == a.tx
             full == In(p,tx.day) /\ In(p,a.last)
             touch == (tx.day <= p.lo /\ p.lo <= a.last) \/ (tx.day <= p.hi /\ p.hi <= a.last)
             clippedStart == Max(tx.day,p.lo)
             clippedEnd == Min(a.last,p.hi)
             moving == tx.kind \in {"deposit","withdrawal"}
             balance == IF ~moving THEN opening
                        ELSE IF full THEN tx.running
                        ELSE IF tx.day < p.lo THEN opening
                        ELSE IF tx.kind="withdrawal" /\ opening < 0 THEN tx.running
                        ELSE opening+Signed(tx)
             n == IF full THEN a.days ELSE clippedEnd-clippedStart+1
             use == full \/ touch
             rest == Convert(Tail(rows),p,IF use THEN balance ELSE opening)
         IN [segments |-> IF use THEN <<Span(clippedStart,clippedEnd,n,balance)>> \o rest.segments
                          ELSE rest.segments,
             closing |-> rest.closing]

RECURSIVE Assemble(_,_,_,_)
Assemble(groups,p,b,cutoff) ==
    IF Len(groups)=0 THEN [items |-> <<>>, balance |-> b]
    ELSE LET group == Head(groups)
             result == Convert(group.rows,p,b)
             spans == IF Len(result.segments)=0 THEN <<Span(p.lo,p.hi,p.hi-p.lo+1,b)>> ELSE result.segments
             rest == Assemble(Tail(groups),p,result.closing,cutoff)
             use == Len(group.rows)>0 /\ (b # 0 \/ result.closing # 0)
         IN [items |-> IF use THEN <<[period |-> p, tag |-> group.tag, spans |-> spans]>> \o rest.items
                       ELSE rest.items,
             balance |-> rest.balance]

RECURSIVE AllGroups(_,_,_,_)
AllGroups(periods,spans,opening,cutoff) ==
    IF Len(periods)=0 THEN <<>>
    ELSE LET p == Head(periods)
             step == Assemble(Distribution(spans,p),p,opening,cutoff)
         IN step.items \o AllGroups(Tail(periods),spans,step.balance,cutoff)

RateFor(pv) ==
    IF pv >= 0 THEN IF pv >= ThresholdRegular*Scale THEN RegularRate ELSE 0
    ELSE IF pv < -ThresholdOverdraft*Scale THEN OverdraftRate ELSE 0
Simple(pv,n,rate) == MulDiv(pv,n*rate,100*YearDays)
RECURSIVE Grow(_,_,_)
Grow(pv,n,rate) == IF n=0 THEN pv ELSE Grow(pv+Simple(pv,1,rate),n-1,rate)

Crop(a,p) ==
    LET lo == Max(a.day,p.lo)
        hi == Min(a.last,p.hi)
        n == IF a.days=0 THEN 0 ELSE Max(0,hi-lo+1)
    IN Span(lo,hi,n,a.bal)
Touches(a,p) == In(p,a.day) \/ (a.day <= p.lo /\ p.lo <= a.last) \/ (a.day <= p.hi /\ p.hi <= a.last)

RECURSIVE ItemInterest(_,_,_)
ItemInterest(spans,p,carry) ==
    IF Len(spans)=0 THEN 0
    ELSE LET a == Head(spans)
             v == a.bal*Scale+carry
             n == Crop(a,p).days
             r == RateFor(v)
             i == IF ~Daily /\ ~Touches(a,p) THEN 0
                  ELSE IF Daily THEN Grow(v,n,r)-v
                  ELSE Simple(v,n,r)
         IN i + ItemInterest(Tail(spans),p,IF Daily THEN carry+i ELSE carry)

CompoundSlices(p) ==
    IF Daily THEN <<p>>
    ELSE IF MonthSlot(p.lo)=MonthSlot(p.hi) THEN <<p>>
    ELSE <<Interval(p.lo,Months[MonthSlot(p.lo)]), Interval(Months[MonthSlot(p.lo)]+1,p.hi)>>

RECURSIVE Compound(_,_,_,_)
Compound(parts,spans,done,pending) ==
    IF Len(parts)=0 THEN [interest |-> 0, done |-> done, pending |-> pending]
    ELSE LET part == Head(parts)
             i == ItemInterest(spans,part,done)
             total == i+pending
             renew == Daily \/ part.hi=Months[MonthSlot(part.lo)]
             next == Compound(Tail(parts),spans,IF renew THEN done+total ELSE done,IF renew THEN 0 ELSE total)
         IN [interest |-> i+next.interest, done |-> next.done, pending |-> next.pending]

RECURSIVE Earn(_,_,_)
Earn(items,done,pending) ==
    IF Len(items)=0 THEN <<>>
    ELSE LET item == Head(items)
             result == Compound(CompoundSlices(item.period),item.spans,done,pending)
         IN <<[day |-> PostDate(item.period), tag |-> item.tag,
                 amount |-> RoundDiv(result.interest,Scale)]>>
            \o Earn(Tail(items),result.done,result.pending)

Earliest(indices) == IF indices={} THEN 0 ELSE CHOOSE i \in indices : \A j \in indices : i <= j
Last(indices) == IF indices={} THEN 0 ELSE CHOOSE i \in indices : \A j \in indices : i >= j
PostingIndex(rows,day,tag) ==
    Earliest({i \in DOMAIN rows : Proper(rows[i]) /\ rows[i].day=day /\ (~AllowOverdraft \/ rows[i].kind=tag)})
TaxIndex(rows,day,taxes) ==
    Earliest({i \in taxes : rows[i].day=day})
\* The SQL mapper supplies TaxGroupData.lookup, which has null associations.
TaxSnapshot == [enabled |-> WithTax, groupId |-> IF WithTax THEN 1 ELSE 0,
                associations |-> {}]
LoadedTaxOn(value) ==
    IF TaxSnapshot.enabled /\ TaxSnapshot.groupId#0 /\ TaxSnapshot.associations#{} /\ value>0
    THEN RoundDiv(value,10) ELSE 0

RECURSIVE ApplyPostings(_,_,_,_)
ApplyPostings(earned,rows,taxes,cutoff) ==
    IF Len(earned)=0 THEN rows
    ELSE LET entry == Head(earned)
             old == PostingIndex(rows,entry.day,entry.tag)
             shouldChange == IF old=0 THEN TRUE ELSE Signed(rows[old]) # entry.amount
             new == Row(NewId(rows),entry.day,cutoff,Sign(entry.amount),Abs(entry.amount),TRUE)
             off == IF old=0 THEN rows ELSE [rows EXCEPT ![old].rev=TRUE]
             tax == IF old=0 THEN 0 ELSE TaxIndex(rows,entry.day,taxes)
             preTax == IF tax=0 THEN Append(off,new)
                       ELSE Append([off EXCEPT ![tax].rev=TRUE],new)
             amount == IF old=0 \/ tax#0 THEN LoadedTaxOn(entry.amount) ELSE 0
             result == IF ~shouldChange THEN rows
                       ELSE IF amount=0 THEN preTax
                       ELSE Append(preTax,Row(NewId(preTax),entry.day,cutoff,"tax",amount,TRUE))
         IN ApplyPostings(Tail(earned),result,taxes,cutoff)

RECURSIVE PersistNew(_,_)
PersistNew(db,new) ==
    IF Len(new)=0 THEN db
    ELSE PersistNew(Append(db,[Head(new) EXCEPT !.id=NewId(db), !.fresh=FALSE]),Tail(new))

REFill(db,draft) ==
    [i \in DOMAIN db |->
     LET ix == Earliest({j \in DOMAIN draft : ~draft[j].fresh /\ draft[j].id=db[i].id})
     IN IF ix=0 THEN db[i] ELSE draft[ix]]

NewNonzero(draft) == SelectSeq(draft,LAMBDA r: r.fresh /\ r.amount#0)
LatestPosting(rows,old) ==
    LET i == Last({j \in DOMAIN rows : Proper(rows[j])})
    IN IF i=0 THEN old ELSE rows[i].day

Calculate ==
    LET input == Snapshot(s.ledger,s.till)
        start == IF Pivot /\ s.till>0 THEN s.till ELSE 1
        orderedRunning == Running(input.loaded,Order(input.loaded),input.base,TRUE)
        spans == Spans(orderedRunning,s.cut)
        all == AllGroups(Periods(1,start,s.cut),spans,input.base,s.cut)
        earned == Earn(all,0,0)
        taxes == {i \in DOMAIN orderedRunning : LiveTx(orderedRunning[i]) /\ orderedRunning[i].kind="tax"}
        posted == ApplyPostings(earned,orderedRunning,taxes,s.cut)
        finalRows == IF posted=orderedRunning THEN posted ELSE Running(posted,Order(posted),input.base,TRUE)
    IN [rows |-> finalRows, balance |-> input.base+Net(finalRows),
        till |-> LatestPosting(finalRows,s.till)]

Init ==
    /\ c \in Cases
    /\ s = [stage |-> "ready", run |-> 1, cut |-> FirstCut, history |-> Entries,
             ledger |-> InitialRows, balance |-> Net(InitialRows), till |-> InitialTill,
             oldLedger |-> <<>>, oldBalance |-> 0, firstLedger |-> <<>>,
             firstBalance |-> 0, draft |-> <<>>, calcBalance |-> 0,
             calcTill |-> 0, outcome |-> "pending", version |-> 0, readVersion |-> 0]

Read ==
    /\ s.stage="ready"
    /\ UNCHANGED c
    /\ s' = [s EXCEPT !.stage="read", !.oldLedger=s.ledger, !.oldBalance=s.balance, !.readVersion=s.version]

Compute ==
    /\ s.stage="read"
    /\ UNCHANGED c
    /\ s' = IF (s.till >= s.cut \/ Len(SqlRead(s.ledger,s.till))=0)
             THEN [s EXCEPT !.stage="publish", !.draft= <<>>, !.outcome="filtered"]
             ELSE IF ~(RegularRate>0 \/ (AllowOverdraft /\ OverdraftRate>0))
                  THEN [s EXCEPT !.stage="publish", !.draft= <<>>]
             ELSE LET result == Calculate
                  IN [s EXCEPT !.stage="publish", !.draft=result.rows,
                        !.calcBalance=result.balance, !.calcTill=result.till]

Publish ==
    /\ s.stage="publish"
    /\ UNCHANGED c
    /\ LET new == NewNonzero(s.draft)
        IN s' = IF Len(new)=0
                THEN [s EXCEPT !.stage="observed", !.outcome=IF s.outcome="filtered" THEN "filtered" ELSE "unchanged"]
                ELSE IF s.readVersion#s.version
                     THEN [s EXCEPT !.stage="observed", !.outcome="versionSkipped"]
                ELSE [s EXCEPT !.stage="observed", !.outcome="written", !.version=s.version+1,
                            !.ledger=PersistNew(REFill(s.ledger,s.draft),new),
                            !.balance=s.calcBalance,
                            !.till=IF s.calcTill=0 THEN s.cut ELSE s.calcTill]

ConcurrentDeposit ==
    /\ c="versionConflict" /\ s.stage="publish" /\ s.run=1 /\ s.version=s.readVersion
    /\ UNCHANGED c
    /\ LET appended == Append(s.ledger,Cash(NewId(s.ledger),s.cut,s.cut,1000,FALSE))
           rows == Running(appended,Order(appended),0,FALSE)
       IN s' = [s EXCEPT !.ledger=rows, !.balance=Net(rows), !.version=s.version+1,
                   !.history=Append(s.history,<<s.cut,1000>>)]

Advance ==
    /\ s.stage="observed"
    /\ s.run=1
    /\ c \in Reruns
    /\ UNCHANGED c
    /\ LET edit == c \in Corrections \/ c="pivotActivity"
           day == IF c="pivotActivity" THEN 7 ELSE FirstCut
           changed == IF edit THEN Append(s.ledger,Cash(NewId(s.ledger),day,day,ExtraDelta,FALSE)) ELSE s.ledger
           newRows == IF edit THEN Running(changed,Order(changed),0,FALSE) ELSE changed
       IN \E nextCut \in (IF edit \/ Pivot THEN {SecondCut} ELSE {FirstCut, SecondCut}) :
            s' = [s EXCEPT !.stage="ready", !.run=2, !.cut=nextCut, !.outcome="pending",
                   !.firstLedger=s.ledger, !.firstBalance=s.balance,
                   !.history=IF edit THEN Append(s.history,<<day,ExtraDelta>>) ELSE s.history,
                   !.ledger=newRows, !.balance=IF edit THEN Net(newRows) ELSE s.balance,
                   !.version=IF edit THEN s.version+1 ELSE s.version]

Done ==
    /\ s.stage="observed"
    /\ s.run=2 \/ c \notin Reruns
    /\ UNCHANGED <<c,s>>

Next == Read \/ Compute \/ Publish \/ ConcurrentDeposit \/ Advance \/ Done

RowsOK(rows) ==
    /\ Len(rows) <= 40
    /\ \A i \in DOMAIN rows :
          LET row == rows[i]
          IN /\ row.id \in 1..80 /\ row.day \in 1..371 /\ row.submitted \in 1..371
             /\ row.kind \in Kinds /\ row.rev \in BOOLEAN /\ row.fresh \in BOOLEAN
             /\ row.amount \in 0..20000 /\ row.running \in (-20000)..20000 /\ row.od \in 0..20000
    /\ \A i,j \in DOMAIN rows : i#j => rows[i].id#rows[j].id
TypeOK ==
    /\ c \in Cases /\ s.stage \in {"ready","read","publish","observed"}
    /\ s.run \in 1..2 /\ s.cut \in 1..371 /\ s.till \in 0..371
    /\ s.outcome \in {"pending","written","unchanged","filtered","versionSkipped"}
    /\ RowsOK(s.ledger) /\ RowsOK(s.oldLedger) /\ RowsOK(s.firstLedger) /\ RowsOK(s.draft)
    /\ s.balance \in (-30000)..30000 /\ s.oldBalance \in (-30000)..30000
    /\ s.firstBalance \in (-30000)..30000 /\ s.calcBalance \in (-30000)..30000
    /\ s.version \in 0..5 /\ s.readVersion \in 0..5
    /\ s.calcTill \in 0..371 /\ Len(s.history) \in 1..5
    /\ \A i \in DOMAIN s.history : s.history[i][1] \in 1..371 /\ s.history[i][2] \in (-9000)..9000

\* Business expectation reconstructed directly from customer transactions by day.
BalanceAt(history,d) ==
    Sum([i \in DOMAIN history |-> IF history[i][1]<=d THEN history[i][2] ELSE 0])
RECURSIVE OracleDays(_,_,_,_,_,_,_,_)
OracleDays(history,day,last,k,base,earned,capital,pending) ==
    IF day>last THEN [amount |-> earned, capital |-> capital, pending |-> pending]
    ELSE LET b == base+BalanceAt(history,day)
             eligible == IF k="regular" THEN b>0 /\ b>=ThresholdRegular
                         ELSE b<0 /\ -b>ThresholdOverdraft
             rate == IF k="regular" THEN RegularRate ELSE OverdraftRate
             delta == IF eligible THEN Simple(Abs(b)*Scale+capital,1,rate) ELSE 0
             boundary == Daily \/ day=Months[MonthSlot(day)]
         IN OracleDays(history,day+1,last,k,base,earned+delta,
                      IF boundary THEN capital+pending+delta ELSE capital,
                      IF boundary THEN 0 ELSE pending+delta)

RECURSIVE Oracle(_,_,_,_,_,_)
Oracle(history,periods,k,base,capital,pending) ==
    IF Len(periods)=0 THEN <<>>
    ELSE LET p == Head(periods)
             result == OracleDays(history,p.lo,p.hi,k,base,0,capital,pending)
         IN <<RoundDiv(result.amount,Scale)>> \o Oracle(history,Tail(periods),k,base,result.capital,result.pending)

\* Separate bounded calendar table for expected dues. The quarter starts in January
\* within the fiscal quarter ending in February.
ExpectEnds == IF c="quarter" THEN <<33>> ELSE Months
RECURSIVE OraclePeriods(_,_,_,_)
OraclePeriods(j,prev,cutoff,sameDay) ==
    IF j>Len(ExpectEnds) THEN <<>>
    ELSE LET end == ExpectEnds[j]
             due == IF sameDay THEN end ELSE end+1
         IN IF due>cutoff THEN <<>>
            ELSE <<Interval(prev,end)>> \o OraclePeriods(j+1,end+1,cutoff,sameDay)
ExpectedPeriods == OraclePeriods(1,1,s.cut,c \in CurrentEnd)
ExpectedAmounts(k) == Oracle(s.history,ExpectedPeriods,k,0,0,0)
ExpectedAt(i,k) == ExpectedAmounts(k)[i]
FirstObserved == s.stage="observed" /\ s.run=1 /\ s.outcome#"versionSkipped"
AgainObserved == s.stage="observed" /\ s.run=2
HasExpected == Len(ExpectedPeriods)>0
At(i) == PostDate(ExpectedPeriods[i])
TypesMatch(rows,d,k,value) ==
    LET tx == ByKind(rows,d,k)
    IN IF value=0 THEN Len(tx)=0 ELSE Len(tx)=1 /\ tx[1].amount=value
BothMatch(i) == \A k \in InterestKinds : TypesMatch(s.ledger,At(i),k,ExpectedAt(i,k))
Mixed(i) == \A k \in InterestKinds : ExpectedAt(i,k)>0
ExpectedNet ==
    Sum([i \in DOMAIN ExpectedPeriods |->
         ExpectedAt(i,"regular")-ExpectedAt(i,"overdraft")-TaxOn(ExpectedAt(i,"regular"))])

SingleScenario == FirstObserved /\ Split /\ HasExpected /\
    (ExpectedAt(1,"regular")>0) # (ExpectedAt(1,"overdraft")>0)
SingleAbsent == ~SingleScenario
SingleKind == SingleScenario => BothMatch(1)

MixedEnd(sign) == FirstObserved /\ Split /\ HasExpected /\ Mixed(1) /\
    LET b == BalanceAt(s.history,ExpectedPeriods[1].hi)
    IN CASE sign="positive" -> b>0 [] sign="zero" -> b=0 [] OTHER -> b<0
MixedPositiveAbsent == ~MixedEnd("positive")
MixedZeroAbsent == ~MixedEnd("zero")
MixedNegativeAbsent == ~MixedEnd("negative")
MixedPositive == MixedEnd("positive") => BothMatch(1)
MixedZero == MixedEnd("zero") => BothMatch(1)
MixedNegative == MixedEnd("negative") => BothMatch(1)

NoEarlyScenario == FirstObserved /\ ~HasExpected
NoEarlyAbsent == ~NoEarlyScenario
NoEarlyPayment == NoEarlyScenario => Len(SelectSeq(s.ledger,Proper))=0 /\ s.balance=s.oldBalance

NetScenario == FirstObserved /\ Split /\ HasExpected /\
    \E i \in DOMAIN ExpectedPeriods : Mixed(i)
NetAbsent == ~NetScenario
NetEffect == NetScenario => s.balance-s.oldBalance=ExpectedNet

ChangeDatesScenario == FirstObserved /\ c \in {"withinMonth","sameDay","mixedZero"}
ChangeDatesAbsent == ~ChangeDatesScenario
UsesEndOfDay == ChangeDatesScenario => BothMatch(1)

ZeroControlScenario == FirstObserved /\ c="zero"
ZeroControlAbsent == ~ZeroControlScenario
ZeroBalanceNothing == ZeroControlScenario => BothMatch(1) /\ s.balance=s.oldBalance

GapScenario == FirstObserved /\ c="gap" /\ Len(ExpectedPeriods)=2 /\
    \A i \in DOMAIN s.history : s.history[i][1]<ExpectedPeriods[2].lo
GapAbsent == ~GapScenario
CarryAcrossQuietPeriod == GapScenario => BothMatch(2)

PivotScenario == AgainObserved /\ c \in PivotCases /\
    Len(SelectSeq(s.firstLedger,Proper))>0
PivotAbsent == ~PivotScenario
PivotCarriesBalance ==
    PivotScenario =>
      LET p == ExpectedPeriods[2]
          base == Total(s.firstLedger,"regular")-Total(s.firstLedger,"overdraft")
          normal == Oracle(s.history,<<p>>,"regular",base,0,0)[1]
          over == Oracle(s.history,<<p>>,"overdraft",base,0,0)[1]
      IN TypesMatch(s.ledger,At(2),"regular",normal) /\ TypesMatch(s.ledger,At(2),"overdraft",over)

CheckAll == \A i \in DOMAIN ExpectedPeriods : BothMatch(i)
YearScenario == FirstObserved /\ c \in {"year","alias"}
YearAbsent == ~YearScenario
CalendarYears == YearScenario => CheckAll

MonthScenario == FirstObserved /\ c \in {"gap","year","alias"}
MonthAbsent == ~MonthScenario
CalendarMonths == MonthScenario => CheckAll

QuarterScenario == FirstObserved /\ c="quarter"
QuarterAbsent == ~QuarterScenario
QuarterDates == QuarterScenario => CheckAll

InputsScenario(example) == FirstObserved /\ c=example
ThresholdAbsent == ~InputsScenario("threshold")
DailyAbsent == ~InputsScenario("daily")
Year365Absent == ~InputsScenario("year365")
ConfiguredThreshold == InputsScenario("threshold") => CheckAll
ConfiguredDaily == InputsScenario("daily") => CheckAll
ConfiguredYear365 == InputsScenario("year365") => CheckAll

NoRateScenario == FirstObserved /\ c="ratesZero" /\ HasExpected
NoRateAbsent == ~NoRateScenario
NoRateNoPosting == NoRateScenario => BothMatch(1) /\ s.balance=s.oldBalance

NoOdScenario == FirstObserved /\ c="noOverdraft" /\ HasExpected
NoOdAbsent == ~NoOdScenario
NoOverdraftControl == NoOdScenario => BothMatch(1) /\ s.balance-s.oldBalance=8

SeparateScenario == FirstObserved /\ c="rounding" /\ Mixed(1)
SeparateAbsent == ~SeparateScenario
SeparateRounding == SeparateScenario => BothMatch(1)

LegacyScenario == FirstObserved /\ c \in LegacyCases
LegacyAbsent == ~LegacyScenario
LegacySame ==
    LegacyScenario =>
      LET signed == CASE c="legacy" -> 8 [] c="legacyDebit" -> -16 [] OTHER -> -4
      IN /\ TypesMatch(s.ledger,At(1),"regular",Max(0,signed))
         /\ TypesMatch(s.ledger,At(1),"overdraft",Max(0,-signed))
         /\ s.balance-s.oldBalance=signed

Valid(rows) == SelectSeq(rows,Proper)
ReplayScenario == AgainObserved /\ c \notin (Corrections \cup PivotCases) /\
    s.history=Entries /\ Len(Valid(s.firstLedger))>0
ReplayAbsent == ~ReplayScenario
SameActiveIds ==
    {s.ledger[i].id : i \in {j \in DOMAIN s.ledger : Proper(s.ledger[j])}} =
    {s.firstLedger[i].id : i \in {j \in DOMAIN s.firstLedger : Proper(s.firstLedger[j])}}
ReplaySame ==
    ReplayScenario => SameActiveIds /\ s.balance=s.firstBalance /\
      \A k \in InterestKinds : Total(s.ledger,k)=Total(s.firstLedger,k)

BeforeAmount(k) == Oracle(Entries,ExpectedPeriods,k,0,0,0)[1]
ChangedOnly(k) == LET other == IF k="regular" THEN "overdraft" ELSE "regular"
                  IN /\ ExpectedAt(1,k)#BeforeAmount(k)
                     /\ ExpectedAt(1,other)=BeforeAmount(other) /\ BeforeAmount(other)>0
CorrectionScenario(k) ==
    /\ AgainObserved /\ c \in Corrections
    /\ ChangedOnly(k)
    /\ \A j \in InterestKinds : Len(ByKind(s.firstLedger,At(1),j))=1
Keeps(rows,old) == \E j \in DOMAIN rows : /\ rows[j].id=old.id
    /\ LiveTx(rows[j]) /\ rows[j].kind=old.kind /\ rows[j].amount=old.amount
Corrects(k) ==
    LET other == IF k="regular" THEN "overdraft" ELSE "regular"
        pastOther == ByKind(s.firstLedger,At(1),other)[1]
        pastChanged == ByKind(s.firstLedger,At(1),k)[1]
    IN /\ BothMatch(1) /\ Keeps(s.ledger,pastOther) /\ ~Keeps(s.ledger,pastChanged)
CreditCorrectionAbsent == ~CorrectionScenario("regular")
DebitCorrectionAbsent == ~CorrectionScenario("overdraft")
CreditCorrection == CorrectionScenario("regular") => Corrects("regular")
DebitCorrection == CorrectionScenario("overdraft") => Corrects("overdraft")

TaxFirstScenario == FirstObserved /\ c="taxInitial" /\ HasExpected /\ TaxOn(ExpectedAt(1,"regular"))>0
TaxFirstAbsent == ~TaxFirstScenario
TaxInitially == TaxFirstScenario => TypesMatch(s.ledger,At(1),"tax",TaxOn(ExpectedAt(1,"regular")))
TaxReplayScenario == FirstObserved /\ c="inheritedTax" /\
    LET older == ByKind(s.oldLedger,4,"tax")
    IN Len(older)=1 /\ TaxOn(ExpectedAt(1,"regular"))#older[1].amount
TaxReplayAbsent == ~TaxReplayScenario
TaxReplaced == TaxReplayScenario =>
    TypesMatch(s.ledger,4,"tax",TaxOn(ExpectedAt(1,"regular")))

ZeroCorrectionScenario == CorrectionScenario("regular") /\ ExpectedAt(1,"regular")=0
ZeroCorrectionAbsent == ~ZeroCorrectionScenario
ZeroCorrection == ZeroCorrectionScenario => Corrects("regular")

DueDatesScenario == FirstObserved /\ HasExpected /\ c \in {"positiveCorrection","mixedPositive"}
DueDatesAbsent == ~DueDatesScenario
OnlyDueDates == DueDatesScenario =>
    \A i \in DOMAIN s.ledger :
      Proper(s.ledger[i]) => \E j \in DOMAIN ExpectedPeriods : s.ledger[i].day=At(j)
VersionScenario == s.stage="observed" /\ c="versionConflict" /\ s.run=1 /\
    Len(s.history)>Len(Entries)
VersionAbsent == ~VersionScenario
StaleWriteSkipped == VersionScenario =>
    /\ s.outcome="versionSkipped" /\ Len(Valid(s.ledger))=0
    /\ s.balance=BalanceAt(s.history,s.cut)
=============================================================================
