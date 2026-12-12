------------------------------- MODULE Model -------------------------------
EXTENDS Integers, Naturals, Sequences, FiniteSets

VARIABLES setup, active, versions, rows, summary, history, job, work, remaining,
          changed, checkpoint, reversedBack, replayCount, outcome

vars == <<setup, active, versions, rows, summary, history, job, work, remaining,
          changed, checkpoint, reversedBack, replayCount, outcome>>

Principal == 1
Interest == 2
Fee == 3
Penalty == 4
Parts == 1..4
Zero == <<0, 0, 0, 0>>
Vector == [Parts -> 0..80]
Plus(a, b) == [i \in Parts |-> a[i] + b[i]]
Minus(a, b) == [i \in Parts |-> a[i] - b[i]]
Sum(a) == a[1] + a[2] + a[3] + a[4]
Min(a, b) == IF a < b THEN a ELSE b
Max(a, b) == IF a > b THEN a ELSE b

Disb == 1
FixedFee == 2
FixedPenalty == 3
FarFee == 4
OriginalPay == 5
BeforeCredit == 6
ReAge == 7
AfterPay == 8
AfterCredit == 9
BackPay == 10
PreAgePay == 11
Events == 1..11
Payments == {OriginalPay, AfterPay, BackPay, PreAgePay}
Charges == {FixedFee, FixedPenalty, FarFee}
Credits == {BeforeCredit, AfterCredit}

Setups == [product : {"emi", "fixed", "zero"}, mode : {"full", "payable"},
           creditWhen : {"none", "before", "after", "settled"}, creditRule : {"principal", "allocated"},
           farFee : BOOLEAN, frequency : {2, 4}, entry : {"same", "earlier"}]

HasPriorCredit == setup.creditWhen \in {"before", "settled"}
PriorSettlement == setup.creditWhen = "settled"
AgeDate == IF HasPriorCredit THEN 7 ELSE 3
Parameters == [start |-> AgeDate + 1, count |-> 2, countDays |-> setup.frequency,
               frequencyType |-> "DAYS", interestMode |-> setup.mode]
EndDate == Parameters.start + Parameters.countDays
Effective(e) ==
    CASE e = Disb -> 0
      [] e \in Charges -> 1
      [] e = OriginalPay -> IF setup.entry = "earlier" THEN 3 ELSE 2
      [] e = BackPay -> 2
      [] e \in {BeforeCredit, PreAgePay} -> 6
      [] e = ReAge -> AgeDate
      [] e = AfterPay -> AgeDate + 1
      [] OTHER -> EndDate + 1

OriginalInput(e) ==
    CASE e = Disb -> 24
      [] e \in {FixedFee, FarFee} -> 2
      [] e = FixedPenalty -> 1
      [] e = OriginalPay -> 8
      [] e = BackPay -> IF setup.entry = "earlier" THEN 4 ELSE 2
      [] e = AfterPay -> 3
      [] e = PreAgePay -> 24
      [] e \in Credits -> 4
      [] OTHER -> 0

ChargeDue(e) == IF e = FarFee THEN 8 ELSE 2
Row(kind, due, billed, paid, floor) ==
    [kind |-> kind, due |-> due, billed |-> billed, paid |-> paid, floor |-> floor, from |-> 0]
RowType == [kind : {"base", "age", "extra"}, due : 0..15, billed : Vector,
            paid : Vector, floor : 0..15, from : 0..15]
Out(r) == Minus(r.billed, r.paid)

RECURSIVE DueTotal(_), PaidTotal(_), OrderRows(_, _)
DueTotal(s) == IF Len(s) = 0 THEN Zero ELSE Plus(Out(Head(s)), DueTotal(Tail(s)))
PaidTotal(s) == IF Len(s) = 0 THEN Zero ELSE Plus(Head(s).paid, PaidTotal(Tail(s)))
OrderRows(s, priorDue) ==
    IF Len(s) = 0 THEN <<>>
    ELSE LET lowest == CHOOSE i \in DOMAIN s :
                \A j \in DOMAIN s : s[i].due <= s[j].due
             r == s[lowest]
         IN <<[r EXCEPT !.from = priorDue]>> \o
            OrderRows(SubSeq(s, 1, lowest - 1) \o SubSeq(s, lowest + 1, Len(s)), r.due)

