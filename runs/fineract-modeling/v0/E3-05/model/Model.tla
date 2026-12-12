------------------------------- MODULE Model -------------------------------
EXTENDS Integers, Sequences, FiniteSets, TLC

VARIABLES scenario, plan, phases, owner, actual, reference, results
vars == <<scenario, plan, phases, owner, actual, reference, results>>

Today == 6
PostDates == <<4,6>>
\* Deposit, withdrawal, withdrawal fee, waiver, interest, overdraft interest, tax.
Kinds == {"D","W","F","V","I","O","T"}
Posting == {"I","O"}
Tx(id,day,kind,amt) == [id |-> id, day |-> day, kind |-> kind, amt |-> amt,
                         void |-> FALSE, marker |-> FALSE, running |-> 0]
Add(h, d, k, a) == Append(h, Tx(Len(h)+1,d,k,a))
Live(t) == ~t.void /\ ~t.marker
Neg(k) == k \in {"W","F","O","T"}
Delta(t) == IF ~Live(t) THEN 0 ELSE
            IF t.kind \in {"D","I"} THEN t.amt ELSE IF Neg(t.kind) THEN -t.amt ELSE 0
Before(t,u) == t.day < u.day \/ (t.day = u.day /\ t.id < u.id)
RECURSIVE Sum(_)
Sum(s) == IF Len(s)=0 THEN 0 ELSE Head(s)+Sum(Tail(s))
Running(h,t,b) == b + Sum([i \in DOMAIN h |-> IF Before(t,h[i]) THEN 0 ELSE Delta(h[i])])
Recalc(h,b) == [i \in DOMAIN h |-> [h[i] EXCEPT !.running =
                                     IF Live(h[i]) THEN Running(h,h[i],b) ELSE 0]]
Total(h,k) == Sum([i \in DOMAIN h |-> IF Live(h[i]) /\ h[i].kind=k THEN h[i].amt ELSE 0])
Totals(h) == [k \in Kinds |-> Total(h,k)]
FullBal(h) == Sum([i \in DOMAIN h |-> Delta(h[i])])
WinBal(b,s) == b + s["D"] - s["W"] + s["I"] - s["O"] - s["T"]
RECURSIVE PivotAt(_, _)
PivotAt(h, base) ==
    IF Len(h)=0 THEN base ELSE
    LET t == Head(h) IN
    PivotAt(Tail(h),IF Live(t) /\ t.kind \in Posting /\ t.day > base THEN t.day ELSE base)
RECURSIVE LastIdOn(_, _, _)
LastIdOn(h,d,found) ==
    IF Len(h)=0 THEN found ELSE
    LET t == Head(h) IN LastIdOn(Tail(h),d,IF Live(t) /\ t.day=d THEN t.running ELSE found)
RECURSIVE FirstPost(_)
FirstPost(h) ==
    IF Len(h)=0 THEN 0 ELSE
    IF Live(Head(h)) /\ Head(h).kind \in Posting THEN 1 ELSE
    LET rest == FirstPost(Tail(h)) IN IF rest=0 THEN 0 ELSE rest+1

RECURSIVE Sort(_, _)
Sort(h, ids) == IF ids={} THEN <<>> ELSE
    LET i == CHOOSE i \in ids : \A j \in ids : ~Before(h[j],h[i])
    IN <<h[i]>> \o Sort(h,ids \ {i})
Sorted(h) == Sort(h, DOMAIN h)
RECURSIVE ReplaceRows(_, _)
ReplaceRows(h, rows) == IF Len(rows)=0 THEN h ELSE
    LET t == Head(rows) IN
    ReplaceRows(IF t.id <= Len(h) THEN [h EXCEPT ![t.id]=t] ELSE Append(h,t), Tail(rows))

