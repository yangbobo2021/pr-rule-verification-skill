---- MODULE Model ----
EXTENDS Naturals, Sequences, FiniteSets

VARIABLES setup, book, archived, periods, seen, event, previous, tries
vars == <<setup, book, archived, periods, seen, event, previous, tries>>

Pre == 1
Recast == 2
Back == 3
Late == 4
Slots == {Pre, Recast, Back, Late}
Days == [i \in 1..4 |-> <<1, 3, 2, 10>>[i]]
OriginalFeeDue == 8
Principal == 12
Types == {"age", "amort"}
Setups == [mode : Types, start : {4, 5}, step : {1, 2}, count : {2, 3},
           fee : {0, 2}, pre : {0, 2}]
Min(a, b) == IF a < b THEN a ELSE b
Max(a, b) == IF a > b THEN a ELSE b
Round(a, b) == (2*a + b) \div (2*b)

RECURSIVE Sum(_)
Sum(s) == IF Len(s) = 0 THEN 0 ELSE Head(s) + Sum(Tail(s))

Row(n, from, due, kind, p, f, paidP, paidF) ==
    [n |-> n, from |-> from, due |-> due, kind |-> kind,
     p |-> p, f |-> f, paidP |-> paidP, paidF |-> paidF]
Original ==
    <<Row(1, 0, 2, "base", 4, 0, 0, 0),
      Row(2, 2, 4, "base", 4, 0, 0, 0),
      Row(3, 4, 6, "base", 4, 0, 0, 0)>>
PRem(r) == r.p - r.paidP
FRem(r) == r.f - r.paidF
AllP(ps) == Sum([i \in 1..Len(ps) |-> PRem(ps[i])])
AllF(ps) == Sum([i \in 1..Len(ps) |-> FRem(ps[i])])
DueTotal(ps) == AllP(ps) + AllF(ps)

RECURSIVE Number(_, _, _)
Number(ps, i, from) ==
    IF Len(ps) = 0 THEN <<>>
    ELSE <<[Head(ps) EXCEPT !.n = i, !.from = from]>>
         \o Number(Tail(ps), i+1, Head(ps).due)

RECURSIVE Order(_)
Order(ps) ==
    IF Len(ps) = 0 THEN <<>>
    ELSE LET first == CHOOSE i \in 1..Len(ps):
                         \A j \in 1..Len(ps):
                             \/ ps[i].due < ps[j].due
                             \/ ps[i].due = ps[j].due /\
                                (ps[i].from < ps[j].from \/
                                 (ps[i].from = ps[j].from /\ i <= j))
         IN <<ps[first]>> \o Order(SubSeq(ps, 1, first-1) \o SubSeq(ps, first+1, Len(ps)))

Fee(ps, f) ==
    IF f = 0 THEN ps
    ELSE Append(ps, Row(Len(ps)+1, ps[Len(ps)].due, OriginalFeeDue, "fee", 0, f, 0, 0))

Money(p, f, left) == [p |-> p, f |-> f, left |-> left]
NoMoney == Money(0, 0, 0)
Record(input, live, auto, rev, p, f, left) ==
    [input |-> input, live |-> live, auto |-> auto, rev |-> rev,
     money |-> Money(p, f, left)]
Blank == Record(0, FALSE, FALSE, 0, 0, 0, 0)
BlankBook == [i \in Slots |-> Blank]
BlankMap == [i \in Slots |-> <<>>]
View(ps, b, m) == [rows |-> ps, tx |-> b, maps |-> m, total |-> DueTotal(ps)]

Remaining(row, key) == IF key = "p" THEN PRem(row) ELSE FRem(row)
Paid(row, key, amount) ==
    IF key = "p" THEN [row EXCEPT !.paidP = @ + amount]
    ELSE [row EXCEPT !.paidF = @ + amount]

Sign(x, y) == IF x < y THEN 0 ELSE IF x = y THEN 1 ELSE 2

RECURSIVE AllocateRows(_, _, _, _, _, _, _)
AllocateRows(ps, n, day, dueClass, key, left, mapping) ==
    IF n > Len(ps) \/ left = 0 THEN [rows |-> ps, left |-> left, maps |-> mapping]
    ELSE LET row == ps[n]
             portion == IF Sign(row.due, day) = dueClass
                        THEN Min(left, Remaining(row, key)) ELSE 0
             np == [ps EXCEPT ![n] = Paid(@, key, portion)]
             nm == IF portion = 0 THEN mapping
                   ELSE Append(mapping, [n |-> row.n, due |-> row.due, key |-> key, amount |-> portion])
         IN AllocateRows(np, n+1, day, dueClass, key, left-portion, nm)

