------------------------------ MODULE Model ------------------------------
EXTENDS Integers, Sequences, FiniteSets

VARIABLE st

Rows == {"base", "age", "additional"}
Ids == {"anchor", "back", "late", "cb1", "cb2", "age"}
Payers == {"anchor", "back", "late"}
Credits == {"cb1", "cb2"}
ZeroParts == <<0, 0, 0, 0>>
BaseDates == <<10, 20, 30>>
Profiles == {"plain", "pre", "post", "equal", "maturity"}
Modes == {"horizontal", "vertical"}
Mark == {"none", "initial", "age", "back", "reverse", "payoffReverse",
         "late", "credit", "repeat", "undoLatest", "undoLater", "undoMissing"}

Min(a,b) == IF a < b THEN a ELSE b
Max(a,b) == IF a > b THEN a ELSE b
RECURSIVE Sum(_), RemoveAt(_, _)
Sum(s) == IF s = <<>> THEN 0 ELSE Head(s) + Sum(Tail(s))
RemoveAt(s, i) == SubSeq(s, 1, i-1) \o SubSeq(s, i+1, Len(s))
SetSeq(s, i, x) == [s EXCEPT ![i] = x]
Row(t, f, d, p, paid, credit) ==
  [kind |-> t, from |-> f, due |-> d, p |-> p, paid |-> paid, credit |-> credit]
Base == <<Row("base", 0, 10, 50, 0, 0),
           Row("base", 10, 20, 50, 0, 0),
           Row("base", 20, 30, 50, 0, 0)>>
Unpaid(r) == r.p - r.paid
Total(s) == Sum([i \in 1..Len(s) |-> Unpaid(s[i])])
LogicalRows(s) == [i \in 1..Len(s) |->
  <<s[i].kind, s[i].from, s[i].due, s[i].p, s[i].paid, s[i].credit>>]
EmptyObs == [plan |-> <<>>, total |-> 0]
Observe(rows) == [plan |-> LogicalRows(rows), total |-> Total(rows)]

RECURSIVE DueSort(_)
DueSort(s) ==
  IF s = <<>> THEN <<>> ELSE
    LET i == CHOOSE i \in 1..Len(s) :
        \A j \in 1..Len(s) : s[i].due < s[j].due \/ (s[i].due = s[j].due /\ i <= j)
    IN <<s[i]>> \o DueSort(RemoveAt(s,i))

Chain(s) ==
  LET sorted == DueSort(s)
  IN [i \in 1..Len(sorted) |-> IF i = 1 THEN sorted[i]
      ELSE [sorted[i] EXCEPT !.from = sorted[i-1].due]]

Finish(s) ==
  IF Len(s) > 0 /\ s[Len(s)].kind = "additional" /\ s[Len(s)].p = 0
     THEN SubSeq(s, 1, Len(s)-1) ELSE s

Tx(a, d, submit, n) ==
  [seen |-> TRUE, on |-> TRUE, input |-> a, date |-> d, submit |-> submit, serial |-> n,
   part |-> ZeroParts, mapping |-> <<>>]
Blank == [Tx(0,0,0,0) EXCEPT !.seen = FALSE, !.on = FALSE]
ClearTx(t) == [t EXCEPT !.on = FALSE, !.mapping = <<>>]
NoParams == [start |-> 0, gap |-> 0, count |-> 0, interest |-> "default"]
Params(start, gap, count) ==
  [start |-> start, gap |-> gap, count |-> count, interest |-> "default"]

Earlier(t,u) ==
  t.date < u.date \/
    (t.date = u.date /\ (t.submit < u.submit \/ (t.submit = u.submit /\ t.serial < u.serial)))
Active(h) == {k \in Ids : h[k].on}

PayPriority(r,d,m) ==
  IF r.due = d THEN 0 ELSE IF r.due < d THEN 1 ELSE 2
