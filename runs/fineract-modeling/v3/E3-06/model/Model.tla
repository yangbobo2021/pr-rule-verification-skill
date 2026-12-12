---- MODULE Model ----
EXTENDS Integers, Sequences, FiniteSets

VARIABLES scenario, st
vars == <<scenario, st>>

Cases == {"positive", "negative", "posNeg", "negPos", "zeroEnd", "sameDay",
          "zeroOnly", "rounding", "threshold", "empty", "monthCarry",
          "yearCross", "quarter", "anniversary", "dailyCompound", "monthlyCompound",
          "average", "beforeDue", "monthNumber", "annualCompound",
          "sameBusinessDay", "correctPos", "correctNeg", "zeroCorrection",
          "legacyPos", "legacyNeg", "legacyMixed", "legacyGL", "noOverdraft",
          "taxNew", "taxOld", "linkedTransfer", "pivotCarry", "pivotGL",
          "zeroRates"}

Scale == 1000
Abs(x) == IF x < 0 THEN -x ELSE x
Min(a,b) == IF a < b THEN a ELSE b
Max(a,b) == IF a > b THEN a ELSE b
Sign(x) == IF x < 0 THEN -1 ELSE 1
Round(a,b) ==
    LET x == Abs(a)
        q == x \div b
        r == x % b
    IN Sign(a) * (q + IF 2*r > b \/ (2*r = b /\ q % 2 = 1) THEN 1 ELSE 0)

Ordinary == "regular"
Overdraft == "overdraft"
Kinds == {Ordinary, Overdraft}
Deposit == "deposit"
Withdraw == "withdraw"
Tax == "tax"
Row(d,a,k) ==
    [id |-> 0, date |-> d, submitted |-> d, amount |-> a, kind |-> k, source |-> "customer",
     live |-> TRUE, running |-> 0, od |-> 0, linked |-> FALSE]
Customer(d,a) == Row(d,Abs(a), IF a < 0 THEN Withdraw ELSE Deposit)
InterestRow(d,a,business) ==
    [Row(d,Abs(a),IF a < 0 THEN Overdraft ELSE Ordinary) EXCEPT !.submitted = business]
Delta(t) ==
    IF t.kind \in {Deposit,Ordinary} THEN t.amount ELSE -t.amount
IsInterest(t) == t.kind \in Kinds
RECURSIVE Sum(_)
Sum(s) == IF Len(s) = 0 THEN 0 ELSE Head(s) + Sum(Tail(s))
Net(xs) == Sum([i \in 1..Len(xs) |-> IF xs[i].live THEN Delta(xs[i]) ELSE 0])
Total(xs,k) == Sum([i \in 1..Len(xs) |->
                     IF xs[i].live /\ xs[i].kind = k THEN xs[i].amount ELSE 0])
NetInterest(xs) == Total(xs,Ordinary) - Total(xs,Overdraft)

\* Day 1 = 2024-11-01. The final boundary is July 1, 2026.
MonthStarts == <<1,31,62,93,121,152,182,213,243,274,305,335,
                 366,396,427,458,486,517,547,578,608>>
MonthIndex(d) == CHOOSE i \in 1..(Len(MonthStarts)-1) :
                    MonthStarts[i] <= d /\ d < MonthStarts[i+1]
Month(d) == ((MonthIndex(d)+9) % 12) + 1
MonthEnd(d) == MonthStarts[MonthIndex(d)+1]-1
YearEnd(d) == IF d < 62 THEN 61 ELSE IF d < 427 THEN 426 ELSE 791
QuarterEnd(d) ==
    CHOOSE e \in {61,151,242,334,426,516,607} :
      d < e /\ ~\E x \in {61,151,242,334,426,516,607} : d < x /\ x < e

Activation(c) ==
    CASE c \in {"yearCross","monthNumber"} -> 59
      [] c = "annualCompound" -> 31
      [] c = "monthlyCompound" -> 93
      [] c = "quarter" -> 30
      [] c = "anniversary" -> 76
      [] OTHER -> 118
FirstDay(c) ==
    CASE c \in {"monthCarry","pivotCarry","pivotGL","yearCross","monthlyCompound"} -> 152
      [] c = "monthNumber" -> 427
      [] c = "annualCompound" -> 93
      [] c = "quarter" -> 62
      [] c = "anniversary" -> 107
      [] c \in {"correctPos","correctNeg","zeroCorrection","taxOld","beforeDue"} -> 120
      [] OTHER -> 121
Runs(c) ==
    IF c \in {"positive","negative","posNeg","negPos","legacyNeg","correctPos",
              "correctNeg","zeroCorrection","taxOld","pivotCarry","pivotGL","sameBusinessDay"} THEN 2 ELSE 1
DueDay(c,r) ==
    IF r = 1 /\ c \in {"pivotCarry","pivotGL"} THEN 121
    ELSE IF c = "sameBusinessDay" THEN 121
    ELSE IF r = 2 /\ c = "pivotCarry" THEN 152
    ELSE IF r = 2 /\ c = "pivotGL" THEN 152
    ELSE FirstDay(c)+r-1
CurrentEnd(c) == c \in {"correctPos","correctNeg","zeroCorrection","taxOld","threshold"}
AllowOD(c) == c # "noOverdraft"
Receivable(c) == c \notin {"legacyPos","legacyNeg","legacyMixed","legacyGL","noOverdraft"}
Journal(c) == c \notin {"legacyPos","legacyNeg","legacyMixed","noOverdraft"}
Pivot(c,r) == c \in {"pivotCarry","pivotGL"} /\ r = 2
WithTax(c) == c \in {"taxNew","taxOld"}
TaxAmount(a) == Round(a * 10, 100)
Rate(c,k) ==
    IF c = "zeroRates" THEN 0
    ELSE IF c = "dailyCompound" THEN 90
    ELSE IF c \in {"monthlyCompound","annualCompound"} /\ k = Ordinary THEN 60
    ELSE IF c = "rounding" THEN IF k = Ordinary THEN 18 ELSE 36
    ELSE IF k = Ordinary THEN 12 ELSE IF AllowOD(c) THEN 21 ELSE 0