SignedQuotient(z,n) == IF z<0 THEN -((-z) \div n) ELSE z \div n
Tax(a) == IF a>0 THEN a \div 4 ELSE 0
ProductDay(t,d) == Live(t) /\ t.day <= d /\ t.kind \in {"D","W","F"}
PrincipalOn(h,d) == Sum([i \in DOMAIN h |-> IF ProductDay(h[i],d) THEN Delta(h[i]) ELSE 0])
SpecInterest(h,lo,hi,carry) ==
    SignedQuotient(Sum([i \in 1..(hi-lo+1) |-> PrincipalOn(h,lo+i-1)+carry]),4)
\* The implementation follows transaction-date spans. The reference
\* independently sums each day over the full, effective history.
RECURSIVE Exposure(_, _, _, _, _)
Exposure(rows, from, through, prev, balance) ==
    LET lower == IF prev<from THEN from ELSE prev
    IN IF Len(rows)=0 THEN
         IF through<lower THEN 0 ELSE (through-lower+1)*balance
       ELSE
         LET t == Head(rows)
             end == IF t.day>through THEN through+1 ELSE t.day
             span == IF end>=lower THEN end-lower ELSE 0
         IN span*balance +
             IF t.day>through THEN 0
             ELSE Exposure(Tail(rows),from,through,t.day,balance+Delta(t))

CalcSlice(h,start,b) ==
    LET funds == SelectSeq(Sorted(h),LAMBDA t: Live(t) /\ t.kind \in {"D","W","F"})
        first == SignedQuotient(Exposure(funds,start,3,start,b),4)
        nextStart == IF start<4 THEN 4 ELSE start
        second == SignedQuotient(Exposure(funds,nextStart,5,start,b+first),4)
        partial == SignedQuotient(Exposure(funds,6,6,start,b+first+second),4)
    IN <<first,second,partial>>
CalcFull(h) ==
    LET prev == SpecInterest(h,1,3,0)
        next == SpecInterest(h,4,5,prev)
    IN <<prev, next, SpecInterest(h,6,6,prev+next)>>

JournalRow(t,sign) == <<t.kind,t.day,t.amt,sign>>
Accounting(t) == ~t.marker /\ t.amt>0 /\ t.kind # "V"
RECURSIVE Ledger(_, _, _)
Ledger(before, after, idx) == IF idx > Len(after) THEN <<>> ELSE
    LET t == after[idx]
        rev == t.id<=Len(before) /\ t.void /\ (IF t.id<=Len(before) THEN ~before[t.id].void ELSE FALSE)
        new == t.id>Len(before) /\ Live(t)
        change == IF Accounting(t) /\ (rev \/ new) THEN <<JournalRow(t, IF rev THEN -1 ELSE 1)>> ELSE <<>>
    IN change \o Ledger(before,after,idx+1)
CountOf(s,t) == Cardinality({i \in DOMAIN s : s[i]=t})
RangeOf(s) == {s[i] : i \in DOMAIN s}
SameJournal(a,r) == \A t \in RangeOf(a) \cup RangeOf(r) : CountOf(a,t)=CountOf(r,t)

SeedBase(d) == Add(<<>>, d,"D",12)
SeedPosted(d) == Add(SeedBase(d),4,"I",3*(4-d))
ScenarioNames == {"empty","fresh","strict","strictTail","graceExact","graceGap","graceOn",
                  "tax","fee","feeCutoff","free","freeUsed","waiver","reversed","od","min","hold",
                  "concurrency","batchSilent","batchTax","batchEmpty"}
Seed(s) ==
    CASE s \in {"empty","batchEmpty"} -> <<>>
      [] s="od" -> Add(<<>>,3,"W",3)
      [] s="graceExact" -> SeedPosted(2)
      [] s="graceOn" -> Add(SeedPosted(2),3,"D",2)
      [] s \in {"tax","batchTax"} -> Add(SeedPosted(1),4,"T",2)
      [] s="feeCutoff" -> Add(Add(SeedBase(1),2,"F",2),4,"I",8)
      [] s="freeUsed" -> Add(SeedBase(1),2,"W",1)
      [] s="strictTail" -> Add(Add(SeedPosted(1),4,"D",2),5,"D",2)
      [] s \in {"strict","graceGap","batchSilent"} -> SeedPosted(1)
      [] s="reversed" -> LET h == Add(SeedBase(1),3,"D",8) IN
                             Append([h EXCEPT ![2].void=TRUE],[Tx(3,3,"D",8) EXCEPT !.marker=TRUE])
      [] OTHER -> SeedBase(1)