Regular(s) == SelectSeq(s, LAMBDA r : r.kind /= "extra")
Extra(s) == SelectSeq(s, LAMBDA r : r.kind = "extra")
Maturity(s) == LET normal == Regular(s) IN normal[Len(normal)].due

TemplateRows ==
    LET i == IF setup.product = "zero" THEN 0 ELSE 2
    IN <<Row("base", 2, <<0, i, 0, 0>>, Zero, 0),
         [Row("base", 5, <<0, i, 0, 0>>, Zero, 0) EXCEPT !.from = 2]>>

MapItem(r, v) == [due |-> r.due, part |-> v]
MapType == [due : 0..15, part : Vector]
EmptyResult == [parts |-> Zero, mapping |-> <<>>, over |-> 0, kept |-> TRUE]
ResultOK(r) ==
    /\ r.parts \in Vector /\ r.over \in 0..40 /\ r.kept \in BOOLEAN
    /\ Len(r.mapping) <= 5 /\ \A j \in DOMAIN r.mapping : r.mapping[j] \in MapType
VersionOK(v) ==
    /\ v.gen \in 0..10 /\ v.submitted \in 0..26 /\ v.written \in 0..11
    /\ ResultOK(v.result)
    /\ v.parameter \in [start : 0..15, count : 2..2, countDays : {2, 4},
                           frequencyType : {"DAYS"}, interestMode : {"full", "payable"}]
OriginalVersion(e) ==
    [gen |-> 0, submitted |-> IF e = BackPay THEN 16 ELSE Effective(e),
     written |-> e, result |-> EmptyResult, parameter |-> Parameters]

EmptyWork == [rows |-> TemplateRows, out |-> [e \in Events |-> EmptyResult], applied |-> <<>>]

AddAt(s, at, v, floor) ==
    [s EXCEPT ![at].billed = Plus(@, v), ![at].floor = Max(@, floor)]

AddExtra(s, d, v) ==
    LET tail == Len(s)
    IN IF s[tail].kind = "extra"
       THEN OrderRows([AddAt(s, tail, v, d) EXCEPT ![tail].due = Max(@, d)], 0)
       ELSE OrderRows(Append(s, Row("extra", d, v, Zero, d)), 0)

ApplyCharge(s, e) ==
    LET d == ChargeDue(e)
        v == IF e = FixedPenalty THEN <<0, 0, 0, OriginalInput(e)>> ELSE <<0, 0, OriginalInput(e), 0>>
    IN IF d > s[Len(s)].due THEN AddExtra(s, d, v)
       ELSE LET i == CHOOSE i \in DOMAIN s : /\ s[i].due >= d
                                            /\ \A j \in 1..(i - 1) : s[j].due < d
            IN AddAt(s, i, v, 0)

PaymentOrder == <<Penalty, Fee, Interest, Principal>>
CreditOrder == <<Interest, Fee, Principal, Penalty>>
RECURSIVE Allocate(_, _, _)
Allocate(available, amt, order) ==
    IF Len(order) = 0 THEN Zero
    ELSE LET c == Head(order)
             used == Min(amt, available[c])
         IN [Allocate(available, amt - used, Tail(order)) EXCEPT ![c] = used]

RECURSIVE PayRows(_, _)
PayRows(s, amt) ==
    IF Len(s) = 0 THEN [rows |-> <<>>, totals |-> Zero, mapping |-> <<>>, left |-> amt]
    ELSE LET r == Head(s)
             paid == Allocate(Out(r), amt, PaymentOrder)
             tail == PayRows(Tail(s), amt - Sum(paid))
             links == IF Sum(paid) = 0 THEN tail.mapping ELSE <<MapItem(r, paid)>> \o tail.mapping
         IN [rows |-> <<[r EXCEPT !.paid = Plus(@, paid)]>> \o tail.rows,
             totals |-> Plus(paid, tail.totals), mapping |-> links, left |-> tail.left]

CreditParts(w, e) ==
    IF setup.creditRule = "principal" THEN <<OriginalInput(e), 0, 0, 0>>
    ELSE Allocate(w.out[OriginalPay].parts, OriginalInput(e), CreditOrder)

ApplyCredit(s, date, v) ==
    IF date > Maturity(s) THEN AddExtra(s, date, v)
    ELSE LET at == CHOOSE i \in DOMAIN s : /\ s[i].kind /= "extra" /\ s[i].due >= date
             /\ \A j \in 1..(i - 1) : s[j].kind = "extra" \/ s[j].due < date
         IN AddAt(s, at, v, 0)

