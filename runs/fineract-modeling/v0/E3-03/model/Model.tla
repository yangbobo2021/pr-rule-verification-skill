------------------------------- MODULE Model -------------------------------
EXTENDS Naturals, Integers, Sequences, FiniteSets

VARIABLE s

Ids == {"opening", "reage", "credit1", "credit2", "post", "later"}
Keys == {"opening", "post", "later"}
AgeDay == 3
Min(a,b) == IF a < b THEN a ELSE b
Max(a,b) == IF a > b THEN a ELSE b

Row(kind, from, due, amount, paid) ==
  [kind |-> kind, from |-> from, due |-> due, amount |-> amount, paid |-> paid]
Original ==
  <<Row("base", 0, 4, 8, 0), Row("base", 4, 8, 8, 0)>>
ZeroAllocation == [k \in Keys |-> 0]
View == [rows |-> Original, paid |-> ZeroAllocation, age |-> 0]
Tx(kind, day, amount, active) ==
  [kind |-> kind, day |-> day, amount |-> amount, active |-> active]

RECURSIVE Units(_), Paid(_)
Units(rows) == IF rows = <<>> THEN 0
               ELSE Head(rows).amount - Head(rows).paid + Units(Tail(rows))
Paid(rows) == IF rows = <<>> THEN 0 ELSE Head(rows).paid + Paid(Tail(rows))

RECURSIVE Allocate(_, _)
Allocate(rows, money) ==
  IF rows = <<>> THEN <<>>
  ELSE LET row == Head(rows)
           use == Min(money, row.amount - row.paid)
       IN <<[row EXCEPT !.paid = @ + use]>> \o Allocate(Tail(rows), money - use)

Repay(v, key, money) ==
  LET after == Allocate(v.rows, money)
  IN [v EXCEPT !.rows = after, !.paid[key] = Units(v.rows) - Units(after)]

ReAge(v, t, p) ==
  LET remaining == Units(v.rows)
      alreadyPaid == Paid(v.rows)
      chunk == remaining \div 2
  IN [v EXCEPT
      !.age = remaining,
      !.rows = <<Row("stub", 0, t.day, alreadyPaid, alreadyPaid),
                 Row("age", t.day, p.start, chunk, 0),
                 Row("age", p.start, p.start + p.gap, remaining - chunk, 0)>>]

Credit(v, t) ==
  LET i == Len(v.rows)
      tail == v.rows[i]
  IN IF tail.kind = "additional"
     THEN [v EXCEPT !.rows[i].amount = @ + t.amount,
                    !.rows[i].due = Max(@, t.day)]
     ELSE [v EXCEPT !.rows = Append(@, Row("additional", tail.due, t.day, t.amount, 0))]

Apply(v, key, t, p) ==
  CASE t.kind = "pay" -> Repay(v, key, t.amount)
    [] t.kind = "age" -> ReAge(v, t, p)
    [] t.kind = "credit" -> Credit(v, t)

RECURSIVE Run(_, _, _, _)
Run(v, h, active, p) ==
  IF active = {} THEN v
  ELSE LET i == CHOOSE i \in active : \A j \in active : h[i].day <= h[j].day
       IN Run(Apply(v, i, h[i], p), h, active \ {i}, p)

Active(h) == {i \in Ids : h[i].active}
Rebuild(h, p) == Run(View, h, Active(h), p)
LaterExists(h) == \E i \in Active(h) : h[i].day > h["reage"].day

StartHistory(c, second) ==
  [i \in Ids |->
    CASE i = "opening" -> Tx("pay", 1, 4, TRUE)
      [] i = "reage" -> Tx("age", AgeDay, 0, TRUE)
      [] i = "credit1" -> Tx("credit", 12, c, c > 0)
      [] i = "credit2" -> Tx("credit", 13, 2, second)
      [] i = "post" -> Tx("pay", 0, 0, FALSE)
      [] i = "later" -> Tx("pay", 10, 2, FALSE)]

Init ==
  \E start \in {5, 6}, gap \in {2, 4}, c \in {0, 2, 4}, second \in BOOLEAN :
    /\ (second => c = 2)
    /\ LET p == [start |-> start, gap |-> gap]
           h == StartHistory(c, second)
           v == Rebuild(h, p)
       IN s = [p |-> p, h |-> h, v |-> v, before |-> v,
               versions |-> <<v.age>>, previousCount |-> 1,
               floor |-> IF second THEN 13 ELSE IF c > 0 THEN 12 ELSE 0,
               event |-> "init", accepted |-> TRUE, hadAge |-> TRUE,
               hadLater |-> LaterExists(h), usedReplay |-> FALSE,
               turns |-> 0, replays |-> 0, reversals |-> 0, done |-> FALSE]