RECURSIVE AllocateBuckets(_, _, _, _, _)
AllocateBuckets(ps, bucket, day, left, mapping) ==
    IF bucket = 6 THEN [rows |-> ps, left |-> left, maps |-> mapping]
    ELSE LET out == AllocateRows(ps, 1, day, bucket \div 2,
                                 IF bucket % 2 = 0 THEN "f" ELSE "p", left, mapping)
         IN AllocateBuckets(out.rows, bucket+1, day, out.left, out.maps)

MapTotal(ms, key) == Sum([i \in 1..Len(ms) |-> IF ms[i].key = key THEN ms[i].amount ELSE 0])
MakePay(ps, day, amount) ==
    LET result == AllocateBuckets(ps, 0, day, amount, <<>>)
    IN [rows |-> result.rows, maps |-> result.maps,
        money |-> Money(MapTotal(result.maps, "p"), MapTotal(result.maps, "f"), result.left),
        zero |-> FALSE]

ReAmort(ps) ==
    LET due == ps[1]
        lift == PRem(due)
        cut == Round(lift, 2)
        updated == [ps EXCEPT ![1].p = due.paidP,
                              ![2].p = @ + cut,
                              ![3].p = @ + (lift-cut)]
    IN [rows |-> updated, money |-> Money(lift, 0, 0), maps |-> <<>>, zero |-> lift = 0]

AgeInsert(ps, row) ==
    IF row.n > Len(ps) THEN Append(ps, row)
    ELSE LET target == ps[row.n]
         IN IF target.kind = "fee" /\ target.due > row.due
            THEN SubSeq(ps, 1, row.n-1) \o <<row>> \o SubSeq(ps, row.n, Len(ps))
            ELSE [ps EXCEPT ![row.n] =
                       [row EXCEPT !.paidP = target.paidP, !.p = @ + target.paidP,
                                   !.f = target.f, !.paidF = target.paidF]]

RECURSIVE AgeBuild(_, _, _, _, _)
AgeBuild(ps, a, n, prevDue, lift) ==
    IF n > a.count THEN ps
    ELSE LET due == a.start + (n-1)*a.step
             base == Round(lift, a.count)
             amount == IF n = a.count THEN lift - (a.count-1)*base ELSE base
             row == Row(2+n, prevDue, due, "age", amount, 0, 0, 0)
         IN AgeBuild(AgeInsert(ps,row), a, n+1, due, lift)