AdjustedParts(s, p) ==
    LET regular == DueTotal(Regular(s))
        extra == DueTotal(Extra(s))
        all == DueTotal(s)
        interest ==
            CASE p.interestMode = "full" -> all[Interest]
              [] setup.product = "zero" -> 0
              [] setup.product = "fixed" ->
                    IF AgeDate < Maturity(s) THEN 3 ELSE 4
              [] OTHER ->
                    (IF AgeDate < Maturity(s) THEN Max(0, regular[Interest] - 1) ELSE regular[Interest])
                    + extra[Interest]
    IN <<regular[Principal] + extra[Principal], interest, all[Fee], all[Penalty]>>

RoundHalfEven(n) == (n \div 2) + IF n % 4 = 3 THEN 1 ELSE 0
FirstPart(v) ==
    LET i == RoundHalfEven(v[Interest])
        f == RoundHalfEven(v[Fee])
        x == RoundHalfEven(v[Penalty])
    IN <<RoundHalfEven(Sum(v)) - i - f - x, i, f, x>>

BuildAgeRows(s, p, amount) ==
    LET oldExtra == Extra(s)
        normal == Regular(s)
        priorRows == SelectSeq(normal, LAMBDA r : r.due < AgeDate)
        past == [i \in DOMAIN priorRows |-> [priorRows[i] EXCEPT !.billed = priorRows[i].paid]]
        future == SelectSeq(normal, LAMBDA r : r.due >= AgeDate)
        holders == IF Len(future) = 0 THEN <<>> ELSE
                   LET paid == PaidTotal(future)
                   IN IF setup.product = "emi" \/ Sum(paid) > 0
                      THEN <<Row("age", AgeDate, paid, paid, 0)>> ELSE <<>>
        first == FirstPart(amount)
        generated == <<Row("age", p.start, first, Zero, 0),
                        Row("age", p.start + p.countDays, Minus(amount, first), Zero, 0)>>
        eligible == IF Len(oldExtra) = 0 THEN FALSE
                    ELSE IF setup.product = "emi" THEN
                         LET r == Head(oldExtra)
                             v == Out(r)
                             remnantAfterModelLift == Sum(r.billed) - v[Principal] - v[Interest]
                         IN /\ remnantAfterModelLift > 0
                            /\ (r.due > p.start + p.countDays \/ Sum(r.paid) > 0)
                    ELSE TRUE
        ext == IF eligible THEN <<[Head(oldExtra) EXCEPT !.billed = Head(oldExtra).paid]>> ELSE <<>>
        index == Len(s) - Len(past) - Len(holders)
        canMerge == IF setup.product = "emi" \/ Len(ext) = 0 \/ index \notin DOMAIN generated THEN FALSE
                    ELSE /\ Head(ext).due >= AgeDate /\ Head(ext).due <= generated[index].due
        used == IF canMerge THEN
                    [generated EXCEPT ![index].floor = Head(ext).floor,
                                      ![index].billed = Plus(@, Head(ext).paid),
                                      ![index].paid = Head(ext).paid]
                ELSE generated
    IN OrderRows(past \o holders \o used \o (IF canMerge THEN <<>> ELSE ext), 0)

Execute(w, e) ==
    LET result ==
        CASE e = Disb ->
              [rows |-> [w.rows EXCEPT ![1].billed[Principal] = OriginalInput(e) \div 2,
                                        ![2].billed[Principal] = OriginalInput(e) \div 2],
               value |-> [EmptyResult EXCEPT !.parts = <<OriginalInput(e), 0, 0, 0>>]]
          [] e \in Charges -> [rows |-> ApplyCharge(w.rows, e), value |-> EmptyResult]
          [] e \in Payments ->
              LET pay == PayRows(w.rows, OriginalInput(e))
              IN [rows |-> pay.rows, value |-> [EmptyResult EXCEPT !.parts = pay.totals,
                                         !.mapping = pay.mapping, !.over = pay.left]]
          [] e \in Credits ->
              LET v == CreditParts(w, e)
              IN [rows |-> ApplyCredit(w.rows, Effective(e), v),
                  value |-> [EmptyResult EXCEPT !.parts = v]]
          [] OTHER ->
              LET p == versions[e].parameter
                  v == AdjustedParts(w.rows, p)
              IN [rows |-> IF Sum(v) = 0 THEN w.rows ELSE BuildAgeRows(w.rows, p, v),
                  value |-> [EmptyResult EXCEPT !.parts = v, !.kept = (Sum(v) > 0)]]
    IN [w EXCEPT !.rows = result.rows, !.out[e] = result.value, !.applied = Append(@, e)]