YearDays(c) == IF c \in {"threshold","rounding","quarter"} THEN 360 ELSE 365
Threshold(c,k) ==
    IF c = "threshold" THEN IF k = Ordinary THEN 12000 ELSE 10000 ELSE 0
Comp(c) ==
    CASE c = "dailyCompound" -> "daily"
      [] c \in {"monthlyCompound","linkedTransfer"} -> "monthly"
      [] OTHER -> "annual"
Average(c) == c = "average"
PostEnd(c,d) ==
    CASE c = "quarter" -> QuarterEnd(d)
      [] c = "anniversary" -> IF d = 76 THEN 106 ELSE 137
      [] OTHER -> MonthEnd(d)
CompEnd(c,d) == IF Comp(c) = "monthly" THEN MonthEnd(d) ELSE YearEnd(d)
RECURSIVE Periods(_,_,_)
Periods(c,d,today) ==
    IF d > today THEN <<>>
    ELSE LET e == PostEnd(c,d)
             p == [start |-> d, end |-> e, post |-> e + IF CurrentEnd(c) THEN 0 ELSE 1]
         IN <<p>> \o Periods(c,e+1,today)
RECURSIVE CompIntervals(_,_,_)
CompIntervals(c,d,e) ==
    IF d > e THEN <<>>
    ELSE LET n == IF Comp(c) = "daily" THEN e ELSE Min(CompEnd(c,d),e)
         IN <<[start |-> d,end |-> n]>> \o CompIntervals(c,n+1,e)

Seed(c) ==
    CASE c = "empty" -> <<>>
      [] c = "zeroOnly" -> <<Customer(118,12000),Customer(118,-12000)>>
      [] c = "rounding" -> <<Customer(118,3000),Customer(119,-3500),Customer(120,500)>>
      [] c = "threshold" -> <<Customer(118,12000),Customer(119,-22000)>>
      [] c \in {"negative","legacyNeg","legacyGL"} -> <<Customer(118,-10000)>>
      [] c \in {"posNeg","legacyMixed","correctNeg"} -> <<Customer(118,12000),Customer(119,-22000)>>
      [] c \in {"negPos","correctPos","pivotGL"} -> <<Customer(118,-10000),Customer(119,22000)>>
      [] c = "zeroEnd" -> <<Customer(118,12000),Customer(119,-22000),Customer(120,10000)>>
      [] c = "zeroCorrection" -> <<Customer(118,-10000),Customer(120,12000)>>
      [] c = "sameDay" -> <<Customer(118,12000),Customer(118,-22000),Customer(119,22000)>>
      [] c = "monthNumber" -> <<Customer(59,12000),Customer(63,-22000),Customer(394,22000)>>
      [] c = "yearCross" -> <<Customer(59,12000),Customer(63,-22000),
                              Customer(92,22000),Customer(93,-22000)>>
      [] c = "quarter" -> <<Customer(30,12000),Customer(32,-22000)>>
      [] c = "anniversary" -> <<Customer(76,-10000),Customer(92,22000),Customer(95,-22000)>>
      [] c = "dailyCompound" -> <<Customer(118,-5165),Customer(120,15103)>>
      [] c = "average" -> <<Customer(118,-10000),Customer(120,22000)>>
      [] c = "monthlyCompound" -> <<Customer(93,18000),Customer(121,-30000)>>
      [] c = "annualCompound" -> <<Customer(31,18000),Customer(62,-30000)>>
      [] c = "linkedTransfer" -> <<Customer(118,12000),
                            [Customer(121,12) EXCEPT !.source = "incomingInterest"]>>
      [] c = "taxOld" ->
            LET a == Round(20000 * 12 * 3, 36500)
            IN <<Customer(118,20000),InterestRow(120,a,120),Row(120,TaxAmount(a),Tax)>>
      [] OTHER -> <<Customer(118,20000)>>

\* Same-day customer activity after a scheduled current-period-end posting.
Extra(c) == CASE c = "correctPos" -> Customer(120,10000)
              [] c = "correctNeg" -> Customer(120,-10000)
              [] c = "zeroCorrection" -> Customer(120,-1000)
              [] c = "taxOld" -> Customer(120,10000)
              [] c = "pivotGL" -> Customer(122,10000)
              [] OTHER -> Customer(120,0)

FirstI(indices) ==
    IF indices = {} THEN 0 ELSE CHOOSE i \in indices : \A q \in indices : i <= q
LastI(indices) ==
    IF indices = {} THEN 0 ELSE CHOOSE i \in indices : \A q \in indices : i >= q

Before(xs,i,j) ==
    LET a == xs[i]
        b == xs[j]
    IN a.date < b.date
       \/ (a.date = b.date /\
           (a.submitted < b.submitted \/ (a.submitted = b.submitted /\ i < j)))
RECURSIVE SortIndices(_,_)
SortIndices(xs,indices) ==
    IF indices = {} THEN <<>>
    ELSE LET i == CHOOSE j \in indices : \A k \in indices \ {j} : Before(xs,j,k)
         IN <<i>> \o SortIndices(xs,indices \ {i})