Grace(s) == IF s \in {"graceExact","graceGap","graceOn"} THEN 1 ELSE 0
TaxOn(s) == s \in {"tax","batchTax"}
FeeOn(s) == s \in {"fee","free","freeUsed"}
FreeOn(s) == s \in {"free","freeUsed"}
Min(s) == IF s="min" THEN 3 ELSE 0
Hold(s) == IF s="hold" THEN 4 ELSE 0
Limit(s) == IF s="od" THEN 5 ELSE 0
Floor(s) == Min(s)-Limit(s)
Op(k,d,a) == [kind |-> k, day |-> d, amt |-> a]
Calc == Op("C",Today,0)
Post == Op("P",Today,0)
Batch == Op("B",Today,0)
Deposit(d,a) == Op("D",d,a)
Withdraw(d,a) == Op("W",d,a)
Waive == Op("V",Today,2)
Reverse(d,id) == Op("R",d,id)
Plans(s) ==
    CASE s="concurrency" -> {<<Deposit(5,3),Deposit(6,4)>>,<<Withdraw(5,7),Withdraw(6,7)>>,
                               <<Deposit(6,3),Withdraw(6,7)>>}
      [] s \in {"batchEmpty","batchSilent","batchTax"} -> {<<Batch>>}
      [] s="feeCutoff" -> {<<Calc>>,<<Post>>}
      [] s="strict" -> {<<Calc>>,<<Post>>,<<Post,Post>>,<<Deposit(5,4)>>,<<Withdraw(5,3)>>}
      [] s="waiver" -> {<<Waive>>,<<Waive,Calc>>}
      [] s="reversed" -> {<<Calc>>,<<Reverse(1,1)>>,<<Deposit(5,2)>>}
      [] s="od" -> {<<Calc>>,<<Post>>,<<Withdraw(5,2)>>,<<Withdraw(5,3)>>}
      [] s="free" -> {<<Withdraw(5,7)>>,<<Withdraw(5,2),Withdraw(6,2)>>}
      [] s \in {"min","hold","fee","freeUsed"} ->
         {<<Withdraw(5,7)>>,<<Withdraw(5,9)>>,<<Withdraw(5,10)>>,<<Withdraw(5,13)>>}
      [] s \in {"graceExact","graceGap","graceOn"} ->
         {<<Calc>>,<<Deposit(3,4)>>,<<Deposit(2,4)>>,<<Deposit(4,2)>>,<<Withdraw(3,4)>>,<<Post>>}
      [] s="tax" -> {<<Calc>>,<<Post>>,<<Post,Post>>,<<Deposit(4,4)>>,<<Withdraw(4,6)>>}
      [] s="strictTail" -> {<<Calc>>,<<Post>>,<<Reverse(4,3)>>,<<Deposit(4,2)>>,<<Withdraw(4,6)>>}
      [] OTHER -> {<<Calc>>,<<Post>>,<<Deposit(5,4)>>,<<Withdraw(5,3)>>}

Initial(s) ==
    LET h == Recalc(Seed(s),0)
    IN [history |-> h, bal |-> FullBal(h), sums |-> Totals(h), earned |-> 0,
        journal |-> Ledger(<<>>,h,1) \o
            IF s="reversed" THEN <<JournalRow(h[2],1),JournalRow(h[2],-1)>> ELSE <<>>,
        pivot |-> PivotAt(h,0), start |-> 1, free |-> IF s="freeUsed" THEN 1 ELSE 0]