RECURSIVE Pay(_, _, _, _)
Pay(s, amount, d, m) ==
  LET eligible == {i \in 1..Len(s) : Unpaid(s[i]) > 0}
  IN IF amount = 0 \/ eligible = {} THEN s ELSE
    LET i == CHOOSE i \in eligible :
        \A j \in eligible :
          PayPriority(s[i],d,m) < PayPriority(s[j],d,m)
          \/ (PayPriority(s[i],d,m) = PayPriority(s[j],d,m) /\ i <= j)
        x == Min(amount, Unpaid(s[i]))
    IN Pay([s EXCEPT ![i].paid = @ + x], amount - x, d, m)

ApplyPayment(v,k,m) ==
  LET t == v.hist[k]
      rows == Pay(v.rows, t.input, t.date, m)
      changes == [i \in 1..Len(rows) |-> rows[i].paid - v.rows[i].paid]
      mapped == SelectSeq([i \in 1..Len(rows) |-> <<rows[i].due, changes[i]>>],
                          LAMBDA q : q[2] > 0)
  IN [v EXCEPT !.rows = rows, !.hist[k].part = <<Sum(changes),0,0,0>>, !.hist[k].mapping = mapped]

CreditRows(rows,t,value) ==
  LET due == rows[Len(rows)].due
      candidates == {i \in 1..Len(rows) : rows[i].kind # "additional" /\ rows[i].due > t.date}
      i == IF candidates # {} THEN CHOOSE i \in candidates : \A j \in candidates : i <= j
           ELSE IF rows[Len(rows)].kind = "additional" \/ t.date = due THEN Len(rows) ELSE 0
  IN IF i = 0 THEN Append(rows, Row("additional", due, t.date, value, 0, value))
     ELSE [rows EXCEPT ![i].p = @ + value, ![i].credit = @ + value,
                       ![i].due = IF rows[i].kind = "additional" THEN Max(@,t.date) ELSE @]

ApplyCredit(v,k) ==
  LET t == v.hist[k]
      anchorAllocation == v.hist["anchor"].part[1]
      prior == IF k = "cb2" /\ v.hist["cb1"].on THEN v.hist["cb1"].part[1] ELSE 0
      value == Min(t.input, Max(anchorAllocation - prior,0))
  IN [v EXCEPT !.rows = CreditRows(v.rows,t,value), !.hist[k].part = <<value,0,0,0>>]

Splice(s,i,r) == SubSeq(s,1,i-1) \o <<r>> \o SubSeq(s,i,Len(s))
Merge(target,r) ==
  [target EXCEPT !.kind = "age", !.from = r.from, !.due = r.due, !.p = r.p + target.paid]
PutAge(s,i,r) ==
  IF i > Len(s) THEN Append(s,r)
  ELSE IF s[i].kind = "additional" /\ s[i].due > r.due THEN Splice(s,i,r)
  ELSE SetSeq(s,i,Merge(s[i],r))

Nominal(x,n) == x \div n
Slice(x,n,i) == IF i = n THEN x - (n-1)*Nominal(x,n) ELSE Nominal(x,n)
RECURSIVE AddAge(_,_,_,_,_,_)
AddAge(s, from, first, p, amount, i) ==
  IF i > p.count THEN s ELSE
    LET d == p.start + (i-1)*p.gap
        row == Row("age", from, d, Slice(amount,p.count,i), 0, 0)
    IN AddAge(PutAge(s,first+i-1,row), d, first, p, amount, i+1)

ApplyAge(v,p) ==
  LET d == v.hist["age"].date
      amount == Total(v.rows)
      lifted == [i \in 1..Len(v.rows) |-> [v.rows[i] EXCEPT !.p = @ - Max(Unpaid(v.rows[i]),0)]]
      startSet == {i \in 1..Len(lifted) : lifted[i].due < Min(d,p.start)}
      prev == IF startSet = {} THEN 0 ELSE CHOOSE i \in startSet : \A j \in startSet : j <= i
      begin == IF prev = 0 THEN lifted[1].from ELSE lifted[prev].due
      added == IF amount = 0 THEN lifted ELSE AddAge(lifted,begin,prev+1,p,amount,1)
      lastNew == prev+p.count
      retained == SelectSeq([i \in 1..Len(added) |-> i],
        LAMBDA i : i <= lastNew \/ added[i].kind = "additional" \/ added[i].paid > 0)
      trimmed == [i \in 1..Len(retained) |-> added[retained[i]]]
  IN [v EXCEPT !.rows = IF amount = 0 THEN lifted ELSE Chain(trimmed),
              !.hist["age"].part = <<amount,0,0,0>>, !.hist["age"].on = amount # 0]

RECURSIVE Run(_, _, _, _)
Run(v, todo, p, m) ==
  IF todo = {} THEN v ELSE
    LET k == CHOOSE k \in todo : \A j \in todo : j = k \/ Earlier(v.hist[k],v.hist[j])
        processed == CASE k \in Payers -> ApplyPayment(v,k,m)
                        [] k \in Credits -> ApplyCredit(v,k)
                        [] OTHER -> ApplyAge(v,p)
    IN Run(processed, todo \ {k}, p, m)

Work(rows, hist) == [rows |-> rows, hist |-> hist]
Replay(h,p,m) ==
  LET processed == Run(Work(Base,h),Active(h),p,m)
  IN [processed EXCEPT !.rows = Finish(@)]

Committed(v,h,ev,now) ==
  LET before == st.hist["age"]
      after == v.hist["age"]
      replaced == before.on /\ h["age"].on /\ before.part # after.part
      sameDayLate == replaced /\ h["late"].on /\ h["age"].date = h["late"].date
      revisedAge == IF replaced /\ after.on THEN
                       [v EXCEPT !.hist["age"].submit = now, !.hist["age"].serial = 2*(st.tick+1)]
                    ELSE v
      passed == IF sameDayLate THEN
                    [revisedAge EXCEPT !.hist["late"].submit = now, !.hist["late"].serial = 2*(st.tick+1)+1]
                ELSE revisedAge
  IN [st EXCEPT !.hist = passed.hist, !.rows = passed.rows, !.tick = @ + 1,
              !.versions = IF replaced THEN Append(@, ClearTx(before)) ELSE @,
              !.event = ev, !.clock = now, !.before = Observe(st.rows), !.result = "ok",
              !.seenLater = FALSE]
Marked(next,hadLater) == [next EXCEPT !.seenLater = hadLater]
Later(h) == \E k \in Active(h) \ {"age"} : Earlier(h["age"],h[k])

Init ==
  \/ \E profile \in Profiles, mode \in Modes:
    st = [profile |-> profile, mode |-> mode, hist |-> [k \in Ids |-> Blank],
          rows |-> Base, params |-> NoParams, original |-> NoParams, tick |-> 0, clock |-> 1,
          versions |-> <<>>, repeats |-> 0, event |-> "initial", before |-> EmptyObs,
          result |-> "none", seenLater |-> FALSE, local |-> "none", detail |-> <<>>]
  \/ st = [profile |-> "local", mode |-> "horizontal", hist |-> [k \in Ids |-> Blank],
           rows |-> <<>>, params |-> NoParams, original |-> NoParams, tick |-> 0, clock |-> 1,
           versions |-> <<>>, repeats |-> 0, event |-> "none", before |-> EmptyObs,
           result |-> "none", seenLater |-> FALSE, local |-> "none", detail |-> <<>>]

Anchor ==
  /\ st.profile \in Profiles \ {"plain"}
  /\ ~st.hist["anchor"].seen
  /\ LET h == [st.hist EXCEPT !["anchor"] = Tx(40,10,10,2*(st.tick+1))]
     IN st' = Committed(ApplyPayment(Work(st.rows,h),"anchor",st.mode),h,"initial",10)

Credit ==
  /\ st.profile \in Profiles \ {"plain"}
  /\ st.hist["anchor"].on
  /\ st.event \notin {"undoLatest","undoLater","undoMissing"}
  /\ (st.profile = "post" => st.hist["age"].seen)
  /\ (st.profile # "post" => ~st.hist["age"].seen)
  /\ \E k \in Credits :
       /\ ~st.hist[k].seen
       /\ (k = "cb2" => st.hist["cb1"].seen /\ st.profile \in {"pre","post"})
       /\ LET dates == CASE st.profile = "pre" -> <<35,36>>
                       [] st.profile = "post" -> <<56,58>>
                       [] st.profile = "equal" -> <<40,40>>
                       [] OTHER -> <<30,30>>
              day == IF k = "cb1" THEN dates[1] ELSE dates[2]
              h == [st.hist EXCEPT ![k] = Tx(10,day,day,2*(st.tick+1))]
          IN st' = Committed(ApplyCredit(Work(st.rows,h),k),h,"credit",day)

Age ==
  /\ st.profile \in Profiles /\ ~st.hist["age"].seen
  /\ (st.profile # "plain" => st.hist["anchor"].seen)
  /\ (st.profile \in {"pre","equal","maturity"} => st.hist["cb1"].seen)
  /\ \E p \in IF st.profile = "plain"
                THEN {Params(45,10,2), Params(46,8,3), Params(40,10,2)}
                ELSE IF st.profile = "equal" THEN {Params(40,10,2)} ELSE {Params(45,10,2)} :
     LET submit == IF st.profile = "plain" /\ p.start = 40 THEN 42 ELSE 40
         h == [st.hist EXCEPT !["age"] = Tx(Total(st.rows),Min(p.start,submit),submit,2*(st.tick+1))]
         snapshot == IF h["age"].date < submit THEN Replay(h,p,st.mode)
                     ELSE ApplyAge(Work(st.rows,h),p)
     IN st' = [Committed(snapshot,h,"age",submit) EXCEPT !.params = p, !.original = p]

Back ==
  /\ st.hist["age"].on /\ ~st.hist["back"].seen
  /\ st.event \notin {"undoLatest","undoLater","undoMissing"}
  /\ \E amount \in IF st.profile = "plain" /\ ~st.hist["late"].seen
                   THEN {30,150} ELSE {30} :
     LET today == Max(45, st.clock)
         h == [st.hist EXCEPT !["back"] = Tx(amount,20,today,2*(st.tick+1))]
     IN st' = Committed(Replay(h,st.params,st.mode),h,"back",today)

Reverse ==
  /\ st.hist["back"].on
  /\ st.event \notin {"undoLatest","undoLater","undoMissing"}
  /\ LET h == [st.hist EXCEPT !["back"] = ClearTx(@)]
         ev == IF st.hist["back"].input = 150 THEN "payoffReverse" ELSE "reverse"
     IN st' = Committed(Replay(h,st.params,st.mode),h,ev,st.clock)

Late ==
  /\ st.hist["age"].on /\ ~st.hist["late"].seen /\ st.profile = "plain"
  /\ \E day \in {40,st.params.start}:
     LET today == Max(day,st.clock)
         h == [st.hist EXCEPT !["late"] = Tx(20,day,today,2*(st.tick+1))]
         mustReplay == \E k \in Active(st.hist) : st.hist[k].date > day
         snapshot == IF mustReplay THEN Replay(h,st.params,st.mode) ELSE ApplyPayment(Work(st.rows,h),"late",st.mode)
     IN st' = Committed(snapshot,h,"late",today)

Repeat ==
  /\ st.hist["age"].seen /\ st.repeats < 2
  /\ st.event \notin {"undoLatest","undoLater","undoMissing"}
  /\ st.profile \in Profiles
  /\ st' = [Committed(Replay(st.hist,st.params,st.mode),st.hist,"repeat",st.clock) EXCEPT !.repeats = @+1]

Undo ==
  /\ st.hist["age"].seen
  /\ st.event # "undoMissing"
  /\ IF ~st.hist["age"].on
     THEN st' = [st EXCEPT !.event = "undoMissing", !.result = "rejected", !.before = Observe(st.rows)]
     ELSE LET hadLater == Later(st.hist)
              ev == IF hadLater THEN "undoLater" ELSE "undoLatest"
              h == [st.hist EXCEPT !["age"] = ClearTx(@)]
          IN st' = Marked(Committed(Replay(h,st.params,st.mode),h,ev,st.clock),hadLater)

LocalCases == {"collisionEqual", "collisionLater", "commonFull", "commonPayable",
                "emiNone", "emiPartial", "emiAll", "unsupportedDefault", "unsupportedWaive"}

CommonBreakdown(payable) ==
  LET p == 120
      accruedInterest == IF payable THEN 8 ELSE 12
      fee == 4
      penalty == 2
      total == p + accruedInterest + fee + penalty
      other == Nominal(accruedInterest,2) + Nominal(fee,2) + Nominal(penalty,2)
      firstP == Nominal(total,2) - other
  IN <<total, firstP, p-firstP, Nominal(accruedInterest,2), Nominal(fee,2), Nominal(penalty,2)>>

MissingPrincipal(model, entity, added) == Min(added,Max(entity-model,0))
EmiBreakdown(model) ==
  LET added == 20
      extraInterest == 3
      lift == MissingPrincipal(model,120,added)
      row == Row("additional",30,35,added,0,added)
      residual == [row EXCEPT !.p = @-lift, !.credit = @-lift]
      iRemaining == 3 - extraInterest
      retain == residual.p + iRemaining > 0 \/ residual.paid > 0
  IN <<model+lift, extraInterest, residual.p, residual.credit, iRemaining, IF retain THEN 1 ELSE 0>>

Local ==
  /\ st.profile = "local" /\ st.local = "none"
  /\ \E c \in LocalCases :
      LET supported == c \notin {"unsupportedDefault","unsupportedWaive"}
          detail == CASE c = "commonFull" -> CommonBreakdown(FALSE)
                     [] c = "commonPayable" -> CommonBreakdown(TRUE)
                     [] c = "emiNone" -> EmiBreakdown(120)
                     [] c = "emiPartial" -> EmiBreakdown(110)
                     [] c = "emiAll" -> EmiBreakdown(100)
                     [] OTHER -> <<>>
          a == Row("age",30,45,60,0,0)
          collision == c \in {"collisionEqual","collisionLater"}
          originalDue == IF c = "collisionEqual" THEN 45 ELSE 46
          extra == Row("additional",30,originalDue,5,5,20)
          computed == IF collision THEN Chain(PutAge(<<extra>>,1,a)) ELSE <<>>
      IN st' = [st EXCEPT !.local = c, !.detail = detail, !.rows = computed,
                         !.result = IF supported THEN "ok" ELSE "rejected"]

Next == Anchor \/ Credit \/ Age \/ Back \/ Reverse \/ Late \/ Repeat \/ Undo \/ Local
        \/ UNCHANGED st

RowType(r) ==
  /\ r.kind \in Rows
  /\ r.from \in 0..62 /\ r.due \in 0..62
  /\ r.p \in 0..170 /\ r.paid \in 0..r.p /\ r.credit \in 0..20
TxType(t) ==
  /\ t.seen \in BOOLEAN /\ t.on \in BOOLEAN /\ t.on => t.seen
  /\ t.input \in 0..170 /\ t.date \in 0..62 /\ t.submit \in 0..62 /\ t.serial \in 0..29
  /\ Len(t.part) = 4 /\ \A i \in 1..4 : t.part[i] \in 0..170
  /\ Len(t.mapping) <= 6
  /\ \A i \in 1..Len(t.mapping) : t.mapping[i][1] \in 0..62 /\ t.mapping[i][2] \in 1..150

TypeOK ==
  /\ st.profile \in Profiles \cup {"local"} /\ st.mode \in Modes
  /\ st.event \in Mark /\ st.result \in {"none","ok","rejected"} /\ st.seenLater \in BOOLEAN
  /\ st.local \in LocalCases \cup {"none"} /\ Len(st.detail) <= 6
  /\ st.tick \in 0..14 /\ st.clock \in 1..62 /\ st.repeats \in 0..2
  /\ st.params.start \in {0,40,45,46} /\ st.params.gap \in {0,8,10}
  /\ st.params.count \in {0,2,3} /\ st.params.interest = "default"
  /\ st.original = st.params
  /\ Len(st.rows) <= 7 /\ \A i \in 1..Len(st.rows) : RowType(st.rows[i])
  /\ DOMAIN st.hist = Ids /\ \A k \in Ids : TxType(st.hist[k])
  /\ Len(st.versions) <= 2 /\ \A i \in 1..Len(st.versions) : TxType(st.versions[i])

(* Expectations below use original event inputs and committed observations. *)
Requested(k) == IF st.hist[k].on THEN st.hist[k].input ELSE 0
EarlierCredit ==
  IF st.profile \in {"pre","equal","maturity"} THEN Requested("cb1")+Requested("cb2") ELSE 0
LaterCredit ==
  IF st.profile = "post" THEN Requested("cb1")+Requested("cb2") ELSE 0
ExpectedAge == 150 - Requested("anchor") - Requested("back") + EarlierCredit
ExpectedTotal == 150 - Requested("anchor") - Requested("back") - Requested("late")
                 + EarlierCredit + LaterCredit
ActiveAgeRows == SelectSeq(st.rows,LAMBDA row : row.kind = "age")
AgedDue(i) == st.original.start + (i-1)*st.original.gap
OriginalDateRow(d) == CHOOSE i \in 1..Len(st.rows) : st.rows[i].due = d
BackObserved == st.event = "back" /\ st.hist["back"].input = 30
ReverseObserved == st.event = "reverse"
PayoffObserved == st.event = "back" /\ st.hist["back"].input = 150
PayoffReverseObserved == st.event = "payoffReverse"
RepeatObserved == st.event = "repeat"
LatestObserved == st.event = "undoLatest"
StrictLaterExists == \E k \in Active(st.hist) \ {"age"} : st.hist[k].date > st.hist["age"].date
LaterObserved == st.event = "undoLater" /\ StrictLaterExists
SameDayLaterObserved == st.event = "undoLater" /\ ~StrictLaterExists
CreditObserved == st.profile = "post" /\ st.hist["cb1"].seen
                  /\ st.event \in {"credit","back","reverse","repeat"}
AbsorbedObserved == st.profile \in {"pre","equal"} /\ st.hist["age"].seen
                    /\ st.event \in {"age","back","reverse","repeat"}
CollisionObserved == st.local \in {"collisionEqual","collisionLater"}
LocalCommonObserved == st.local \in {"commonFull","commonPayable"}
LocalEmiObserved == st.local \in {"emiNone","emiPartial","emiAll"}

UnreachedAge == st.event # "age"
UnreachedBack == ~BackObserved
UnreachedReverse == ~ReverseObserved
UnreachedPayoff == ~PayoffObserved
UnreachedPayoffReverse == ~PayoffReverseObserved
UnreachedRepeat == ~RepeatObserved
UnreachedUndoLatest == ~LatestObserved
UnreachedUndoLater == ~LaterObserved
UnreachedUndoSameDay == ~SameDayLaterObserved
UnreachedCredit == ~CreditObserved
UnreachedAbsorb == ~AbsorbedObserved
UnreachedMaturity == ~(st.profile = "maturity" /\ st.event = "credit")
UnreachedCollision == ~CollisionObserved
UnreachedCommon == ~LocalCommonObserved
UnreachedEmi == ~LocalEmiObserved
UnreachedUnsupported == st.local \notin {"unsupportedDefault","unsupportedWaive"}
UnreachedUndoMissing == st.event # "undoMissing"

ExpectedSplits ==
  /\ Len(ActiveAgeRows) = st.original.count
  /\ \A i \in 1..Len(ActiveAgeRows) :
      /\ ActiveAgeRows[i].due = AgedDue(i)
      /\ ActiveAgeRows[i].p * st.original.count = ExpectedAge
      /\ ActiveAgeRows[i].paid = (IF i = 1 THEN Requested("late") ELSE 0)

ExpectedCurrent ==
  /\ st.hist["age"].on
  /\ st.hist["age"].part = <<ExpectedAge,0,0,0>>
  /\ ExpectedSplits
  /\ Total(st.rows) = ExpectedTotal

InitialAge == st.event = "age" => ExpectedCurrent
BackAccepted == BackObserved => st.result = "ok"
BackRecalculated ==
  BackObserved =>
    /\ ExpectedCurrent
    /\ st.hist["back"].mapping = <<<<20,30>>>>
    /\ st.rows[OriginalDateRow(20)].paid = 30
    /\ ~st.versions[Len(st.versions)].on
    /\ st.versions[Len(st.versions)].part[1] = 150-Requested("anchor")+EarlierCredit

ReverseAccepted == ReverseObserved => st.result = "ok"
ReverseRecalculated ==
  ReverseObserved =>
    /\ ExpectedCurrent
    /\ ~st.hist["back"].on /\ st.hist["back"].mapping = <<>>
    /\ st.rows[OriginalDateRow(20)].paid = 0

PayoffConserved == PayoffObserved => st.result = "ok" /\ Total(st.rows) = 0
PayoffReverseReplaysAge == PayoffReverseObserved => ExpectedCurrent
PayoffReverseBalanceRestored ==
  PayoffReverseObserved => ~st.hist["back"].on /\ Total(st.rows) = 150

RepeatStable == RepeatObserved => Observe(st.rows) = st.before

UndoLatestAccepted == LatestObserved => st.result = "ok"
UndoLatestRestores ==
  LatestObserved =>
    /\ ~st.hist["age"].on /\ Len(ActiveAgeRows) = 0
    /\ Total(st.rows) = ExpectedTotal
    /\ \A i \in 1..3 :
        /\ st.rows[i].due = BaseDates[i]
        /\ st.rows[i].p = 50 + (IF st.profile = "maturity" /\ i=3 THEN EarlierCredit ELSE 0)
        /\ st.rows[i].paid = CASE i = 1 -> Requested("anchor")
                              [] i = 2 -> Requested("back")
                              [] OTHER -> 0

UndoLaterRejected == LaterObserved => st.result = "rejected"
UndoSameDayRejected == SameDayLaterObserved => st.result = "rejected"
UndoLaterPreserves == LaterObserved => Observe(st.rows) = st.before /\ st.hist["age"].on
UndoLaterBalance == LaterObserved => Total(st.rows) = st.before.total
UndoMissingRejected == st.event = "undoMissing" => st.result = "rejected"

AdditionalAmount ==
  CreditObserved =>
    LET last == st.rows[Len(st.rows)]
    IN /\ last.kind = "additional" /\ Unpaid(last) = Requested("cb1")+Requested("cb2")
       /\ Total(st.rows) = ExpectedTotal
AdditionalDate ==
  CreditObserved =>
    LET last == st.rows[Len(st.rows)]
    IN /\ last.kind = "additional"
       /\ last.due = (IF st.hist["cb2"].seen THEN 58 ELSE 56)
       /\ last.from = AgedDue(st.original.count)

AbsorbedOnce == AbsorbedObserved => ExpectedCurrent
AbsorbedDue ==
  AbsorbedObserved =>
    LET xs == SelectSeq(st.rows,LAMBDA rr : rr.credit > 0)
        oldDue == IF st.profile = "equal" THEN 40 ELSE IF st.hist["cb2"].seen THEN 36 ELSE 35
    IN Len(xs) = 1 /\ xs[1].due >= oldDue
MaturityUsesExisting ==
  st.profile = "maturity" /\ st.event = "credit" =>
    Len(st.rows) = 3 /\ st.rows[3].due = 30 /\ st.rows[3].p = 60

CollisionDate ==
  CollisionObserved =>
    IF st.local = "collisionEqual"
    THEN Len(st.rows) = 1 /\ st.rows[1].due = 45 /\ Unpaid(st.rows[1]) = 60 /\ st.rows[1].paid = 5
    ELSE Len(st.rows) = 2 /\ st.rows[1].due = 45 /\ st.rows[2].due = 46
         /\ st.rows[2].from = 45 /\ Unpaid(st.rows[2]) = 0 /\ st.rows[2].paid = 5

CommonAmounts ==
  LocalCommonObserved =>
    IF st.local = "commonFull" THEN st.detail = <<138,60,60,6,2,1>>
    ELSE st.detail = <<134,60,60,4,2,1>>

EmiLift ==
  LocalEmiObserved =>
    CASE st.local = "emiNone" -> st.detail = <<120,3,20,20,0,1>>
      [] st.local = "emiPartial" -> st.detail = <<120,3,10,10,0,1>>
      [] OTHER -> st.detail = <<120,3,0,0,0,0>>

UnsupportedFails ==
  st.local \in {"unsupportedDefault","unsupportedWaive"} =>
    st.result = "rejected" /\ st.rows = <<>>
=============================================================================