Sorted(xs) == SortIndices(xs,1..Len(xs))

ODAmount(t,b,next) ==
    IF b < 0 THEN IF Delta(t) >= 0 THEN Min(t.amount,-b) ELSE t.amount
    ELSE IF next < 0 THEN -next ELSE 0
RECURSIVE Rebalance(_,_,_)
Rebalance(xs,order,balance) ==
    IF Len(order) = 0 THEN xs
    ELSE LET i == Head(order)
             t == xs[i]
             b == balance + IF t.live THEN Delta(t) ELSE 0
             od == ODAmount(t,balance,b)
             updated == [t EXCEPT !.running = b, !.od = od]
             revised ==
                 IF ~t.live THEN [xs EXCEPT ![i].running = 0]
                 ELSE IF t.id # 0 /\ t.od # od THEN
                       [xs EXCEPT ![i].live = FALSE, ![i].running = 0]
                       \o <<[updated EXCEPT !.id = 0]>>
                 ELSE [xs EXCEPT ![i] = updated]
         IN Rebalance(revised,Tail(order),b)
Recalc(xs,balance) == Rebalance(xs,Sorted(xs),balance)
StoreRows(work,today) ==
    LET new == SelectSeq(work,LAMBDA t : t.id # 0 \/ t.amount # 0)
        next == Max(0, LastI({t.id : t \in {new[i] : i \in 1..Len(new)}}))
        assigned == [i \in 1..Len(new) |->
                         IF new[i].id # 0 THEN new[i]
                         ELSE [new[i] EXCEPT !.id = next+i, !.submitted = IF today = 0 THEN @ ELSE today]]
        order == Sorted(assigned)
    IN [i \in 1..Len(order) |-> assigned[order[i]]]
InitialRows(c) == StoreRows(Recalc(Seed(c),0),0)
ActiveAt(xs,k,d) ==
    {xs[i] : i \in {n \in 1..Len(xs) : xs[n].live /\ xs[n].kind = k /\ xs[n].date = d}}
Effective(xs) ==
    {<<t.id,t.date,t.kind,t.amount>> :
          t \in {xs[i] : i \in {j \in 1..Len(xs) : xs[j].live /\ IsInterest(xs[j])}}}
Matches(xs,k,d,a) ==
    LET ts == ActiveAt(xs,k,d)
    IN IF a = 0 THEN ts = {} ELSE Cardinality(ts) = 1 /\ \A t \in ts : t.amount = a
Latest(xs) == LastI({t.date : t \in {xs[i] : i \in {j \in 1..Len(xs) : xs[j].live /\ IsInterest(xs[j])}}})

\* Scheduler DTO selection and the pivot assembler.
Load(c,r,xs,posted,today) ==
    LET rowset == SelectSeq(xs,LAMBDA t : ~Pivot(c,r) \/ t.date >= Max(posted,Activation(c)))
        pin == IF Pivot(c,r) /\ posted # 0 THEN
                    FirstI({i \in 1..Len(rowset) : rowset[i].live /\ IsInterest(rowset[i])})
               ELSE 0
        hasRows == Len(rowset) # 0
        trimmed == IF Pivot(c,r) /\ posted # 0 THEN
                     IF pin = 0 THEN <<>> ELSE SubSeq(rowset,pin+1,Len(rowset))
                   ELSE rowset
    IN [participates |-> hasRows /\ posted <= today-1 /\
                          (Rate(c,Ordinary) # 0 \/ (AllowOD(c) /\ Rate(c,Overdraft) # 0)),
        rows |-> trimmed,
        opening |-> IF pin # 0 THEN rowset[pin].running ELSE 0,
        start |-> IF Pivot(c,r) /\ posted # 0 THEN posted ELSE Activation(c)]

\* Raw rows keep the full non-interest history's next dated row.
DailySpans(xs,today) ==
    LET order == SelectSeq(Sorted(xs),LAMBDA i : xs[i].live /\ ~IsInterest(xs[i]))
    IN [i \in 1..Len(order) |->
         LET t == xs[order[i]]
             rawEnd == IF i < Len(order) THEN xs[order[i+1]].date-1 ELSE today
         IN [t |-> t,start |-> t.date,end |-> Max(t.date,rawEnd),count |-> rawEnd-t.date+1]]
Within(d,start,end) == start <= d /\ d <= end
Overlap(a,b) == Within(b.start,a.start,a.end) \/ Within(b.end,a.start,a.end)

BoundedBalance(c,s,p,opening) ==
    IF s.start < p.start THEN opening
    ELSE IF s.t.kind = Deposit THEN opening + s.t.amount
    ELSE IF s.t.kind = Withdraw THEN
      IF opening < 0 /\ AllowOD(c) THEN s.t.running
      ELSE IF opening > 0 \/ AllowOD(c) THEN opening-s.t.amount ELSE s.t.running
    ELSE opening

FullBalance(s,opening) ==
    IF s.t.kind \in {Deposit,Withdraw} THEN s.t.running
    ELSE opening

RECURSIVE SpanPieces(_,_,_,_)
SpanPieces(c,spans,p,balance) ==
    IF Len(spans) = 0 THEN [items |-> <<>>,close |-> balance]
    ELSE LET s == Head(spans)
             contained == Within(s.start,p.start,p.end) /\ Within(s.end,p.start,p.end)
             intersect == Overlap(s,p)
             b == IF contained THEN FullBalance(s,balance)
                  ELSE IF intersect THEN BoundedBalance(c,s,p,balance) ELSE balance
             lo == IF contained THEN s.start ELSE Max(s.start,p.start)
             hi == IF contained THEN s.end ELSE Min(s.end,p.end)
             n == IF contained THEN s.count ELSE hi-lo+1
             rest == SpanPieces(c,Tail(spans),p,b)
         IN IF contained \/ intersect THEN
              [items |-> <<[start |-> lo,end |-> lo+n-1,count |-> n, balance |-> b]>> \o rest.items,
               close |-> rest.close]
            ELSE rest

BuildOne(c,spans,p,balance,k,today) ==
    IF Len(spans) = 0 THEN [items |-> <<>>,close |-> balance]
    ELSE LET made == SpanPieces(c,spans,p,balance)
             until == Min(today,p.end)
             pieces == IF Len(made.items) # 0 THEN made.items
                       ELSE <<[start |-> p.start,end |-> until,count |-> until-p.start+1,balance |-> balance]>>
             linked == \E i \in 1..Len(spans) :
                            spans[i].t.linked /\ spans[i].t.date = p.end+1
         IN [items |-> IF balance = 0 /\ made.close = 0 THEN <<>>
                       ELSE <<[p |-> p,k |-> k,parts |-> pieces,transfer |-> linked]>>,
             close |-> made.close]

RECURSIVE BuildPeriods(_,_,_,_,_)
BuildPeriods(c,spans,ps,balance,today) ==
    IF Len(ps) = 0 THEN <<>>
    ELSE LET p == Head(ps)
             split == AllowOD(c) /\ Receivable(c)
             matched == SelectSeq(spans,LAMBDA t : Month(t.start) = Month(p.start))
             pos == SelectSeq(matched,LAMBDA t : t.t.running > 0)
             neg == SelectSeq(matched,LAMBDA t : t.t.running < 0)
             nonzero == SelectSeq(matched,LAMBDA t : t.t.running # 0)
             odFirst == IF Len(nonzero) = 0 THEN FALSE ELSE Head(nonzero).t.running < 0
             primary == IF ~split THEN spans ELSE IF odFirst THEN neg ELSE pos
             other == IF ~split THEN <<>> ELSE IF odFirst THEN pos ELSE neg
             a == BuildOne(c,primary,p,balance,IF split /\ odFirst THEN Overdraft ELSE Ordinary,today)
             b == BuildOne(c,other,p,a.close,IF odFirst THEN Ordinary ELSE Overdraft,today)
         IN a.items \o b.items \o BuildPeriods(c,spans,Tail(ps),b.close,today)

\* Rates are whole annual percentages and the arithmetic below uses sub-cents.
RateTerm(c,b,n,k) ==
    LET den == 100*YearDays(c)
        a == Abs(b)*Rate(c,k)
    IN Sign(b) * Sign(n) * ((a \div den)*Abs(n) + Round((a % den)*Abs(n),den))
Eligible(c,b,k) ==
    IF k = Ordinary THEN b >= Threshold(c,k)*Scale
    ELSE b < -Threshold(c,k)*Scale
Simple(c,b,n) ==
    LET k == IF b < 0 THEN Overdraft ELSE Ordinary
    IN IF Eligible(c,b,k) THEN RateTerm(c,b,n,k) ELSE 0
RECURSIVE DailyGrowth(_,_,_,_)
DailyGrowth(c,b,n,k) ==
    IF n = 0 THEN 0
    ELSE LET a == RateTerm(c,b,1,k) IN a + DailyGrowth(c,b+a,n-1,k)
CompDaily(c,b,n) ==
    LET k == IF b < 0 THEN Overdraft ELSE Ordinary
    IN IF Eligible(c,b,k) THEN DailyGrowth(c,b,Max(0,n),k) ELSE 0

\* EndOfDayBalance.upTo and compounding period selection.
CompPieces(c,parts,q,today) ==
    LET used == SelectSeq(parts,LAMBDA x :
          Within(x.start,q.start,q.end) \/ Overlap(x,q) \/ Comp(c) = "daily")
    IN [i \in 1..Len(used) |->
          LET x == used[i]
              hi == IF Within(x.start,q.start,q.end) \/ Overlap(x,q) THEN q.end ELSE today
          IN [b |-> Scale*x.balance,
              n |-> Min(x.end,Min(hi,today))-Max(x.start,q.start)+1]]

RECURSIVE DailyPieces(_,_,_)
DailyPieces(c,pieces,carry) ==
    IF Len(pieces) = 0 THEN 0
    ELSE LET x == Head(pieces)
             a == CompDaily(c,x.b+carry,x.n)
         IN a+DailyPieces(c,Tail(pieces),carry+a)

PieceInterest(c,pieces,carry) ==
    IF Comp(c) = "daily" THEN DailyPieces(c,pieces,carry)
    ELSE IF Average(c) THEN
      LET count == Sum([i \in 1..Len(pieces) |-> pieces[i].n])
          cum == Sum([i \in 1..Len(pieces) |-> (pieces[i].b+carry)*pieces[i].n])
      IN IF count > 0 /\ cum # 0 THEN Simple(c,Round(cum,count),count) ELSE 0
    ELSE Sum([i \in 1..Len(pieces) |-> Simple(c,pieces[i].b+carry,pieces[i].n)])

RECURSIVE CalcComp(_,_,_,_,_,_)
CalcComp(c,parts,quanta,today,compounded,uncompounded) ==
    IF Len(quanta) = 0 THEN [result |-> 0,comp |-> compounded,uncomp |-> uncompounded]
    ELSE LET q == Head(quanta)
             a == PieceInterest(c,CompPieces(c,parts,q,today),compounded)
             cap == Comp(c) = "daily" \/ CompEnd(c,q.start) = q.end
             tail == CalcComp(c,parts,Tail(quanta),today,
                         IF cap THEN compounded+uncompounded+a ELSE compounded,
                         IF cap THEN 0 ELSE uncompounded+a)
         IN [tail EXCEPT !.result = @+a]

RECURSIVE CalcPeriods(_,_,_,_,_)
CalcPeriods(c,pieces,today,comp,uncomp) ==
    IF Len(pieces) = 0 THEN <<>>
    ELSE LET x == Head(pieces)
             q == CompIntervals(c,x.p.start,x.p.end)
             calc == CalcComp(c,x.parts,q,today,comp,uncomp)
         IN <<[d |-> x.p.post,k |-> x.k,amount |-> Round(calc.result,Scale),transfer |-> x.transfer]>>
                \o CalcPeriods(c,Tail(pieces),today,calc.comp,calc.uncomp)

RECURSIVE Apply(_,_,_,_,_)
Apply(c,ls,xs,taxes,today) ==
    IF Len(ls) = 0 THEN xs
    ELSE LET x == Head(ls)
             match == FirstI({i \in 1..Len(xs) :
                xs[i].live /\ IsInterest(xs[i]) /\ xs[i].date = x.d /\
                (~AllowOD(c) \/ xs[i].kind = x.k)})
             tax == FirstI({i \in taxes : xs[i].date = x.d})
             change == IF match = 0 THEN TRUE ELSE xs[match].amount #
                          (IF xs[match].kind = Ordinary THEN x.amount ELSE -x.amount)
             apply == x.d <= today /\ change
             reversed == IF apply /\ match # 0 THEN
                           IF tax = 0 THEN [xs EXCEPT ![match].live = FALSE]
                           ELSE [xs EXCEPT ![match].live = FALSE, ![tax].live = FALSE]
                         ELSE xs
             \* The batch mapper supplies a tax group with null associations.
             revised == IF apply THEN reversed \o <<InterestRow(x.d,x.amount,today)>> ELSE xs
         IN Apply(c,Tail(ls),revised,taxes,today)

Plan(c,r,xs,posted,today) ==
    LET loaded == Load(c,r,xs,posted,today)
        balanced == Recalc(loaded.rows,loaded.opening)
        slices == BuildPeriods(c,DailySpans(balanced,today),
                                   Periods(c,loaded.start,today),loaded.opening,today)
        due == CalcPeriods(c,slices,today,0,0)
        taxes == {i \in 1..Len(balanced) : balanced[i].live /\ balanced[i].kind = Tax}
        adjusted == Apply(c,due,balanced,taxes,today)
    IN IF ~loaded.participates THEN
         [rows |-> <<>>, opening |-> loaded.opening, participates |-> FALSE, transfers |-> {}]
       ELSE
         [rows |-> IF adjusted = balanced THEN adjusted ELSE Recalc(adjusted,loaded.opening),
          opening |-> loaded.opening, participates |-> TRUE,
          transfers |-> {due[i].d : i \in {j \in 1..Len(due) : due[j].transfer}}]

Fresh(work) == {i \in 1..Len(work) : work[i].id = 0 /\ work[i].amount # 0}
MergeHistory(c,r,xs,work,today) ==
    LET touched == {t.id : t \in {work[i] : i \in 1..Len(work)}}
        prior == IF Pivot(c,r) THEN SelectSeq(xs,LAMBDA t : t.id \notin touched) ELSE <<>>
    IN StoreRows(prior \o work,today)
Outcome(c,r,p) ==
    IF ~p.participates THEN "readSkip"
    ELSE IF Fresh(p.rows) = {} THEN "noInsert"
    ELSE IF Journal(c) /\
       (Pivot(c,r) \/ (~Receivable(c) /\
          \E i \in Fresh(p.rows) : p.rows[i].kind = Overdraft))
    THEN "rollback" ELSE "committed"

\* Independent ledger-day expectation, including interest from earlier periods already in the input.
RealBalance(xs,p,d) ==
    Sum([i \in 1..Len(xs) |->
         LET t == xs[i]
         IN IF t.live /\ t.date <= d /\
               (t.kind \in {Deposit,Withdraw} \/ t.date < p.post)
            THEN Delta(t) ELSE 0])
IsPrincipal(k,b) == IF k = Ordinary THEN b > 0 ELSE b < 0
RealPart(c,xs,p,d,k,comp) ==
    LET b == RealBalance(xs,p,d)
    IN IF IsPrincipal(k,b) THEN
         LET v == Scale*b+comp
         IN IF Eligible(c,v,k) THEN RateTerm(c,v,1,k) ELSE 0
       ELSE 0
RECURSIVE RealQuanta(_,_,_,_,_,_)
RealQuanta(c,xs,p,qs,k,saved) ==
    IF Len(qs) = 0 THEN [result |-> 0,carry |-> saved]
    ELSE LET q == Head(qs)
             days == q.end-q.start+1
             chosen == {d \in q.start..q.end : IsPrincipal(k,RealBalance(xs,p,d))}
             avg == IF chosen = {} THEN 0 ELSE
                    Round(Sum([i \in 1..days |->
                         LET d == q.start+i-1
                         IN IF d \in chosen THEN Scale*RealBalance(xs,p,d) ELSE 0]),
                         Cardinality(chosen)) + saved.comp
             amt == IF Average(c) THEN
                       IF chosen # {} /\ Eligible(c,avg,k) THEN RateTerm(c,avg,Cardinality(chosen),k) ELSE 0
                    ELSE Sum([i \in 1..days |->
                           RealPart(c,xs,p,q.start+i-1,k,saved.comp)])
             cap == Comp(c) = "daily" \/ CompEnd(c,q.start) = q.end
             carry == IF cap THEN [comp |-> saved.comp+saved.uncomp+amt,uncomp |-> 0]
                      ELSE [saved EXCEPT !.uncomp = @+amt]
             next == RealQuanta(c,xs,p,Tail(qs),k,carry)
         IN [next EXCEPT !.result = @+amt]

RealIntervals(c,p) ==
    IF Comp(c) = "daily" THEN
       [i \in 1..(p.end-p.start+1) |-> [start |-> p.start+i-1,end |-> p.start+i-1]]
    ELSE CompIntervals(c,p.start,p.end)

RECURSIVE Ideal(_,_,_,_,_,_)
Ideal(c,xs,periods,today,positive,negative) ==
    IF Len(periods) = 0 THEN <<>>
    ELSE LET p == Head(periods)
         IN IF p.post > today THEN <<>>
            ELSE LET q == RealIntervals(c,p)
                     a == RealQuanta(c,xs,p,q,Ordinary,positive)
                     b == RealQuanta(c,xs,p,q,Overdraft,negative)
                     tail == Ideal(c,xs,Tail(periods),today,a.carry,b.carry)
                 IN <<[p |-> p, pos |-> Round(a.result,Scale), neg |-> -Round(b.result,Scale),
                        legacy |-> Round(a.result+b.result,Scale)]>> \o tail
IdealFor(c,xs,today) ==
    Ideal(c,xs,Periods(c,Activation(c),today),today,
               [comp |-> 0,uncomp |-> 0],[comp |-> 0,uncomp |-> 0])

Init ==
    /\ scenario \in Cases
    /\ LET xs == InitialRows(scenario)
       IN st = [phase |-> "ready",r |-> 1, rows |-> xs, balance |-> Net(xs),
                posted |-> Latest(xs), prior |-> xs, initial |-> xs,
                priorBalance |-> Net(xs), status |-> "initial", transfers |-> {}]
Run ==
    /\ st.phase = "ready"
    /\ LET today == DueDay(scenario,st.r)
           p == Plan(scenario,st.r,st.rows,st.posted,today)
           outcome == Outcome(scenario,st.r,p)
           work == p.rows
           rows == IF outcome = "committed"
                   THEN MergeHistory(scenario,st.r,st.rows,work,today) ELSE st.rows
           last == Latest(rows)
       IN st' = [st EXCEPT !.phase = "observed", !.prior = st.rows, !.priorBalance = st.balance,
                   !.rows = rows, !.status = outcome, !.transfers = p.transfers,
                   !.balance = IF outcome # "committed" THEN st.balance
                               ELSE IF Pivot(scenario,st.r) THEN p.opening+Net(work) ELSE Net(work),
                   !.posted = IF outcome # "committed" THEN st.posted
                               ELSE IF last = 0 THEN today ELSE last]
    /\ UNCHANGED scenario
Repeat ==
    /\ st.phase = "observed"
    /\ st.r < Runs(scenario)
    /\ LET extra == Extra(scenario)
           rows == IF extra.amount = 0 THEN st.rows
                   ELSE StoreRows(Recalc(st.rows \o <<extra>>,0),Max(extra.date,DueDay(scenario,st.r)))
       IN st' = [st EXCEPT !.phase = "ready", !.r = @+1,
                   !.rows = rows, !.balance = IF extra.amount = 0 THEN st.balance ELSE Net(rows)]
    /\ UNCHANGED scenario
Stop ==
    /\ st.phase = "observed"
    /\ st.r = Runs(scenario)
    /\ st' = [st EXCEPT !.phase = "done"]
    /\ UNCHANGED scenario
Done == st.phase = "done" /\ UNCHANGED vars
Next == Run \/ Repeat \/ Stop \/ Done

TypeRow(t) ==
    /\ t.id \in 1..1000
    /\ t.date \in 1..460
    /\ t.submitted \in 0..460
    /\ t.amount \in 0..150000
    /\ t.kind \in Kinds \cup {Deposit,Withdraw,Tax}
    /\ t.live \in BOOLEAN
    /\ t.running \in Int
    /\ t.od \in 0..200000
    /\ t.source \in {"customer","incomingInterest"}
    /\ t.linked \in BOOLEAN
TypeSeq(s) == Len(s) <= 50 /\ \A i \in 1..Len(s) : TypeRow(s[i])
TypeOK ==
    /\ scenario \in Cases
    /\ st.phase \in {"ready","observed","done"}
    /\ st.r \in 1..Runs(scenario)
    /\ TypeSeq(st.rows) /\ TypeSeq(st.prior) /\ TypeSeq(st.initial)
    /\ st.status \in {"initial","readSkip","noInsert","rollback","committed"}
    /\ st.posted \in 0..460
    /\ st.balance \in Int /\ st.priorBalance \in Int
    /\ st.transfers \subseteq 1..460

Observed == st.phase = "observed"
When(c,n) == Observed /\ scenario = c /\ st.r = n
FirstIn(cs) == Observed /\ scenario \in cs /\ st.r = 1
Today == DueDay(scenario,st.r)
Expected == IdealFor(scenario,st.prior,Today)
AtStart(rs,d) == SelectSeq(rs,LAMBDA x : x.p.start = d)
ExpectedTax == IF WithTax(scenario) THEN
                  Sum([i \in 1..Len(Expected) |-> TaxAmount(Expected[i].pos)])
               ELSE Total(st.prior,Tax)
SplitRows(rs) ==
    \A i \in 1..Len(rs) :
       LET x == rs[i]
       IN Matches(st.rows,Ordinary,x.p.post,x.pos) /\
          Matches(st.rows,Overdraft,x.p.post,x.neg)
LegacyRows(rs) ==
    \A i \in 1..Len(rs) :
       LET x == rs[i]
       IN Matches(st.rows,Ordinary,x.p.post,Max(0,x.legacy)) /\
          Matches(st.rows,Overdraft,x.p.post,Max(0,-x.legacy))
DueSet(rs) == {rs[i].p.post : i \in 1..Len(rs)}
OnlyDueRows(rs) ==
    \A i \in 1..Len(st.rows) :
       LET t == st.rows[i]
       IN (t.live /\ IsInterest(t)) => t.date \in DueSet(rs)
NetExpected(split) ==
    Sum([i \in 1..Len(Expected) |->
        IF split THEN Expected[i].pos-Expected[i].neg ELSE Expected[i].legacy])
BaseBeforeInterest == Net(st.prior)-NetInterest(st.prior)+Total(st.prior,Tax)
LedgerEffect(split) ==
    st.balance = BaseBeforeInterest + NetExpected(split) - ExpectedTax
ChangeCases == {"correctPos","correctNeg","zeroCorrection","taxOld"}
CorrectionExpected == Head(IdealFor(scenario,st.initial,Today))
CorrectionNow == Head(Expected)
ChangedOne(k) ==
    IF ~Observed \/ st.r # 2 \/ scenario \notin ChangeCases THEN FALSE
    ELSE LET old == CorrectionExpected
             now == CorrectionNow
         IN IF k = Ordinary THEN old.pos # now.pos /\ old.neg = now.neg
            ELSE old.neg # now.neg /\ old.pos = now.pos
Ids(xs,k,d) == {t.id : t \in ActiveAt(xs,k,d)}
OnlyAffected(k) ==
    LET p == CorrectionNow
        other == IF k = Ordinary THEN Overdraft ELSE Ordinary
        oldChanged == Ids(st.prior,k,p.p.post)
        oldUntouched == Ids(st.prior,other,p.p.post)
    IN /\ oldChanged # {}
       /\ oldChanged \cap Ids(st.rows,k,p.p.post) = {}
       /\ oldUntouched = Ids(st.rows,other,p.p.post)
       /\ SplitRows(<<p>>)

PurePositiveUnreached == ~(When("positive",1) /\ Head(Expected).pos > 0)
PurePositive == PurePositiveUnreached \/ (SplitRows(Expected) /\ OnlyDueRows(Expected))
PureNegativeUnreached == ~(When("negative",1) /\ Head(Expected).neg > 0)
PureNegative == PureNegativeUnreached \/ (SplitRows(Expected) /\ OnlyDueRows(Expected))
EndPositiveUnreached == ~(When("negPos",1) /\
    Head(Expected).pos > 0 /\ Head(Expected).neg > 0 /\
    RealBalance(st.prior,Head(Expected).p,Head(Expected).p.end) > 0)
EndPositive == EndPositiveUnreached \/ (SplitRows(Expected) /\ OnlyDueRows(Expected))
EndNegativeUnreached == ~(When("posNeg",1) /\ Head(Expected).pos > 0 /\ Head(Expected).neg > 0)
EndNegative == EndNegativeUnreached \/ (SplitRows(Expected) /\ OnlyDueRows(Expected))
EndZeroUnreached == ~(When("zeroEnd",1) /\ Head(Expected).pos > 0 /\ Head(Expected).neg > 0 /\
                         RealBalance(st.prior,Head(Expected).p,Head(Expected).p.end) = 0)
EndZero == EndZeroUnreached \/ (SplitRows(Expected) /\ OnlyDueRows(Expected))
SameDayUnreached == ~FirstIn({"sameDay","zeroOnly"})
SameDay == SameDayUnreached \/ SplitRows(Expected)
RoundSeparatelyUnreached == ~(When("rounding",1) /\
                         Head(Expected).pos - Head(Expected).neg # Head(Expected).legacy)
RoundSeparately == RoundSeparatelyUnreached \/ (SplitRows(Expected) /\ LedgerEffect(TRUE))
ThresholdUnreached == ~When("threshold",1)
ThresholdApplied == ThresholdUnreached \/ (SplitRows(Expected) /\ LedgerEffect(TRUE))
NoHistoryUnreached == ~When("empty",1)
NoHistorySkipped == NoHistoryUnreached \/
                     (st.status = "readSkip" /\ st.rows = st.prior /\ st.balance = st.priorBalance)
MonthCarryUnreached == ~(When("monthCarry",1) /\ Len(AtStart(Expected,121)) = 1 /\
                              Head(AtStart(Expected,121)).pos > 0)
MonthCarry == MonthCarryUnreached \/ SplitRows(AtStart(Expected,121))
PivotCarryUnreached == ~(When("pivotCarry",2) /\ Len(AtStart(Expected,121)) = 1 /\
                              Head(AtStart(Expected,121)).pos > 0)
PivotCarry == PivotCarryUnreached \/ SplitRows(AtStart(Expected,121))
PivotJournalUnreached == ~(When("pivotGL",2) /\ Len(AtStart(Expected,121)) = 1 /\
                                Head(AtStart(Expected,121)).pos > 0)
PivotJournal == PivotJournalUnreached \/ SplitRows(AtStart(Expected,121))
YearBoundaryUnreached == ~(When("yearCross",1) /\ Len(Expected) >= 2)
YearBoundary == YearBoundaryUnreached \/ (SplitRows(Expected) /\ OnlyDueRows(Expected))
CalendarMonthNumberUnreached == ~(When("monthNumber",1) /\ Len(AtStart(Expected,396)) = 1)
CalendarMonthNumber == CalendarMonthNumberUnreached \/ SplitRows(AtStart(Expected,396))
QuarterUnreached == ~(When("quarter",1) /\ Head(Expected).pos > 0 /\ Head(Expected).neg > 0)
Quarter == QuarterUnreached \/ (SplitRows(Expected) /\ OnlyDueRows(Expected))
AnniversaryUnreached == ~(When("anniversary",1) /\ Head(Expected).pos > 0 /\ Head(Expected).neg > 0)
Anniversary == AnniversaryUnreached \/ (SplitRows(Expected) /\ OnlyDueRows(Expected))
DailyCompoundingUnreached == ~(When("dailyCompound",1) /\ Len(Expected) = 1)
DailyCompounding == DailyCompoundingUnreached \/ SplitRows(Expected)
MonthlyCompoundingUnreached == ~(When("monthlyCompound",1) /\ Len(Expected) >= 2)
MonthlyCompounding == MonthlyCompoundingUnreached \/ SplitRows(Expected)
AnnualCompoundingUnreached == ~(When("annualCompound",1) /\ Len(Expected) >= 2)
AnnualCompounding == AnnualCompoundingUnreached \/ SplitRows(Expected)
AverageBalanceUnreached == ~(When("average",1) /\ Head(Expected).pos > 0 /\ Head(Expected).neg > 0)
AverageBalance == AverageBalanceUnreached \/ SplitRows(Expected)
BeforeDueUnreached == ~(When("beforeDue",1) /\ Len(Expected) = 0)
BeforeDue == BeforeDueUnreached \/
                (Effective(st.rows) = Effective(st.prior) /\ st.priorBalance = st.balance)
NonzeroRateUnreached == ~When("zeroRates",1)
NonzeroRateGuard == NonzeroRateUnreached \/
                (Effective(st.rows) = {} /\ st.priorBalance = st.balance)
NetCustomerUnreached == ~FirstIn({"positive","negative","posNeg","negPos","zeroEnd","sameDay"})
NetCustomer == NetCustomerUnreached \/ LedgerEffect(TRUE)
RepeatUnreached == ~(Observed /\ st.r = 2 /\ scenario \in {"positive","negative","posNeg","negPos"})
RepeatEffective == RepeatUnreached \/
                      (Effective(st.rows) = Effective(st.prior) /\ st.priorBalance = st.balance)
ImmediateRepeatUnreached == ~When("sameBusinessDay",2)
ImmediateRepeat == ImmediateRepeatUnreached \/
   (st.status = "readSkip" /\ Effective(st.rows) = Effective(st.prior) /\ st.priorBalance = st.balance)
CorrectOrdinaryUnreached == ~(ChangedOne(Ordinary) /\ scenario = "correctPos")
CorrectOrdinary == CorrectOrdinaryUnreached \/ OnlyAffected(Ordinary)
CorrectOverdraftUnreached == ~(ChangedOne(Overdraft) /\ scenario = "correctNeg")
CorrectOverdraft == CorrectOverdraftUnreached \/ OnlyAffected(Overdraft)
CorrectToZeroUnreached == ~(ChangedOne(Ordinary) /\ scenario = "zeroCorrection" /\ CorrectionNow.pos = 0)
CorrectToZero == CorrectToZeroUnreached \/ OnlyAffected(Ordinary)
LegacyPositiveUnreached == ~When("legacyPos",1)
LegacyPositive == LegacyPositiveUnreached \/ (LegacyRows(Expected) /\ LedgerEffect(FALSE))
LegacyNegativeUnreached == ~When("legacyNeg",1)
LegacyNegative == LegacyNegativeUnreached \/ (LegacyRows(Expected) /\ LedgerEffect(FALSE))
LegacyMixedUnreached == ~When("legacyMixed",1)
LegacyMixed == LegacyMixedUnreached \/ (LegacyRows(Expected) /\ LedgerEffect(FALSE))
LegacyJournalUnreached == ~(When("legacyGL",1) /\ Head(Expected).legacy < 0)
LegacyJournal == LegacyJournalUnreached \/ (LegacyRows(Expected) /\ LedgerEffect(FALSE))
LegacyRepeatUnreached == ~When("legacyNeg",2)
LegacyRepeat == LegacyRepeatUnreached \/
                   (Effective(st.rows) = Effective(st.prior) /\ st.priorBalance = st.balance)
NoOverdraftUnreached == ~When("noOverdraft",1)
NoOverdraft == NoOverdraftUnreached \/ (LegacyRows(Expected) /\ LedgerEffect(FALSE))
NewTaxUnreached == ~(When("taxNew",1) /\ ExpectedTax > 0)
NewTax == NewTaxUnreached \/ (Total(st.rows,Tax) = ExpectedTax /\ LedgerEffect(TRUE))
TaxCorrectionUnreached == ~(ChangedOne(Ordinary) /\ scenario = "taxOld" /\ ExpectedTax > 0)
TaxCorrection == TaxCorrectionUnreached \/
                   (Total(st.rows,Tax) = ExpectedTax /\ LedgerEffect(TRUE))
TransferUnreached == ~(When("linkedTransfer",1) /\
                           \E i \in 1..Len(st.prior) : st.prior[i].source = "incomingInterest")
TransferPreserved == TransferUnreached \/
     (st.transfers = {} /\
        \A i \in 1..Len(st.prior) :
           LET t == st.prior[i]
           IN t.source = "incomingInterest" =>
              \E j \in 1..Len(st.rows) :
                  st.rows[j].id = t.id /\ st.rows[j].live /\ st.rows[j].amount = t.amount)

====