FeeRequired(s,st,o) == o.kind="W" /\ FeeOn(s) /\ (~FreeOn(s) \/ st.free=1)
ValidDate(s,st,o) == o.kind \notin {"D","W","R"} \/ st.pivot=0 \/ o.day>=st.pivot-Grace(s)
ValidUndo(st,o) == IF o.kind="R" THEN o.amt \in DOMAIN st.history /\ Live(st.history[o.amt]) ELSE TRUE
\* JPA includes the lower bound. The batch assembler consumes the first
\* effective posting along with all rows preceding it.
Visible(st,o,s) ==
    LET h == Sorted(st.history)
        from == st.pivot-Grace(s)
        after == IF st.pivot=0 THEN h ELSE SelectSeq(h,LAMBDA t: t.day>=from)
        p == FirstPost(after)
        batchRows == IF p=0 THEN after ELSE SubSeq(after,p+1,Len(after))
    IN IF o.kind="B" THEN batchRows ELSE after
Opening(st,o,s) ==
    LET p == st.pivot
        eligible == SelectSeq(Sorted(st.history),LAMBDA t: t.day>=p)
        i == FirstPost(eligible)
    IN CASE p=0 -> 0
         [] o.kind="B" -> IF i=0 THEN 0 ELSE eligible[i].running
         [] Grace(s)=0 -> 0
         [] OTHER -> LastIdOn(st.history,p-Grace(s)-1,0)
StartDate(st,o,s,visible) ==
    CASE o.kind="B" /\ st.pivot>0 -> st.pivot
      [] st.pivot>0 /\ Grace(s)>0 /\ Len(visible)>0 -> st.pivot-Grace(s)
      [] OTHER -> st.start
AnyOn(h,d) == \E i \in DOMAIN h : Live(h[i]) /\ h[i].day=d

ReverseRow(h,id) == [i \in DOMAIN h |-> IF h[i].id=id THEN [h[i] EXCEPT !.void=TRUE] ELSE h[i]]
Find(h,d,ks) ==
    LET matches == {i \in DOMAIN h : h[i].day=d /\ h[i].kind \in ks /\ Live(h[i])}
    IN IF matches={} THEN 0 ELSE CHOOSE i \in matches : \A j \in matches : i<=j
AppendVisible(h,n,d,k,a) == Append(h,Tx(n,d,k,a))
ApplyEvent(h,n,o,fee) ==
    CASE o.kind="D" -> AppendVisible(h,n,o.day,"D",o.amt)
      [] o.kind="W" ->
          IF fee THEN AppendVisible(AppendVisible(h,n,o.day,"F",2),n+1,o.day,"W",o.amt)
          ELSE AppendVisible(h,n,o.day,"W",o.amt)
      [] o.kind="V" -> AppendVisible(h,n,Today,"V",o.amt)
      [] o.kind="R" -> ReverseRow(h,o.amt)
      [] OTHER -> h
NewInterest(h,n,d,a,on) ==
    LET k == IF a>=0 THEN "I" ELSE "O"
        abs == IF a>=0 THEN a ELSE -a
        j == AppendVisible(h,n,d,k,abs)
    IN IF on /\ Tax(a)>0 THEN AppendVisible(j,n+1,d,"T",Tax(a)) ELSE j