Before(a, b) ==
    \/ Effective(a) < Effective(b)
    \/ /\ Effective(a) = Effective(b)
       /\ \/ versions[a].submitted < versions[b].submitted
          \/ /\ versions[a].submitted = versions[b].submitted
             /\ \/ versions[a].written < versions[b].written
                \/ /\ versions[a].written = versions[b].written /\ a < b

Stored(cmd) == [rows |-> rows, summary |-> summary, active |-> active,
                ageGen |-> versions[ReAge].gen,
                results |-> IF cmd = "repeat" THEN [e \in Events |-> versions[e].result] ELSE 0]
Commands == {"seed", "book", "reverse", "late", "credit", "repeat", "undo"}
Idle == "idle"
Init ==
    /\ setup \in Setups
    /\ setup.creditWhen = "none" => setup.creditRule = "principal"
    /\ setup.frequency = 4 => setup.farFee \/ PriorSettlement
    /\ setup.entry = "earlier" => ~setup.farFee
    /\ PriorSettlement =>
        /\ setup.product = "emi" /\ setup.creditRule = "principal"
        /\ ~setup.farFee /\ setup.entry = "same"

    /\ active = {Disb, FixedFee, FixedPenalty, OriginalPay, ReAge}
                  \cup (IF setup.farFee THEN {FarFee} ELSE {})
                  \cup (IF HasPriorCredit THEN {BeforeCredit} ELSE {})
                  \cup (IF PriorSettlement THEN {PreAgePay} ELSE {})
    /\ versions = [e \in Events |-> OriginalVersion(e)]
    /\ rows = <<>>
    /\ summary = Zero
    /\ history = <<>>
    /\ job = "seed"
    /\ work = EmptyWork
    /\ remaining = active
    /\ changed = {}
    /\ checkpoint = Stored("seed")
    /\ reversedBack = FALSE
    /\ replayCount = 0
    /\ outcome = "pending"

ChangeNeedsReplacement(e, res) ==
    /\ e \in checkpoint.active
    /\ e \notin Charges
    /\ \/ res.parts /= versions[e].result.parts
       \/ res.over /= versions[e].result.over
       \/ ~res.kept
       \/ \E q \in changed : Effective(q) = Effective(e)

StepReplay ==
    /\ job \in Commands
    /\ remaining /= {}
    /\ LET e == CHOOSE e \in remaining : \A q \in remaining \ {e} : Before(e, q)
           w == Execute(work, e)
       IN /\ work' = w
          /\ remaining' = remaining \ {e}
          /\ changed' = IF job /= "seed" /\ ChangeNeedsReplacement(e, w.out[e])
                         THEN changed \cup {e} ELSE changed
    /\ UNCHANGED <<setup, active, versions, rows, summary, history, job,
                   checkpoint, reversedBack, replayCount, outcome>>

CommitTime == IF job = "seed" THEN AgeDate ELSE IF job = "late" THEN Effective(AfterPay)
              ELSE IF job = "credit" THEN Effective(AfterCredit) ELSE 16 + Len(history)
NewWritten(e) == 1 + Cardinality({i \in DOMAIN work.applied : Before(work.applied[i], e)})
Commit ==
    /\ job \in Commands
    /\ remaining = {}
    /\ rows' = work.rows
    /\ summary' = DueTotal(work.rows)
    /\ active' = {e \in active : work.out[e].kept}
    /\ versions' = [e \in Events |->
           IF e \in changed
           THEN [versions[e] EXCEPT !.gen = @ + 1, !.submitted = CommitTime,
                                    !.written = NewWritten(e), !.result = work.out[e]]
           ELSE IF e \in active THEN [versions[e] EXCEPT !.result = work.out[e]] ELSE versions[e]]
    /\ history' = Append(history, job)
    /\ job' = Idle
    /\ outcome' = "success"
    /\ UNCHANGED <<setup, work, remaining, changed, checkpoint, reversedBack, replayCount>>