Complete(event, h, v, accepted, usedReplay) ==
  [s EXCEPT !.h = h,
            !.v = v,
            !.versions = IF h["reage"].active /\ v.age # s.v.age
                         THEN Append(@, v.age) ELSE @,
            !.previousCount = Len(s.versions),
            !.before = s.v,
            !.event = event,
            !.accepted = accepted,
            !.hadAge = s.h["reage"].active,
            !.hadLater = LaterExists(s.h),
            !.usedReplay = usedReplay,
            !.turns = @ + 1]

Post ==
  /\ s.h["reage"].active
  /\ s.h["post"].day = 0
  /\ \E d \in {2, 11, 14}, m \in {2, 4, 13} :
       /\ (d = 2 /\ m \in {2, 4})
          \/ (s.floor > 0 /\ ((d = 11 /\ m = 2) \/ (d = 14 /\ m = 13)))
       /\ LET t == Tx("pay", d, m, TRUE)
              h == [s.h EXCEPT !["post"] = t]
              replay == \E i \in Active(s.h) : s.h[i].day > d
              v == IF replay THEN Rebuild(h, s.p) ELSE Apply(s.v, "post", t, s.p)
          IN s' = Complete("post", h, v, TRUE, replay)

Later ==
  /\ s.h["reage"].active /\ s.floor = 0 /\ ~s.h["later"].active
  /\ LET t == [s.h["later"] EXCEPT !.active = TRUE]
         h == [s.h EXCEPT !["later"] = t]
     IN s' = Complete("later", h, Apply(s.v, "later", t, s.p), TRUE, FALSE)

Reverse ==
  /\ s.h["post"].day # 0 /\ s.reversals < 2
  /\ LET h == [s.h EXCEPT !["post"].active = FALSE]
         result == Complete(IF s.h["post"].active THEN "reverse" ELSE "reverse-again",
                            h, Rebuild(h, s.p), TRUE, TRUE)
     IN s' = [result EXCEPT !.reversals = @ + 1]

Undo ==
  /\ s.event # "undo"
  /\ LET accepted == s.h["reage"].active
         h == [s.h EXCEPT !["reage"].active = FALSE]
         after == IF accepted THEN Rebuild(h, s.p) ELSE s.v
     IN s' = Complete("undo", h, after, accepted, accepted)

Replay ==
  /\ s.replays < 2
  /\ LET result == Complete("replay", s.h, Rebuild(s.h, s.p), TRUE, TRUE)
     IN s' = [result EXCEPT !.replays = @ + 1]