SetInterest(h,n,d,a,on,ref,mark) ==
    LET i == Find(h,d,Posting)
        j == Find(h,d,{"T"})
        signed == IF i=0 THEN 0 ELSE IF h[i].kind="I" THEN h[i].amt ELSE -h[i].amt
        taxRight == IF j=0 THEN Tax(a)=0 ELSE h[j].amt=Tax(a)
    IN IF i=0 THEN NewInterest(h,n,d,a,on) ELSE
       IF signed=a /\ (~ref \/ ~on \/ taxRight) THEN h ELSE
       LET changed == [i2 \in DOMAIN h |-> IF i2=i \/ i2=j THEN [h[i2] EXCEPT !.void=TRUE] ELSE h[i2]]
           base == IF mark THEN Append(changed,[Tx(n,d,h[i].kind,h[i].amt) EXCEPT !.marker=TRUE]) ELSE changed
       IN NewInterest(base,n+Len(base)-Len(changed),d,a,on /\ (ref \/ j#0))
PostIn(h,n,interest,start,post,s,ref,mark,batch) ==
    IF ~post THEN h ELSE
    LET first == IF start<4 /\ (~batch \/ interest[1]#0)
                       THEN SetInterest(h,n,4,interest[1],TaxOn(s),ref,mark) ELSE h
    IN IF batch /\ interest[2]=0 THEN first
       ELSE SetInterest(first,n+Len(first)-Len(h),6,interest[2],TaxOn(s),ref,mark)
WantsPost(st,o) == o.kind \in {"P","B"} \/
    (o.kind \in {"D","W","R"} /\ st.pivot>0 /\ o.day<st.pivot)
ActualSums(st,before,after,o,directFee) ==
    LET local == Totals(after)
        old == Totals(before)
        waiveInc == IF o.kind="V" THEN o.amt ELSE 0
        feeInc == IF directFee THEN 2 ELSE 0
        batchCarry == IF o.kind="B" THEN {"I","O","T"} ELSE {}
        amounts == [k \in Kinds |-> IF k \in batchCarry THEN st.sums[k]+old[k]+local[k] ELSE local[k]]
    IN [amounts EXCEPT !["F"]=st.sums["F"]+feeInc, !["V"]=st.sums["V"]+waiveInc]
Constraint(h,b,o,s,bal,ref) ==
    LET r == Recalc(h,b)
        fin == b+FullBal(h)
        noShort == \A i \in DOMAIN r : (Live(r[i]) /\ Neg(r[i].kind)) => r[i].running>=Floor(s)
        noHold == Hold(s)=0 \/ fin>=Hold(s)+Min(s)
    IN CASE o.kind="W" ->
              (IF Limit(s)>0 THEN fin>=Floor(s) ELSE noShort) /\ noHold
         [] o.kind="R" -> (IF ref \/ Limit(s)=0 THEN bal>=Floor(s) ELSE TRUE) /\
                           (Hold(s)=0 \/ bal>=Hold(s)+Min(s))
         [] o.kind="V" -> IF Limit(s)>0 THEN fin>=Floor(s) ELSE noShort
         [] OTHER -> TRUE

Evaluate(st,o,s,ref) ==
    LET visible == IF ref THEN Sorted(st.history) ELSE Visible(st,o,s)
        start == IF ref THEN 1 ELSE StartDate(st,o,s,visible)
        b == IF ref THEN 0 ELSE Opening(st,o,s)
        fee == FeeRequired(s,st,o)
        \* The exhausted-free branch passes false to payCharge. Cascade
        \* persists the fee, but the restricted window never sees it here.
        directFee == fee /\ (ref \/ ~FreeOn(s))
        hidden == fee /\ ~directFee
        next == Len(st.history)+1
        prompted == ApplyEvent(visible,next,o,directFee)
        interestBase == IF start#1 /\
                           ((o.kind="B" /\ st.pivot>0) \/ AnyOn(prompted,start)) THEN b ELSE 0
        interest == IF ref THEN CalcFull(prompted) ELSE CalcSlice(prompted,start,interestBase)
        p0 == next + Len(prompted)-Len(visible)
        post == WantsPost(st,o)
        p1 == PostIn(prompted,p0,interest,start,post,s,ref,o.kind \in {"R","D"},o.kind="B")
        rev == o.kind="R"
        marker == IF rev THEN
                [Tx(p0+Len(p1)-Len(prompted),st.history[o.amt].day,st.history[o.amt].kind,st.history[o.amt].amt)
                 EXCEPT !.marker=TRUE] ELSE Tx(0,1,"D",0)
        batch == o.kind="B"
        r == Recalc(p1,b)
        sums == IF ref THEN Totals(r) ELSE ActualSums(st,prompted,r,o,directFee)
        bal == IF ref THEN FullBal(r) ELSE IF batch THEN WinBal(b,Totals(r)) ELSE WinBal(b,sums)
        merge == ReplaceRows(st.history,r)
        persist == IF rev THEN Append(merge,marker) ELSE merge
        withHidden == IF hidden THEN Add(persist,o.day,"F",2) ELSE persist
        eligible == o.kind#"B" \/ Len(st.history)>0
        valid == ValidDate(s,st,o) /\ ValidUndo(st,o) /\ eligible /\ Constraint(r,b,o,s,bal,ref)
        earned == Sum(interest)
        st2 == [history |-> withHidden, sums |-> sums, bal |-> bal, earned |-> earned,
                pivot |-> PivotAt(r,st.pivot), start |-> start,
                free |-> IF o.kind="W" /\ FreeOn(s) THEN 1 ELSE st.free,
                journal |-> st.journal \o SelectSeq(Ledger(st.history,merge,1),LAMBDA row: ~batch \/ ref \/ row[4]=1)]
    IN [ok |-> valid, state |-> IF valid THEN st2 ELSE st, window |-> Len(visible),
        funds |-> \E i \in DOMAIN visible : Live(visible[i]) /\ visible[i].kind \in {"D","W"}]

Init == /\ scenario \in ScenarioNames
        /\ plan \in Plans(scenario)
        /\ phases = [i \in DOMAIN plan |-> "new"]
        /\ owner = 0
        /\ actual = Initial(scenario)
        /\ reference = Initial(scenario)
        /\ results = <<>>
Queue(i) == /\ phases[i]="new"
            /\ phases'=[phases EXCEPT ![i]="waiting"]
            /\ UNCHANGED <<scenario,plan,owner,actual,reference,results>>
Acquire(i) == /\ owner=0 /\ phases[i]="waiting"
              /\ owner'=i
              /\ phases'=[phases EXCEPT ![i]="locked"]
              /\ UNCHANGED <<scenario,plan,actual,reference,results>>
Apply(i) ==
    /\ owner=i /\ phases[i]="locked"
    /\ LET a == Evaluate(actual,plan[i],scenario,FALSE)
           r == Evaluate(reference,plan[i],scenario,TRUE)
       IN /\ actual'=a.state /\ reference'=r.state
          /\ results'=Append(results,[op |-> plan[i], ok |-> a.ok, should |-> r.ok,
                                       window |-> a.window, funds |-> a.funds, pivot |-> actual.pivot,
                                       txchange |-> Len(a.state.history)-Len(actual.history),
                                       jechange |-> Len(a.state.journal)-Len(actual.journal),
                                       unchanged |-> a.state=actual,
                                       overlap |-> \E j \in DOMAIN plan : j#i /\ phases[j]="waiting"])
    /\ phases'=[phases EXCEPT ![i]="done"]
    /\ owner'=0
    /\ UNCHANGED <<scenario,plan>>
Next == (\E i \in DOMAIN plan : Queue(i) \/ Acquire(i) \/ Apply(i)) \/
        ((\A i \in DOMAIN plan : phases[i]="done") /\ UNCHANGED vars)

TypeOK ==
    /\ scenario \in ScenarioNames /\ plan \in Plans(scenario)
    /\ phases \in [DOMAIN plan -> {"new","waiting","locked","done"}]
    /\ owner \in 0..Len(plan)
    /\ {i \in DOMAIN plan : phases[i]="locked"} = (IF owner=0 THEN {} ELSE {owner})
    /\ Len(results)=Cardinality({i \in DOMAIN plan : phases[i]="done"})
    /\ \A st \in {actual,reference} :
          /\ st.pivot \in {0,4,6} /\ st.start \in 1..6 /\ st.free \in 0..1
          /\ st.sums \in [Kinds -> Nat] /\ st.bal \in Int /\ st.earned \in Int
          /\ Len(st.history)<=18 /\ \A i \in DOMAIN st.history :
              LET t == st.history[i] IN
              /\ t.id=i /\ t.day \in 1..6 /\ t.amt \in Nat /\ t.kind \in Kinds
              /\ t.void \in BOOLEAN /\ t.marker \in BOOLEAN /\ t.running \in Int

Done == Len(results)>0
Last == results[Len(results)]
SameDecision == Last.ok=Last.should
SameBalance == actual.bal=reference.bal /\ actual.bal-Hold(scenario)=reference.bal-Hold(scenario)
ObsRun(h) ==
    LET rows == SelectSeq(Sorted(h), LAMBDA t: Live(t))
    IN [i \in DOMAIN rows |-> <<rows[i].kind,rows[i].day,rows[i].amt,rows[i].running>>]
SameRunning == ObsRun(actual.history)=ObsRun(reference.history)
SameSummary == actual.sums=reference.sums
SameInterest == actual.earned=reference.earned
SameBooks == SameJournal(actual.journal,reference.journal)
SameOutcome == SameDecision /\ SameBalance /\ SameRunning /\ SameSummary /\ SameInterest /\ SameBooks
TriggerNew == Done /\ Last.pivot=0 /\ scenario="empty"
TriggerNoPivot == Done /\ Last.pivot=0 /\ scenario \in {"fresh","reversed"}
TriggerCutoff == Done /\ Last.pivot>0 /\ Last.op.day=Last.pivot /\ Last.op.kind \in {"D","W","R"}
TriggerSilent == Done /\ Last.pivot>0 /\ ~Last.funds /\ Last.op.kind#"B"
TriggerEmpty == Done /\ Last.pivot>0 /\ Last.window=0
TriggerGrace == Done /\ Last.pivot>0 /\ Last.op.day=Last.pivot-Grace(scenario) /\ Grace(scenario)>0
TriggerBefore == Done /\ Last.pivot>0 /\ Last.op.day<Last.pivot-Grace(scenario)
TriggerFee == Done /\ scenario="fee" /\ Last.should
TriggerOldFee == Done /\ scenario="feeCutoff"
TriggerFree == Done /\ Last.should /\ (scenario="freeUsed" \/ (scenario="free" /\ Len(results)=2))
TriggerWaiver == Done /\ Last.op.kind="V"
TriggerTax == Done /\ scenario="tax" /\ Last.op.kind="P"
TriggerOD == Done /\ scenario="od" /\ Last.op.kind="P"
TriggerReversal == Done /\ Last.op.kind="R" /\ Last.should
TriggerConstraints == Done /\ Last.op.kind="W" /\ scenario \in {"min","hold","od","concurrency"}
TriggerConcurrent == Len(results)=2 /\ scenario="concurrency" /\ results[1].overlap
TriggerBothCommitted == TriggerConcurrent /\ \A i \in DOMAIN results : results[i].should
TriggerFreeze == Done /\ scenario="hold" /\ Last.op.kind="W"
TriggerFloor == Done /\ scenario="min" /\ Last.op.kind="W"
TriggerLimit == Done /\ scenario="od" /\ Last.op.kind="W"
TriggerBatchTax == Done /\ scenario="batchTax"
TriggerReplay == Len(results)=2 /\ results[1].op.kind="P" /\ Last.op.kind="P"
TriggerReversedHistory == Done /\ scenario="reversed" /\ Last.op.kind#"R"
TriggerGraceBlank == TriggerGrace /\ scenario="graceGap"
TriggerPriorDay == TriggerGrace /\ scenario="graceExact"
TriggerBatchEmptyNew == Done /\ scenario="batchEmpty"

NewAccountOK == IF TriggerNew THEN SameOutcome ELSE TRUE
NoPivotOK == IF TriggerNoPivot THEN SameOutcome ELSE TRUE
CutoffOK == IF TriggerCutoff THEN SameOutcome ELSE TRUE
SilentOK == IF TriggerSilent THEN SameOutcome ELSE TRUE
EmptyOK == IF TriggerEmpty THEN SameOutcome ELSE TRUE
GraceOK == IF TriggerGrace THEN SameOutcome ELSE TRUE
BeforeOK == IF TriggerBefore THEN ~Last.ok /\ ~Last.should /\ Last.unchanged ELSE TRUE
FeeOK == IF TriggerFee THEN SameDecision /\ SameBalance /\ SameSummary /\ SameBooks ELSE TRUE
FreeOK == IF TriggerFree THEN SameDecision /\ SameBalance /\ SameSummary /\ SameBooks ELSE TRUE
WaiverOK == IF TriggerWaiver THEN SameOutcome ELSE TRUE
TaxOK == IF TriggerTax THEN SameOutcome ELSE TRUE
OverdraftOK == IF TriggerOD THEN SameOutcome ELSE TRUE
ReversalOK == IF TriggerReversal THEN SameOutcome ELSE TRUE
ConstraintsOK == IF TriggerConstraints THEN SameDecision /\ (Last.ok \/ Last.unchanged) ELSE TRUE
ConcurrentOK == IF TriggerConcurrent THEN SameBalance /\ SameRunning /\ SameSummary /\ SameBooks ELSE TRUE
BatchEmptyNewOK == IF TriggerBatchEmptyNew THEN SameOutcome ELSE TRUE
ConcurrentCommitsOK == IF TriggerBothCommitted
    THEN (\A i \in DOMAIN results : results[i].ok) /\ SameBalance /\ SameRunning /\ SameSummary /\ SameBooks ELSE TRUE
FreezeOK == IF TriggerFreeze THEN SameDecision ELSE TRUE
FloorOK == IF TriggerFloor THEN SameDecision ELSE TRUE
LimitOK == IF TriggerLimit THEN SameDecision ELSE TRUE
BatchTaxOK == IF TriggerBatchTax THEN SameDecision /\ SameBalance /\ SameSummary /\ SameBooks ELSE TRUE
OldFeeOK == IF TriggerOldFee THEN SameOutcome ELSE TRUE
ReplayOK == IF TriggerReplay THEN SameDecision /\ Last.txchange=0 /\ Last.jechange=0 ELSE TRUE
ReversedHistoryOK == IF TriggerReversedHistory THEN SameOutcome ELSE TRUE
GraceBlankOK == IF TriggerGraceBlank THEN SameOutcome ELSE TRUE
PriorDayOK == IF TriggerPriorDay THEN SameOutcome ELSE TRUE
CutoffRowsOK == IF TriggerCutoff THEN SameDecision /\ SameRunning ELSE TRUE
CutoffTotalsOK == IF TriggerCutoff THEN SameDecision /\ SameSummary ELSE TRUE
SilenceInterestOK == IF TriggerSilent THEN SameDecision /\ SameInterest ELSE TRUE
NewUnreached == ~TriggerNew
NoPivotUnreached == ~TriggerNoPivot
CutoffUnreached == ~TriggerCutoff
SilentUnreached == ~TriggerSilent
EmptyUnreached == ~TriggerEmpty
GraceUnreached == ~TriggerGrace
BeforeUnreached == ~TriggerBefore
FeeUnreached == ~TriggerFee
FreeUnreached == ~TriggerFree
WaiverUnreached == ~TriggerWaiver
TaxUnreached == ~TriggerTax
OverdraftUnreached == ~TriggerOD
ReversalUnreached == ~TriggerReversal
ConstraintsUnreached == ~TriggerConstraints
ConcurrentUnreached == ~TriggerConcurrent
BatchEmptyNewUnreached == ~TriggerBatchEmptyNew
ConcurrentCommitsUnreached == ~TriggerBothCommitted
FreezeUnreached == ~TriggerFreeze
FloorUnreached == ~TriggerFloor
LimitUnreached == ~TriggerLimit
BatchTaxUnreached == ~TriggerBatchTax
OldFeeUnreached == ~TriggerOldFee
ReplayUnreached == ~TriggerReplay
ReversedHistoryUnreached == ~TriggerReversedHistory
GraceBlankUnreached == ~TriggerGraceBlank
PriorDayUnreached == ~TriggerPriorDay
=============================================================================