Begin(cmd, newActive, reinit) ==
    /\ job' = cmd
    /\ active' = newActive
    /\ work' = IF reinit THEN EmptyWork
               ELSE [rows |-> rows, out |-> [e \in Events |-> versions[e].result], applied |-> <<>>]
    /\ remaining' = IF reinit THEN newActive ELSE newActive \ active
    /\ changed' = {}
    /\ checkpoint' = Stored(cmd)
    /\ outcome' = "pending"
    /\ UNCHANGED <<setup, versions, rows, summary, history>>

LatestRestores == ReAge \in active
HasLater(s) == \E e \in s.active \ Charges : Effective(e) > AgeDate

Start ==
    /\ job = Idle /\ Len(history) < 8
    /\ LET hasBooked == \E i \in DOMAIN history : history[i] = "book"
       IN \/ /\ LatestRestores /\ ~hasBooked
              /\ Begin("book", active \cup {BackPay}, TRUE)
              /\ UNCHANGED <<reversedBack, replayCount>>
           \/ /\ LatestRestores /\ BackPay \in active /\ replayCount = 0
              /\ Begin("reverse", active \ {BackPay}, TRUE)
              /\ reversedBack' = TRUE /\ UNCHANGED replayCount
           \/ /\ LatestRestores /\ ~PriorSettlement /\ AfterPay \notin active /\ ~hasBooked
              /\ Begin("late", active \cup {AfterPay}, setup.product = "emi")
              /\ UNCHANGED <<reversedBack, replayCount>>
           \/ /\ LatestRestores /\ setup.creditWhen = "after" /\ AfterCredit \notin active
              /\ ~hasBooked /\ AfterPay \in active
              /\ Begin("credit", active \cup {AfterCredit}, setup.product = "emi")
              /\ UNCHANGED <<reversedBack, replayCount>>
           \/ /\ LatestRestores /\ (reversedBack \/ BackPay \in active) /\ replayCount < 2
              /\ Begin("repeat", active, TRUE)
              /\ replayCount' = replayCount + 1 /\ UNCHANGED reversedBack
           \/ /\ LatestRestores
              /\ Begin("undo", active \ {ReAge}, TRUE)
              /\ UNCHANGED <<reversedBack, replayCount>>

Next == StepReplay \/ Commit \/ Start \/ (job = Idle /\ UNCHANGED vars)

RowsOK(s) == Len(s) <= 5 /\ \A i \in DOMAIN s : s[i] \in RowType
TypeOK ==
    /\ setup \in Setups
    /\ active \subseteq Events
    /\ DOMAIN versions = Events /\ \A e \in Events : VersionOK(versions[e])
    /\ RowsOK(rows)
    /\ summary \in Vector
    /\ Len(history) <= 8 /\ \A i \in DOMAIN history : history[i] \in Commands
    /\ job \in Commands \cup {Idle}
    /\ RowsOK(work.rows)
    /\ DOMAIN work.out = Events /\ \A e \in Events : ResultOK(work.out[e])
    /\ Len(work.applied) <= 11 /\ \A i \in DOMAIN work.applied : work.applied[i] \in Events
    /\ remaining \subseteq Events /\ changed \subseteq Events
    /\ reversedBack \in BOOLEAN
    /\ replayCount \in 0..2
    /\ outcome \in {"pending", "success", "rejected"}

\* Observations and independent expectations from the fixture and submitted actions.
Finished(cmd) == IF job = Idle /\ Len(history) > 0 THEN history[Len(history)] = cmd ELSE FALSE
Recorded(cmd) == \E i \in DOMAIN history : history[i] = cmd
Correction == Finished("book") \/ Finished("reverse")
ExpectedBack == IF Recorded("book") /\ ~Recorded("reverse") THEN (IF setup.entry = "earlier" THEN 4 ELSE 2) ELSE 0
ExpectedLate == IF Recorded("late") THEN 3 ELSE 0
ContractInterest == IF setup.product = "zero" THEN 0 ELSE 2
FirstPaymentPrincipal == 8 - 2 - 1 - ContractInterest

ExpectedCredit ==
    LET prePaid == IF setup.entry = "earlier" THEN ExpectedBack ELSE 0
        originalInterest == Max(0, ContractInterest - Max(0, prePaid - 3))
        originalFee == Max(0, 2 - Max(0, prePaid - 1))
        restoredFee == Min(4 - originalInterest, originalFee)
    IN IF setup.creditRule = "principal" THEN <<4, 0, 0, 0>>
       ELSE <<4 - originalInterest - restoredFee, originalInterest, restoredFee, 0>>