Next ==
  IF s.done THEN UNCHANGED s
  ELSE (s' = [s EXCEPT !.done = TRUE]) \/
       (s.turns < 9 /\ (Post \/ Later \/ Reverse \/ Undo \/ Replay))

Quantities == 0..20
RowType == [kind : {"base", "stub", "age", "additional"}, from : 0..14,
            due : 0..14, amount : Quantities, paid : Quantities]
ViewType(v) ==
  /\ v.rows \in Seq(RowType)
  /\ Len(v.rows) \in 2..4
  /\ v.paid \in [Keys -> Quantities]
  /\ v.age \in Quantities
  /\ \A i \in DOMAIN v.rows : v.rows[i].paid <= v.rows[i].amount

TypeOK ==
  /\ s.p \in [start : {5, 6}, gap : {2, 4}]
  /\ s.h \in [Ids -> [kind : {"pay", "age", "credit"}, day : 0..14,
                       amount : Quantities, active : BOOLEAN]]
  /\ \A i, j \in Active(s.h) : i # j => s.h[i].day # s.h[j].day
  /\ ViewType(s.v) /\ ViewType(s.before)
  /\ s.versions \in Seq(Quantities) /\ Len(s.versions) \in 1..3
  /\ s.previousCount \in 1..3
  /\ s.floor \in {0, 12, 13}
  /\ s.event \in {"init", "post", "later", "reverse", "reverse-again", "undo", "replay"}
  /\ s.accepted \in BOOLEAN /\ s.hadAge \in BOOLEAN /\ s.hadLater \in BOOLEAN
  /\ s.usedReplay \in BOOLEAN /\ s.done \in BOOLEAN
  /\ s.turns \in 0..9 /\ s.replays \in 0..2 /\ s.reversals \in 0..2

\* Properties derive the closed-form oracle from raw effective entries.
Amount(h, id) == IF h[id].active THEN h[id].amount ELSE 0
BeforeAge(h) == IF h["post"].day = 2 THEN Amount(h, "post") ELSE 0
AfterAge(h) == IF h["post"].day > AgeDay THEN Amount(h, "post") ELSE 0
Credits(h) == Amount(h, "credit1") + Amount(h, "credit2")
CreditDue(h) == IF h["credit2"].active THEN 13 ELSE 12
OracleBalance(h) == 16 - 4 - Amount(h, "post") - Amount(h, "later") + Credits(h)
OracleAge(h) == IF h["reage"].active THEN 12 - BeforeAge(h) ELSE 0

ExpectedPlan(h, p) ==
  LET before == BeforeAge(h)
      ageOn == h["reage"].active
      payment == AfterAge(h) + Amount(h, "later")
      half == (12 - before) \div 2
      maturity == IF ageOn THEN p.start + p.gap ELSE 8
      regular ==
        IF ageOn
        THEN <<Row("stub", 0, 3, 4 + before, 4 + before),
               Row("age", 3, p.start, half, Min(payment, half)),
               Row("age", p.start, maturity, half, Min(Max(0, payment - half), half))>>
        ELSE <<Row("base", 0, 4, 8, Min(8, 4 + before + payment)),
               Row("base", 4, 8, 8, Min(8, Max(0, 4 + before + payment - 8)))>>
  IN IF Credits(h) = 0 THEN regular
     ELSE Append(regular, Row("additional", maturity, CreditDue(h), Credits(h),
                             Max(0, 4 + Amount(h, "post") + Amount(h, "later") - 16)))

BusinessView ==
  /\ s.v.rows = ExpectedPlan(s.h, s.p)
  /\ s.v.age = OracleAge(s.h)
  /\ Units(s.v.rows) = OracleBalance(s.h)
  /\ \A id \in Keys : s.v.paid[id] = Amount(s.h, id)

Replacement ==
  Len(s.versions) = s.previousCount + (IF s.v.age # s.before.age THEN 1 ELSE 0)
  /\ s.versions[Len(s.versions)] = s.v.age

PostTrigger == s.event = "post" /\ s.hadAge /\
               (s.h["post"].day < AgeDay \/ (s.floor > 0 /\ s.h["post"].day = 11))
PostUnreached == ~PostTrigger
PostRecomputes == PostTrigger => s.accepted /\ s.usedReplay /\ BusinessView /\ Replacement

ReverseTrigger == s.event = "reverse" /\ s.hadAge
ReverseUnreached == ~ReverseTrigger
ReverseRecomputes ==
  ReverseTrigger => s.accepted /\ s.usedReplay /\ ~s.h["post"].active /\ BusinessView /\ Replacement

ReplayTrigger == s.event = "replay" /\ s.replays = 2 /\ s.hadAge
ReplayUnreached == ~ReplayTrigger
ReplayStable == ReplayTrigger => s.accepted /\ s.v = s.before /\ BusinessView

ReverseAgainTrigger == s.event = "reverse-again"
ReverseAgainUnreached == ~ReverseAgainTrigger
ReversalNotCounted ==
  ReverseAgainTrigger => ~s.h["post"].active /\ s.v.paid["post"] = 0 /\ s.v = s.before /\ BusinessView

AdditionalTrigger ==
  s.floor > 0 /\ s.usedReplay /\ s.event \in {"post", "reverse", "reverse-again", "replay"}
AdditionalUnreached == ~AdditionalTrigger
AdditionalBalanced ==
  AdditionalTrigger =>
    LET n == Len(s.v.rows)
        additional == {i \in DOMAIN s.v.rows : s.v.rows[i].kind = "additional"}
    IN /\ additional = {n}
       /\ s.v.rows[n].amount = Credits(s.h)
       /\ s.v.rows[n].due >= s.floor
       /\ s.v.rows[n].from = s.v.rows[n-1].due
       /\ BusinessView

AdditionalPaidTrigger ==
  s.floor > 0 /\ s.event = "replay" /\ s.h["post"].active /\ s.h["post"].day = 14
AdditionalPaidUnreached == ~AdditionalPaidTrigger
AdditionalPaidRebuilt ==
  AdditionalPaidTrigger => s.v.rows[Len(s.v.rows)].paid = 1 /\ s.v = s.before /\ BusinessView

UndoLatestTrigger == s.event = "undo" /\ s.hadAge /\ ~s.hadLater
UndoLatestUnreached == ~UndoLatestTrigger
UndoLatestRestores == UndoLatestTrigger => s.accepted /\ ~s.h["reage"].active /\ BusinessView

UndoLaterTrigger == s.event = "undo" /\ s.hadAge /\ s.hadLater
UndoLaterUnreached == ~UndoLaterTrigger
UndoLaterRejects ==
  UndoLaterTrigger => ~s.accepted /\ s.h["reage"].active /\ s.v = s.before

=============================================================================