ReAge(ps, a) ==
    LET lift == AllP(ps)
        early == ps[2].paidP + ps[3].paidP
        previousDue == ps[1].due
        first == [ps[1] EXCEPT !.p = @ - PRem(ps[1])]
        stub == Row(2, previousDue, 3, "stub", early, 0, early, 0)
        raw == <<first, stub>>
               \o [i \in 1..(Len(ps)-1) |-> [ps[i+1] EXCEPT !.p = 0, !.paidP = 0, !.n = @ + 1]]
        built == AgeBuild(raw, a, 1, 3, lift)
        retained == SelectSeq(built, LAMBDA r: r.kind # "base" \/ r.n = 1)
    IN [rows |-> IF lift = 0 THEN ps ELSE Number(Order(retained), 1, 0),
        money |-> Money(lift, 0, 0), maps |-> <<>>, zero |-> lift = 0]

Derived(C, a, i, input) ==
    IF i # Recast THEN MakePay(C.rows, Days[i], input)
    ELSE IF a.mode = "amort" THEN ReAmort(C.rows) ELSE ReAge(C.rows, a)

SlotsInOrder == <<Pre, Back, Recast, Late>>

Refresh(cur, a, i, t, replace) ==
    LET outcome == Derived(cur.view, a, i, t.input)
        changed == replace /\ t.rev > 0 /\ t.money # outcome.money
        item == [t EXCEPT !.money = outcome.money,
                          !.live = ~outcome.zero, !.auto = outcome.zero,
                          !.rev = IF changed THEN @+1 ELSE Max(@, 1)]
        mapped == [cur.view.maps EXCEPT ![i] = outcome.maps]
    IN [view |-> View(outcome.rows, [cur.view.tx EXCEPT ![i] = item], mapped),
        archives |-> IF changed THEN cur.archives \cup {<<i, t.rev>>} ELSE cur.archives]

RECURSIVE ReplayTx(_, _, _, _)
ReplayTx(cur, a, old, pos) ==
    IF pos > Len(SlotsInOrder) THEN cur
    ELSE LET i == SlotsInOrder[pos]
             t == old[i]
         IN ReplayTx(IF t.live THEN Refresh(cur, a, i, t, TRUE) ELSE cur, a, old, pos+1)

Replay(a, old, archive) ==
    \* Regenerate from terms; the old N+1 is discarded and its originating charge is then replayed.
    ReplayTx([view |-> View(Fee(Original, a.fee), old, BlankMap), archives |-> archive], a, old, 1)

OpenTx(amount) == [Blank EXCEPT !.input = amount, !.live = TRUE]
Increase(b, slot, amount) == [b EXCEPT ![slot] = OpenTx(amount)]
ManualReverse(b, slot) == [b EXCEPT ![slot].live = FALSE, ![slot].auto = FALSE]
RecordObs == View(periods, book, seen)
SetResult(out) == /\ book' = out.view.tx /\ archived' = out.archives
                  /\ periods' = out.view.rows /\ seen' = out.view.maps

Init ==
    /\ setup \in Setups
    /\ IF setup.mode = "amort" THEN <<setup.start, setup.step, setup.count>> = <<4, 1, 2>> ELSE TRUE
    /\ book = BlankBook
    /\ archived = {}
    /\ periods = Original
    /\ seen = BlankMap
    /\ event = "open"
    /\ previous = RecordObs
    /\ tries = 0

PostRecast ==
    /\ event = "open"
    /\ LET initial == IF setup.pre > 0 THEN Increase(book, Pre, setup.pre) ELSE book
           before == Replay(setup, initial, archived)
       IN SetResult(Refresh(before, setup, Recast, OpenTx(0), FALSE))
    /\ event' = "recast"
    /\ UNCHANGED <<setup, tries, previous>>

PostBack(amount) ==
    /\ event # "open" /\ book[Recast].live /\ book[Back].input = 0
    /\ SetResult(Replay(setup, Increase(book, Back, amount), archived))
    /\ event' = "back"
    /\ UNCHANGED <<setup, tries, previous>>

PostLate(amount) ==
    /\ event # "open" /\ book[Recast].live /\ book[Late].input = 0
    /\ SetResult(Refresh([view |-> RecordObs, archives |-> archived], setup, Late, OpenTx(amount), FALSE))
    /\ event' = "late"
    /\ UNCHANGED <<setup, tries, previous>>

ReverseBack ==
    /\ book[Back].live
    /\ SetResult(Replay(setup, ManualReverse(book, Back), archived \cup {<<Back, book[Back].rev>>}))
    /\ event' = "reverse"
    /\ previous' = RecordObs
    /\ UNCHANGED <<setup, tries>>

RepeatReplay ==
    /\ tries < 2 /\ book[Recast].rev > 0
    /\ SetResult(Replay(setup, book, archived))
    /\ event' = "repeat"
    /\ previous' = RecordObs
    /\ tries' = tries+1
    /\ UNCHANGED setup

UndoRecast ==
    /\ book[Recast].live
    /\ SetResult(Replay(setup, ManualReverse(book, Recast), archived \cup {<<Recast, book[Recast].rev>>}))
    /\ event' = "undo"
    /\ previous' = RecordObs
    /\ UNCHANGED <<setup, tries>>

Next ==
    \/ PostRecast
    \/ \E a \in {1, 2, 4, 5}: PostBack(a)
    \/ \E a \in {1, 3}: PostLate(a)
    \/ ReverseBack
    \/ RepeatReplay
    \/ UndoRecast
    \/ /\ event # "open"
       /\ ( ~book[Recast].live \/ (book[Back].input > 0 /\ book[Late].input > 0 /\ tries = 2) )
       /\ UNCHANGED vars

BoundMoney == 0..20
TxType == [input : 0..5, live : BOOLEAN, auto : BOOLEAN, rev : 0..6,
            money : [p : BoundMoney, f : BoundMoney, left : BoundMoney]]
ScheduleRow == [n : 1..6, from : 0..10, due : 1..10, kind : {"base", "age", "stub", "fee"},
                p : BoundMoney, f : BoundMoney, paidP : BoundMoney, paidF : BoundMoney]
MapItem == [n : 1..6, due : 1..10, key : {"p", "f"}, amount : 1..4]

TypeOK ==
    /\ setup \in Setups
    /\ book \in [Slots -> TxType]
    /\ archived \subseteq (Slots \X (1..6))
    /\ periods \in [1..Len(periods) -> ScheduleRow] /\ Len(periods) \in 3..6
    /\ \A i \in Slots : seen[i] \in [1..Len(seen[i]) -> MapItem] /\ Len(seen[i]) <= 6
    /\ event \in {"open", "recast", "back", "late", "reverse", "repeat", "undo"}
    /\ tries \in 0..2
    /\ previous.total \in BoundMoney

\* The rule checks below use raw events and original terms, independent of ReplayTx.
Effective(b, slot) == IF b[slot].live THEN b[slot].input ELSE 0
PreFee(b) == Min(setup.fee, Effective(b, Pre))
PrePrincipal(b) == Effective(b, Pre) - PreFee(b)
BackFee(b) == Min(setup.fee - PreFee(b), Max(0, Effective(b, Back) - (4 - PrePrincipal(b))))
BackPrincipal(b) == Effective(b, Back) - BackFee(b)
BeforeRecastP(b) == PrePrincipal(b) + BackPrincipal(b)
LateFee(b) == Min(Effective(b, Late), setup.fee - PreFee(b) - BackFee(b))
LatePrincipal(b) == Effective(b, Late) - LateFee(b)
ExpectedAmount(b) ==
    IF setup.mode = "age" THEN Principal - BeforeRecastP(b)
    ELSE Max(0, 4-BeforeRecastP(b))

ExpectedNoAge(b, applyAmort) ==
    LET before == BeforeRecastP(b)
        moved == IF applyAmort THEN Max(0,4-before) ELSE 0
        middle == Round(moved,2)
    IN <<Max(0,4-before)-moved, 4-Max(0,before-4)+middle, 4+moved-middle>>
ExpectedAge(b) ==
    LET remaining == Principal - BeforeRecastP(b)
        share == Round(remaining,setup.count)
    IN <<0,0>> \o [i \in 1..setup.count |->
              IF i = setup.count THEN remaining - (setup.count-1)*share ELSE share]
AgeDays == <<2,3>> \o [i \in 1..setup.count |-> setup.start + setup.step*(i-1)]
AgeFinalDue == AgeDays[Len(AgeDays)]
ExpectedMerge == setup.mode = "age" /\ setup.count = 3 /\ AgeFinalDue >= OriginalFeeDue
ExpectedDays(b) ==
    (IF b[Recast].live /\ setup.mode = "age" THEN AgeDays ELSE <<2,4,6>>)
    \o IF setup.fee > 0 /\ ~(b[Recast].live /\ ExpectedMerge) THEN <<OriginalFeeDue>> ELSE <<>>

ExpectedPaid(m, p, f) == m.p = p /\ m.f = f /\ m.left = 0
ActualDates == [i \in 1..Len(periods) |-> periods[i].due]
ActualPrincipal == [i \in 1..Len(periods) |-> PRem(periods[i])]
RECURSIVE ReduceFirst(_, _)
ReduceFirst(p, amount) ==
    IF Len(p) = 0 THEN <<>>
    ELSE <<Max(0, Head(p)-amount)>> \o ReduceFirst(Tail(p), Max(0,amount-Head(p)))

BaseExpected(b) ==
    LET schedule == IF b[Recast].live /\ setup.mode = "age" THEN ExpectedAge(b)
                    ELSE ExpectedNoAge(b, b[Recast].live /\ setup.mode = "amort")
        withFee == IF setup.fee > 0 /\ ~(b[Recast].live /\ ExpectedMerge) THEN Append(schedule,0) ELSE schedule
    IN /\ ActualDates = ExpectedDays(b)
       /\ ActualPrincipal = ReduceFirst(withFee, LatePrincipal(b))
       /\ AllP(periods) = Principal - BeforeRecastP(b) - LatePrincipal(b)
       /\ AllF(periods) = setup.fee - PreFee(b) - BackFee(b) - LateFee(b)

ObservedAllocations(b) ==
    /\ b[Pre].live => ExpectedPaid(b[Pre].money, PrePrincipal(b), PreFee(b))
    /\ b[Back].live => ExpectedPaid(b[Back].money, BackPrincipal(b), BackFee(b))
    /\ b[Late].live => ExpectedPaid(b[Late].money, LatePrincipal(b), LateFee(b))
    /\ \A slot \in {Pre, Back, Late} :
       /\ b[slot].live => /\ MapTotal(seen[slot], "p") = b[slot].money.p
                          /\ MapTotal(seen[slot], "f") = b[slot].money.f
       /\ ~b[slot].live => Len(seen[slot]) = 0

BackAgeTrigger == event = "back" /\ setup.mode = "age"
BackAmortTrigger == event = "back" /\ setup.mode = "amort" /\ ExpectedAmount(book) > 0
BackZeroTrigger == event = "back" /\ setup.mode = "amort" /\ ExpectedAmount(book) = 0
BackAgeUnreached == ~BackAgeTrigger
BackAmortUnreached == ~BackAmortTrigger
BackZeroUnreached == ~BackZeroTrigger

BackAgeRule == BackAgeTrigger => BaseExpected(book) /\ ObservedAllocations(book)
               /\ book[Recast].live /\ book[Recast].money.p = ExpectedAmount(book)
BackAmortRule == BackAmortTrigger => BaseExpected(book) /\ ObservedAllocations(book)
                 /\ book[Recast].live /\ book[Recast].money.p = ExpectedAmount(book)
BackZeroRule == BackZeroTrigger => BaseExpected(book) /\ ObservedAllocations(book)
                /\ ~book[Recast].live /\ book[Recast].auto /\ book[Recast].money.p = 0

ReverseTrigger == event = "reverse" /\ previous.tx[Recast].live
RestoreZeroTrigger == event = "reverse" /\ previous.tx[Recast].auto
ReverseUnreached == ~ReverseTrigger
RestoreZeroUnreached == ~RestoreZeroTrigger
ReverseRule == ReverseTrigger => BaseExpected(book) /\ ObservedAllocations(book)
               /\ ~book[Back].live /\ <<Back, book[Back].rev>> \in archived
               /\ book[Recast].live /\ book[Recast].money.p = ExpectedAmount(book)
RestoreZeroRule == RestoreZeroTrigger => book[Recast].live
                   /\ book[Recast].money.p = 4-PrePrincipal(book) /\ BaseExpected(book)

ReplayTrigger == event = "repeat" /\ tries = 2 /\ book[Recast].rev > 0
ReplayUnreached == ~ReplayTrigger
ReplayRule == ReplayTrigger => /\ periods = previous.rows
                               /\ DueTotal(periods) = previous.total
                               /\ \A i \in Slots : book[i].live = previous.tx[i].live
                               /\ ObservedAllocations(book)

FeeTrigger == event \in {"back", "reverse", "repeat", "late"} /\ setup.fee > 0 /\ book[Recast].live
              /\ setup.mode = "age"
FeeMergeTrigger == FeeTrigger /\ ExpectedMerge
FeeSplitTrigger == FeeTrigger /\ ~ExpectedMerge /\ setup.count = 3
FeeMergeUnreached == ~FeeMergeTrigger
FeeSplitUnreached == ~FeeSplitTrigger
FeeRestoredTrigger == FeeTrigger /\ event = "reverse" /\ ~previous.tx[Late].live
                      /\ BackFee(previous.tx) > 0
FeeRestoredUnreached == ~FeeRestoredTrigger
FeeGood ==
    /\ AllF(periods) = setup.fee - PreFee(book) - BackFee(book) - LateFee(book)
    /\ Sum([i \in 1..Len(periods) |-> periods[i].f]) = setup.fee
    /\ Cardinality({i \in 1..Len(periods): periods[i].f > 0}) = 1
    /\ \A i \in 1..Len(periods): periods[i].f > 0 => periods[i].due >= OriginalFeeDue
    /\ ActualDates = ExpectedDays(book)
FeeMergeRule == FeeMergeTrigger => FeeGood
FeeSplitRule == FeeSplitTrigger => FeeGood /\ \E i \in 1..Len(periods): periods[i].kind = "fee"
FeeRestoredRule == FeeRestoredTrigger => FeeGood /\ ~book[Back].live
                   /\ AllF(periods) = AllF(previous.rows) + BackFee(previous.tx)

UndoTrigger(mode) == event = "undo" /\ setup.mode = mode /\ previous.tx[Recast].live
UndoAgeLatestTrigger == UndoTrigger("age") /\ ~previous.tx[Late].live
UndoAmortLatestTrigger == UndoTrigger("amort") /\ ~previous.tx[Late].live
UndoAgeLaterTrigger == UndoTrigger("age") /\ previous.tx[Late].live
UndoAmortLaterTrigger == UndoTrigger("amort") /\ previous.tx[Late].live
UndoAgeLatestUnreached == ~UndoAgeLatestTrigger
UndoAmortLatestUnreached == ~UndoAmortLatestTrigger
UndoAgeLaterUnreached == ~UndoAgeLaterTrigger
UndoAmortLaterUnreached == ~UndoAmortLaterTrigger
UndoRestores == ~book[Recast].live /\ BaseExpected(book) /\ ObservedAllocations(book)
UndoRejected == book = previous.tx /\ periods = previous.rows /\ DueTotal(periods) = previous.total
UndoAgeLatestRule == UndoAgeLatestTrigger => UndoRestores
UndoAmortLatestRule == UndoAmortLatestTrigger => UndoRestores
UndoAgeLaterRule == UndoAgeLaterTrigger => UndoRejected
UndoAmortLaterRule == UndoAmortLaterTrigger => UndoRejected

====