BeforeCreditParts == IF HasPriorCredit THEN ExpectedCredit ELSE Zero
AfterCreditParts == IF Recorded("credit") THEN ExpectedCredit ELSE Zero
FeeResidual == IF setup.farFee THEN 2 ELSE 0
ExpectedPreAgePayment == IF PriorSettlement THEN 24 ELSE 0
RequiredAgeParts ==
    IF PriorSettlement THEN <<3 - ExpectedBack, 0, 0, 0>>
    ELSE <<24 - FirstPaymentPrincipal - ExpectedBack + BeforeCreditParts[Principal],
      (IF setup.mode = "payable" /\ AgeDate = 3 THEN Min(1, ContractInterest) ELSE ContractInterest)
          + BeforeCreditParts[Interest],
      FeeResidual + BeforeCreditParts[Fee], BeforeCreditParts[Penalty]>>

DueAt(ds) == SelectSeq(rows, LAMBDA r : r.due = ds)
NewPeriods == SelectSeq(rows, LAMBDA r : r.kind = "age" /\ r.due > AgeDate)
ExpectedBaseGross == <<24 + BeforeCreditParts[Principal] + AfterCreditParts[Principal],
                       2 * ContractInterest + BeforeCreditParts[Interest] + AfterCreditParts[Interest],
                       2 + FeeResidual + BeforeCreditParts[Fee] + AfterCreditParts[Fee],
                       1 + BeforeCreditParts[Penalty] + AfterCreditParts[Penalty]>>

RECURSIVE MapTotal(_, _), PaymentsFor(_, _, _)
MapTotal(m, d) ==
    IF Len(m) = 0 THEN Zero
    ELSE LET remainingTotal == MapTotal(Tail(m), d)
         IN IF Head(m).due = d THEN Plus(Head(m).part, remainingTotal) ELSE remainingTotal
PaymentsFor(ps, d, i) ==
    IF i > Cardinality(Payments) THEN Zero
    ELSE LET e == <<OriginalPay, AfterPay, BackPay, PreAgePay>>[i]
             rest == PaymentsFor(ps, d, i + 1)
         IN IF e \in ps THEN Plus(MapTotal(versions[e].result.mapping, d), rest) ELSE rest

AllocationConserved ==
    /\ \A e \in Payments \cap active : Sum(versions[e].result.parts) + versions[e].result.over = OriginalInput(e)
    /\ \A i \in DOMAIN rows : PaymentsFor(active, rows[i].due, 1) = rows[i].paid
    /\ Sum(PaidTotal(rows)) = 8 + ExpectedBack + ExpectedLate + ExpectedPreAgePayment

PaidBalanceNeverRepeated ==
    BackPay \notin active /\ Sum(PaidTotal(rows)) = 8 + ExpectedLate + ExpectedPreAgePayment

EffectiveSequence ==
    /\ Len(work.applied) = Cardinality(active)
    /\ {work.applied[i] : i \in DOMAIN work.applied} = active
    /\ \A i, j \in DOMAIN work.applied : i < j => Effective(work.applied[i]) <= Effective(work.applied[j])
    /\ BackPay \in active => (\E i, j \in DOMAIN work.applied :
                          /\ work.applied[i] = OriginalPay /\ work.applied[j] = BackPay
                          /\ (j < i) = (setup.entry = "earlier"))

BookPoint == Finished("book")
NoBookPoint == ~BookPoint
BackPaymentAccepted == BookPoint => (outcome = "success" /\ BackPay \in active)
ReversePoint == Finished("reverse")
NoReversePoint == ~ReversePoint
ReversalAccepted == ReversePoint => (outcome = "success" /\ BackPay \notin active)
CorrectionPoint == Correction
NoCorrectionPoint == ~CorrectionPoint
ChronologicalReprocessing == CorrectionPoint => EffectiveSequence
CorrectionAllocations == CorrectionPoint => AllocationConserved
CorrectionAmount == CorrectionPoint => versions[ReAge].result.parts = RequiredAgeParts
CorrectionParameter == CorrectionPoint =>
    /\ versions[ReAge].parameter = Parameters
    /\ versions[ReAge].gen > checkpoint.ageGen
    /\ ReAge \in active
CorrectionPlanDates == CorrectionPoint =>
    /\ Len(NewPeriods) = Parameters.count
    /\ NewPeriods[1].due = AgeDate + 1
    /\ NewPeriods[2].due = AgeDate + 1 + setup.frequency
    /\ \A i \in 2..Len(rows) : rows[i].from = rows[i - 1].due
CorrectionBalances == CorrectionPoint =>
    Sum(summary) = Sum(RequiredAgeParts) - ExpectedLate + Sum(AfterCreditParts)
ReversalDropsPayment == ReversePoint => PaidBalanceNeverRepeated

RepeatPoint == Finished("repeat") /\ replayCount = 2
NoRepeatPoint == ~RepeatPoint
SameHistoryReplay == RepeatPoint =>
    /\ active = checkpoint.active
    /\ rows = checkpoint.rows
    /\ summary = checkpoint.summary
    /\ \A e \in active : versions[e].result = checkpoint.results[e]

ExtraPoint == CorrectionPoint /\
    (setup.farFee \/ HasPriorCredit \/ Recorded("credit"))
NoExtraPoint == ~ExtraPoint
ExtraDueIsSafe == ExtraPoint =>
    /\ Len(Extra(rows)) <= 1
    /\ \A i \in DOMAIN rows : rows[i].floor > 0 => rows[i].due >= rows[i].floor
    /\ \A i \in DOMAIN checkpoint.rows :
         LET previous == checkpoint.rows[i] IN
         (previous.kind = "extra" /\ Len(Extra(rows)) > 0) => Head(Extra(rows)).due >= previous.due
ExtraCreditAllocation == ExtraPoint =>
    DueTotal(Extra(rows)) = (IF Recorded("credit") THEN ExpectedCredit ELSE Zero)

ExtraBalanceOnce == ExtraPoint =>
    Sum(summary) = Sum(RequiredAgeParts) - ExpectedLate + Sum(AfterCreditParts)

ExtraAdjustmentPoint == CorrectionPoint /\ Recorded("credit")
    /\ setup.entry = "earlier" /\ setup.creditRule = "allocated"
NoExtraAdjustmentPoint == ~ExtraAdjustmentPoint
ExtraChangesWithAllocation == ExtraAdjustmentPoint =>
    /\ DueTotal(Extra(rows)) = ExpectedCredit
    /\ DueTotal(Extra(rows)) /= DueTotal(Extra(checkpoint.rows))

ExtraSettledPoint == CorrectionPoint /\ PriorSettlement
NoExtraSettledPoint == ~ExtraSettledPoint
ExtraSettlementPreserved == ExtraSettledPoint =>
    /\ Len(Extra(rows)) = 1
    /\ Head(Extra(rows)).due = 6
    /\ Head(Extra(rows)).paid = <<1 + ExpectedBack, 0, 0, 0>>
    /\ Out(Head(Extra(rows))) = Zero
    /\ MapTotal(versions[PreAgePay].result.mapping, 6) = Head(Extra(rows)).paid

UndoLatestPoint == Finished("undo") /\ ~HasLater(checkpoint)
NoUndoLatestPoint == ~UndoLatestPoint
UndoLatestSucceeds == UndoLatestPoint => outcome = "success" /\ ReAge \notin active
RequiredUndoBalance ==
    IF PriorSettlement THEN <<3 - ExpectedBack, 0, 0, 0>>
    ELSE Minus(ExpectedBaseGross, <<FirstPaymentPrincipal + ExpectedBack, ContractInterest, 2, 1>>)
UndoRestores == UndoLatestPoint =>
    /\ Len(Regular(rows)) = 2
    /\ Regular(rows)[1].due = 2 /\ Regular(rows)[2].due = 5
    /\ \A i \in DOMAIN rows : rows[i].kind /= "age"
    /\ summary = RequiredUndoBalance
    /\ AllocationConserved

UndoLaterPoint == Finished("undo") /\ HasLater(checkpoint)
NoUndoLaterPoint == ~UndoLaterPoint
UndoLaterRejected == UndoLaterPoint => outcome = "rejected"
UndoLaterPreserves == UndoLaterPoint =>
    /\ rows = checkpoint.rows
    /\ summary = checkpoint.summary
    /\ active = checkpoint.active

=============================================================================
