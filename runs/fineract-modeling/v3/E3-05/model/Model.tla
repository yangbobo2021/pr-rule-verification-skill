------------------------------ MODULE Model ------------------------------
EXTENDS Integers, Sequences, FiniteSets, TLC

Days == 1..8
Kinds == {"deposit", "withdraw", "fee", "waive", "interest", "overdraft", "tax"}
Ops == {"deposit", "withdraw", "waive", "reverse", "calculate", "post"}
Op(kind, day, today, amount, target) ==
    [kind |-> kind, day |-> day, today |-> today, amount |-> amount, target |-> target]
D(day, today, amount) == Op("deposit", day, today, amount, 0)
W(day, today, amount) == Op("withdraw", day, today, amount, 0)
C(today) == Op("calculate", today, today, 0, 0)
P(today) == Op("post", today, today, 0, 0)
O(due, today) == Op("waive", due, today, 175, 0)
R(day, today, target) == Op("reverse", day, today, 0, target)

Settings(grace, daily, tax, fee, minimum, limit, hold, lockThrough) ==
    [grace |-> grace, daily |-> daily, tax |-> tax, fee |-> fee,
     minimum |-> minimum, limit |-> limit, hold |-> hold, lockThrough |-> lockThrough]
Basic == Settings(0, FALSE, FALSE, "none", 0, 0, 0, 0)
Grace == [Basic EXCEPT !.grace = 1]
Taxed == [Basic EXCEPT !.tax = TRUE]
DailyOD == [Basic EXCEPT !.daily = TRUE, !.limit = 2000]
Script(settings, history, requests, racing) ==
    [settings |-> settings, history |-> history, requests |-> requests, racing |-> racing]
OldFunding == <<D(1, 1, 10000), P(6)>>
Cases == [
    empty       |-> Script(Basic, <<>>, <<C(8)>>, FALSE),
    newDeposit  |-> Script(Basic, <<>>, <<D(1, 2, 10000), C(4), P(6)>>, FALSE),
    beforePost  |-> Script(Basic, <<D(1, 1, 10000)>>, <<W(4, 5, 1000), P(6)>>, FALSE),
    quiet       |-> Script(Basic, OldFunding, <<C(8), C(8)>>, FALSE),
    sameDay     |-> Script(Basic, OldFunding, <<D(6, 8, 2000), W(6, 8, 500)>>, FALSE),
    graceGap    |-> Script(Grace, OldFunding, <<D(5, 8, 2000)>>, FALSE),
    gracePrior  |-> Script(Grace, <<D(1, 1, 10000), D(4, 4, 1000), P(6)>>,
                           <<D(5, 8, 2000)>>, FALSE),
    tooEarly    |-> Script(Grace, OldFunding, <<D(4, 8, 2000)>>, FALSE),
    alreadyRev  |-> Script(Basic, <<D(1, 1, 10000), D(3, 3, 1500), R(3, 4, 2), P(6)>>,
                           <<C(8)>>, FALSE),
    reversed    |-> Script(Basic, OldFunding, <<D(7, 7, 1500), R(7, 8, 3)>>, FALSE),
    ordinaryFee |-> Script([Basic EXCEPT !.fee = "normal"], <<D(1, 1, 10000)>>,
                           <<W(5, 5, 1000), P(6)>>, FALSE),
    freeFee     |-> Script([Basic EXCEPT !.fee = "free"], <<D(1, 1, 10000)>>,
                           <<W(4, 4, 1000), W(5, 5, 1000), C(6)>>, FALSE),
    waived      |-> Script(Basic, OldFunding, <<O(5, 8), C(8)>>, FALSE),
    withheld    |-> Script(Taxed, <<D(1, 1, 10000)>>, <<P(6), C(8)>>, FALSE),
    revisedTax  |-> Script([Taxed EXCEPT !.grace = 1],
                           <<D(1, 1, 10000), D(4, 4, 1000), P(6)>>,
                           <<D(5, 8, 6000)>>, FALSE),
    odPost      |-> Script(DailyOD, <<D(1, 1, 1000)>>,
                           <<W(2, 2, 1800), P(3), C(4)>>, FALSE),
    odLimit     |-> Script(DailyOD, <<D(1, 1, 1000)>>,
                           <<W(2, 2, 3100)>>, FALSE),
    frozen      |-> Script([Basic EXCEPT !.hold = 3000, !.minimum = 1500],
                           <<D(1, 1, 10000)>>,
                           <<W(4, 4, 6000), W(4, 4, 5000)>>, FALSE),
    minimumOnly |-> Script([Basic EXCEPT !.minimum = 2500], <<D(1, 1, 10000)>>,
                           <<W(4, 4, 8000)>>, FALSE),
    future      |-> Script(Basic, <<D(1, 1, 10000)>>, <<D(5, 4, 2000)>>, FALSE),
    cutoffRace  |-> Script(Basic, OldFunding,
                           <<D(7, 7, 1000), W(7, 7, 500)>>, TRUE),
    locked      |-> Script([Basic EXCEPT !.lockThrough = 4], <<D(1, 1, 10000)>>,
                           <<W(4, 4, 1000)>>, FALSE),
    concurrent  |-> Script(Basic, <<D(1, 1, 10000)>>,
                           <<D(4, 4, 1000), W(4, 4, 1500)>>, TRUE),
    competition |-> Script([Basic EXCEPT !.hold = 1000, !.minimum = 1000],
                           <<D(1, 1, 10000)>>,
                           <<W(4, 4, 6000), W(4, 4, 6000)>>, TRUE)
]
CaseNames == DOMAIN Cases

Row(id, day, kind, amount) ==
    [id |-> id, day |-> day, kind |-> kind, amount |-> amount,
     reversed |-> FALSE, original |-> 0, running |-> 0]
Active(t) == ~t.reversed /\ t.original = 0
Posting(t) == t.kind \in {"interest", "overdraft"}
Credit(t) == t.kind \in {"deposit", "interest"}
Debit(t) == t.kind \in {"withdraw", "fee", "tax", "overdraft"}
MoneyDelta(t) ==
    IF ~Active(t) THEN 0 ELSE IF Credit(t) THEN t.amount ELSE IF Debit(t) THEN -t.amount ELSE 0
InterestDelta(t) == IF t.kind \in {"deposit", "withdraw", "fee"} THEN MoneyDelta(t) ELSE 0

RECURSIVE Sum(_)
Sum(xs) == IF Len(xs) = 0 THEN 0 ELSE Head(xs) + Sum(Tail(xs))
RECURSIVE SortDays(_, _)
SortDays(rows, day) ==
    IF day > 8 THEN <<>>
    ELSE SelectSeq(rows, LAMBDA t: t.day = day) \o SortDays(rows, day + 1)
Sorted(rows) == SortDays(rows, 1)
Last(xs) == xs[Len(xs)]
HasId(rows, id) == \E i \in DOMAIN rows: rows[i].id = id
Totals(rows, kind) ==
    Sum([i \in DOMAIN rows |-> IF Active(rows[i]) /\ rows[i].kind = kind THEN rows[i].amount ELSE 0])
Balance(rows) == Sum([i \in DOMAIN rows |-> MoneyDelta(rows[i])])
Earned(parts) == Sum([i \in DOMAIN parts |-> parts[i].interest])
LatestPosting(rows, previous) ==
    LET postings == SelectSeq(rows, LAMBDA t: Active(t) /\ Posting(t))
    IN IF Len(postings) = 0 THEN previous ELSE Last(postings).day

EmptySummary == [balance |-> 0, deposits |-> 0, withdrawals |-> 0, fees |-> 0, feeCharge |-> 0,
                 waived |-> 0, interest |-> 0, overdraft |-> 0, tax |-> 0, earned |-> 0, pivot |-> 0]
Empty == [rows |-> <<>>, sum |-> EmptySummary, journal |-> {}, start |-> 1, nextId |-> 1,
          freeCount |-> 0, waived |-> FALSE]
Summarize(rows, old, opening, earned, limited) ==
    LET deposits == Totals(rows, "deposit")
        withdrawals == Totals(rows, "withdraw")
        interest == Totals(rows, "interest")
        overdraft == Totals(rows, "overdraft")
        tax == Totals(rows, "tax")
    IN [balance |-> IF limited THEN opening + deposits + interest - withdrawals - tax - overdraft
                         ELSE Balance(rows),
        deposits |-> deposits, withdrawals |-> withdrawals,
        fees |-> IF limited THEN old.fees ELSE Totals(rows, "fee"),
        feeCharge |-> IF limited THEN old.feeCharge ELSE 0,
        waived |-> IF limited THEN old.waived ELSE Totals(rows, "waive"),
        interest |-> interest, overdraft |-> overdraft, tax |-> tax, earned |-> earned,
        pivot |-> LatestPosting(rows, old.pivot)]

Load(s, p, limited) ==
    LET cut == IF limited /\ s.sum.pivot # 0 THEN s.sum.pivot - p.grace ELSE 1
        shown == SelectSeq(Sorted(s.rows), LAMBDA t: t.day >= cut)
        pred == SelectSeq(s.rows, LAMBDA t: t.day = cut - 1 /\ Active(t))
        start == IF limited /\ p.grace > 0 /\ s.sum.pivot > 0 /\ Len(shown) > 0 THEN cut ELSE s.start
        opening == IF limited /\ p.grace > 0 /\ s.sum.pivot > 0 /\ Len(pred) > 0
                   THEN Last(pred).running ELSE 0
    IN [cut |-> cut, shown |-> shown, start |-> start, opening |-> opening]

Running(rows, opening) ==
    LET order == Sorted(rows)
    IN [i \in DOMAIN order |-> [order[i] EXCEPT !.running =
        IF Active(order[i]) THEN opening + Balance(SubSeq(order, 1, i)) ELSE 0]]
UnsortedRunning(rows, opening) ==
    LET order == Running(rows, opening)
    IN [i \in DOMAIN rows |-> CHOOSE t \in {order[j]: j \in DOMAIN order}: t.id = rows[i].id]

Abs(n) == IF n < 0 THEN -n ELSE n
Round(n, divisor) ==
    LET positive == (Abs(n) + (divisor \div 2)) \div divisor
    IN IF n < 0 THEN -positive ELSE positive
Min(x, y) == IF x <= y THEN x ELSE y
Max(x, y) == IF x >= y THEN x ELSE y
RECURSIVE CompoundSpan(_, _, _)
CompoundSpan(balance, count, carried) ==
    IF count <= 0 THEN carried
    ELSE CompoundSpan(balance, count - 1, carried + Round(balance * 1000 + carried, 1000))

RECURSIVE WithSpans(_, _)
WithSpans(rows, today) ==
    IF Len(rows) = 0 THEN <<>>
    ELSE LET top == Head(rows)
             last == IF Len(rows) > 1 THEN rows[2].day - 1 ELSE today
         IN <<[t |-> top, start |-> top.day, end |-> Max(last, top.day), count |-> last - top.day + 1]>>
            \o WithSpans(Tail(rows), today)

Contains(start, end, day) == start <= day /\ day <= end
RECURSIVE Flow(_, _, _, _, _, _, _)
Flow(spans, lo, hi, running, carried, used, allowOD) ==
    IF Len(spans) = 0
    THEN [closing |-> running, total |-> IF used THEN carried ELSE CompoundSpan(running, hi - lo + 1, carried)]
    ELSE LET span == Head(spans)
             tx == span.t
             inside == Contains(lo, hi, span.start) /\ Contains(lo, hi, span.end)
             touched == inside \/ Contains(span.start, span.end, lo) \/ Contains(span.start, span.end, hi)
             closing == IF span.start < lo THEN running
                        ELSE IF tx.kind \in {"withdraw", "fee"} /\ running <= 0 /\ ~allowOD THEN tx.running
                        ELSE running + InterestDelta(tx)
             count == IF inside THEN span.count ELSE Min(span.end, hi) - Max(span.start, lo) + 1
         IN IF touched
            THEN Flow(Tail(spans), lo, hi, closing, CompoundSpan(closing, count, carried), TRUE, allowOD)
            ELSE Flow(Tail(spans), lo, hi, running, carried, used, allowOD)

RECURSIVE Periods(_, _, _, _, _, _, _)
Periods(spans, p, lo, today, opening, carried, output) ==
    IF lo > today THEN output
    ELSE LET intervalEnd == IF p.daily THEN lo ELSE IF lo <= 5 THEN 5 ELSE 33
             hi == Min(intervalEnd, today)
             part == Flow(spans, lo, hi, opening, carried, FALSE, p.limit > 0)
             entry == [day |-> intervalEnd + 1, interest |-> Round(part.total - carried, 1000)]
         IN Periods(spans, p, hi + 1, today, part.closing, part.total, Append(output, entry))
Calculate(rows, view, p, today) ==
    LET baseRows == SelectSeq(Sorted(rows), LAMBDA t: Active(t) /\ ~Posting(t))
        periodOpening == IF view.start # 1 /\ (\E i \in DOMAIN rows: Active(rows[i]) /\ rows[i].day = view.start)
                         THEN view.opening ELSE 0
    IN Periods(WithSpans(baseRows, today), p, view.start, today, periodOpening, 0, <<>>)

Added(rows, id, day, kind, amount) == Append(rows, Row(id, day, kind, amount))
ByDay(rows, day, kinds) == SelectSeq(rows, LAMBDA t: Active(t) /\ t.day = day /\ t.kind \in kinds)
MarkReversed(rows, ids) ==
    [i \in DOMAIN rows |-> IF rows[i].id \in ids THEN [rows[i] EXCEPT !.reversed = TRUE] ELSE rows[i]]
Marker(t, id) == [Row(id, t.day, t.kind, t.amount) EXCEPT !.original = t.id]
TaxOn(amount) == IF amount > 0 THEN Round(amount, 4) ELSE 0

RECURSIVE ApplyPostings(_, _, _, _, _, _)
ApplyPostings(parts, rows, id, today, tax, markers) ==
    IF Len(parts) = 0 THEN [rows |-> rows, nextId |-> id]
    ELSE LET part == Head(parts)
             atDay == ByDay(rows, part.day, {"interest", "overdraft"})
             existing == IF Len(atDay) = 0 THEN Row(0, part.day, "interest", 0) ELSE Head(atDay)
             taxRows == ByDay(rows, part.day, {"tax"})
             previousTax == IF Len(taxRows) = 0 THEN 0 ELSE Head(taxRows).id
             kind == IF part.interest >= 0 THEN "interest" ELSE "overdraft"
             needsWrite == part.day <= today /\
                 (existing.id = 0 \/ existing.kind # kind \/ existing.amount # Abs(part.interest))
             writeMarker == markers /\ existing.id # 0
             taxAmount == IF IF existing.id = 0 THEN tax ELSE previousTax # 0
                          THEN TaxOn(part.interest) ELSE 0
             reversedRows == MarkReversed(rows, {existing.id, previousTax} \ {0})
             withPosting == Added(reversedRows, id, part.day, kind, Abs(part.interest))
             withMarker == IF writeMarker THEN Append(withPosting, Marker(existing, id + 1)) ELSE withPosting
             taxId == id + (IF writeMarker THEN 2 ELSE 1)
             posted == IF taxAmount > 0 THEN Added(withMarker, taxId, part.day, "tax", taxAmount) ELSE withMarker
         IN IF needsWrite
            THEN ApplyPostings(Tail(parts), posted, taxId + (IF taxAmount > 0 THEN 1 ELSE 0), today, tax, markers)
            ELSE ApplyPostings(Tail(parts), rows, id, today, tax, markers)

Entry(t, sign) ==
    [id |-> t.id, kind |-> t.kind, day |-> t.day, amount |-> t.amount, sign |-> sign]
Bridge(before, after) ==
    UNION {IF after[i].original # 0 \/ after[i].kind = "waive" \/ after[i].amount = 0 THEN {}
           ELSE LET same == SelectSeq(before, LAMBDA t: t.id = after[i].id)
                IN IF Len(same) = 0 THEN {Entry(after[i], IF after[i].reversed THEN -1 ELSE 1)}
                   ELSE IF after[i].reversed /\ ~Head(same).reversed THEN {Entry(after[i], -1)} ELSE {}
           : i \in DOMAIN after}

RECURSIVE MergeRows(_, _, _, _)
MergeRows(old, changed, outside, id) ==
    IF id = 0 THEN <<>>
    ELSE LET a == SelectSeq(changed, LAMBDA t: t.id = id)
             b == SelectSeq(outside, LAMBDA t: t.id = id)
             c == SelectSeq(old, LAMBDA t: t.id = id)
             row == IF Len(a) > 0 THEN a ELSE IF Len(b) > 0 THEN b ELSE c
         IN MergeRows(old, changed, outside, id - 1) \o row

Available(s, p) == s.sum.balance - p.hold
Threshold(p) == p.minimum - p.limit + p.hold
Constrained(rows, opening, p, op, summary) ==
    LET ordered == Running(rows, opening)
        available == opening + Balance(rows)
        thresholdsMet == \A i \in DOMAIN ordered:
             Active(ordered[i]) /\ Debit(ordered[i]) => ordered[i].running >= Threshold(p)
    IN CASE op.kind = "withdraw" ->
             IF p.limit > 0 THEN available >= Threshold(p) ELSE thresholdsMet
         [] op.kind = "waive" ->
             IF p.limit > 0 THEN available >= Threshold(p) ELSE thresholdsMet
         [] op.kind = "reverse" -> p.limit > 0 \/ summary.balance >= p.minimum
         [] OTHER -> TRUE

Reason(s, p, op, limited, view) ==
    CASE op.kind \in {"deposit", "withdraw", "reverse"} /\ (op.day < 1 \/ op.day > op.today) -> "date"
      [] op.kind \in {"deposit", "withdraw", "reverse"} /\ limited /\ op.day < view.cut -> "cutoff"
      [] op.kind = "withdraw" /\ op.day <= p.lockThrough -> "frozen"
      [] op.kind = "waive" /\ s.waived -> "waived"
      [] op.kind = "reverse" /\ ~\E i \in DOMAIN view.shown:
                 view.shown[i].id = op.target /\ Active(view.shown[i]) -> "target"
      [] OTHER -> "commit"

Outcome(s, reason, view, after, earned) ==
    [state |-> s, reason |-> reason, loaded |-> Len(view.shown),
     principalRows |-> Len(SelectSeq(view.shown, LAMBDA t: Active(t) /\ t.kind \in {"deposit", "withdraw", "fee"})),
     opening |-> view.opening, cut |-> view.cut, recalculated |-> after, earned |-> earned]

Execute(s, p, op, limited) ==
    LET view == Load(s, p, limited)
        early == Reason(s, p, op, limited, view)
        rows == view.shown
    IN IF early # "commit" THEN Outcome(s, early, view, FALSE, 0)
       ELSE
         LET chargeFee == op.kind = "withdraw" /\
                 (p.fee = "normal" \/ (p.fee = "free" /\ s.freeCount >= 1))
             feeInWindow == chargeFee /\ (~limited \/ p.fee = "normal")
             nextFreeCount == s.freeCount +
                 (IF op.kind = "withdraw" /\ p.fee = "free" /\ s.freeCount < 1 THEN 1 ELSE 0)
             oldSummary == [s.sum EXCEPT
                  !.fees = @ + (IF feeInWindow /\ limited THEN 125 ELSE 0),
                  !.feeCharge = @ + (IF feeInWindow /\ limited THEN 125 ELSE 0),
                  !.waived = IF limited /\ op.kind = "waive" THEN op.amount ELSE 0]
             feeRows == IF feeInWindow THEN Added(rows, s.nextId, op.day, "fee", 125) ELSE rows
             primaryId == s.nextId + (IF chargeFee THEN 1 ELSE 0)
             added == CASE op.kind \in {"deposit", "withdraw"} ->
                             Added(feeRows, primaryId, op.day, op.kind, op.amount)
                         [] op.kind = "waive" -> Added(rows, primaryId, op.today, "waive", op.amount)
                         [] op.kind = "reverse" -> MarkReversed(rows, {op.target})
                         [] OTHER -> rows
             outside == CASE chargeFee /\ ~feeInWindow -> <<Row(s.nextId, op.day, "fee", 125)>>
                           [] op.kind = "reverse" ->
                               <<Marker(CHOOSE t \in {rows[i]: i \in DOMAIN rows}: t.id = op.target, primaryId)>>
                           [] OTHER -> <<>>
             nextId == primaryId + (IF op.kind \in {"deposit", "withdraw", "waive", "reverse"} THEN 1 ELSE 0)
             shouldPost == op.kind = "post" \/
                 (op.kind \in {"deposit", "withdraw", "waive", "reverse"} /\ op.day <
                     (IF limited THEN s.sum.pivot ELSE LatestPosting(rows, 0)))
             rebalanced == UnsortedRunning(added, view.opening)
             parts == Calculate(rebalanced, view, p, op.today)
             earned == Earned(parts)
             posted == IF shouldPost THEN ApplyPostings(parts, rebalanced, nextId, op.today, p.tax, op.kind = "reverse")
                       ELSE [rows |-> rebalanced, nextId |-> nextId]
             finalRows == IF posted.nextId # nextId THEN UnsortedRunning(posted.rows, view.opening) ELSE posted.rows
             summary == Summarize(finalRows, oldSummary, view.opening, earned, limited)
             stored == MergeRows(s.rows, finalRows, outside, posted.nextId - 1)
             newState == [rows |-> stored, sum |-> summary, journal |-> s.journal \cup Bridge(rows, finalRows),
                          start |-> view.start, nextId |-> posted.nextId, freeCount |-> nextFreeCount,
                          waived |-> s.waived \/ op.kind = "waive"]
         IN IF Constrained(finalRows, view.opening, p, op, summary)
            THEN Outcome(newState, "commit", view, shouldPost, earned)
            ELSE Outcome(s, "funds", view, shouldPost, earned)

RECURSIVE History(_, _, _)
History(history, p, s) ==
    IF Len(history) = 0 THEN s
    ELSE History(Tail(history), p, Execute(s, p, Head(history), FALSE).state)

VARIABLES sample, phase, pending, chosen, limited, full, observed, baseline, completed
vars == <<sample, phase, pending, chosen, limited, full, observed, baseline, completed>>
Config == Cases[sample]
SettingsNow == Config.settings
Request == Config.requests[chosen]
NoObservation(s) == Outcome(s, "initial", [shown |-> <<>>, opening |-> 0, cut |-> 1], FALSE, 0)

Init ==
    /\ sample \in CaseNames
    /\ phase = "queue"
    /\ pending = DOMAIN Config.requests
    /\ chosen = 0
    /\ limited = History(Config.history, SettingsNow, Empty)
    /\ full = limited
    /\ observed = NoObservation(limited)
    /\ baseline = NoObservation(full)
    /\ completed = <<>>

Acquire ==
    /\ phase = "queue" /\ pending # {}
    /\ chosen' \in IF Config.racing THEN pending ELSE
             {i \in pending: \A j \in pending: i <= j}
    /\ phase' = "locked"
    /\ UNCHANGED <<sample, pending, limited, full, observed, baseline, completed>>

Apply ==
    /\ phase = "locked"
    /\ observed' = Execute(limited, SettingsNow, Request, TRUE)
    /\ baseline' = Execute(full, SettingsNow, Request, FALSE)
    /\ limited' = observed'.state
    /\ full' = baseline'.state
    /\ pending' = pending \ {chosen}
    /\ completed' = Append(completed, [request |-> chosen, ok |-> observed'.reason = "commit"])
    /\ phase' = "observe"
    /\ UNCHANGED <<sample, chosen>>

Continue ==
    /\ phase = "observe"
    /\ phase' = IF pending = {} THEN "done" ELSE "queue"
    /\ UNCHANGED <<sample, pending, chosen, limited, full, observed, baseline, completed>>

Next == Acquire \/ Apply \/ Continue \/ (phase = "done" /\ UNCHANGED vars)

RowType(t) ==
    /\ t.id \in 1..40 /\ t.day \in Days /\ t.kind \in Kinds
    /\ t.amount \in 0..20000 /\ t.reversed \in BOOLEAN
    /\ t.original \in 0..40 /\ t.running \in -60000..60000
AccountType(s) ==
    /\ Len(s.rows) < 40 /\ \A i \in DOMAIN s.rows: RowType(s.rows[i]) /\ s.rows[i].id = i
    /\ s.nextId = Len(s.rows) + 1
    /\ s.sum.pivot \in 0..8 /\ s.start \in Days
    /\ \A k \in (DOMAIN s.sum \ {"pivot"}): s.sum[k] \in -60000..60000
    /\ s.waived \in BOOLEAN /\ s.freeCount \in 0..1
    /\ \A e \in s.journal:
             /\ e.id \in DOMAIN s.rows /\ e.kind \in Kinds /\ e.day \in Days
             /\ e.amount \in 0..20000 /\ e.sign \in {-1, 1}
TypeOK ==
    /\ sample \in CaseNames /\ phase \in {"queue", "locked", "observe", "done"}
    /\ pending \subseteq DOMAIN Config.requests
    /\ chosen \in ({0} \cup DOMAIN Config.requests)
    /\ AccountType(limited) /\ AccountType(full)
    /\ Len(completed) + Cardinality(pending) = Len(Config.requests)
    /\ \A i \in DOMAIN completed:
            completed[i].request \in DOMAIN Config.requests /\ completed[i].ok \in BOOLEAN
    /\ observed.reason \in {"initial", "date", "cutoff", "target", "frozen", "waived", "funds", "commit"}
    /\ baseline.reason \in {"initial", "date", "cutoff", "target", "frozen", "waived", "funds", "commit"}
    /\ observed.state = limited /\ baseline.state = full

\* Account and journal oracle uses retained business rows, including the excluded prefix.
RefSign == [deposit |-> 1, withdraw |-> -1, fee |-> -1, waive |-> 0,
            interest |-> 1, overdraft |-> -1, tax |-> -1]
RefValue(txn) == IF txn.reversed \/ txn.original # 0 THEN 0 ELSE RefSign[txn.kind] * txn.amount
RefEnding(rows) == Sum([i \in DOMAIN rows |-> RefValue(rows[i])])
ReferenceRunning(s) ==
    \A i \in DOMAIN s.rows:
        LET txn == s.rows[i]
        IN txn.running = IF txn.reversed \/ txn.original # 0 THEN 0
           ELSE Sum([j \in DOMAIN s.rows |->
               IF s.rows[j].day < txn.day \/ (s.rows[j].day = txn.day /\ s.rows[j].id <= txn.id)
               THEN RefValue(s.rows[j]) ELSE 0])
ReferenceJournal(s) ==
    UNION {LET txn == s.rows[i]
           IN IF RefSign[txn.kind] = 0 \/ txn.amount = 0 \/ txn.original # 0 THEN {}
              ELSE {[id |-> txn.id, kind |-> txn.kind, day |-> txn.day,
                     amount |-> txn.amount, sign |-> sign]
                    : sign \in (IF txn.reversed THEN {-1, 1} ELSE {1})}
           : i \in DOMAIN s.rows}
SemanticJournal(history) ==
    {<<e.kind, e.day, e.amount, e.sign, Cardinality({f \in history:
            <<f.kind, f.day, f.amount, f.sign>> = <<e.kind, e.day, e.amount, e.sign>>})>> : e \in history}

\* The interest oracle expands the entire business history one day at a time.
\* It rounds on the last day of each posting period, including a partial period.
ReferencePrincipal(rows, day) ==
    Sum([i \in DOMAIN rows |-> IF rows[i].day <= day /\ rows[i].kind \in {"deposit", "withdraw", "fee"}
          THEN RefValue(rows[i]) ELSE 0])
RECURSIVE ReferenceDays(_, _, _, _, _, _, _)
ReferenceDays(rows, p, today, day, carried, subtotal, booked) ==
    IF day > today THEN [periods |-> booked, earned |-> Sum([i \in DOMAIN booked |-> booked[i].interest])]
    ELSE LET balance == ReferencePrincipal(rows, day)
             nextInterest == Round(balance * 1000 + carried, 1000)
             close == p.daily \/ day = 5 \/ day = today
             due == IF p.daily \/ day = 5 THEN day + 1 ELSE 34
             posting == [day |-> due, interest |-> Round(subtotal + nextInterest, 1000)]
         IN ReferenceDays(rows, p, today, day + 1, carried + nextInterest,
              IF close THEN 0 ELSE subtotal + nextInterest,
              IF close THEN Append(booked, posting) ELSE booked)
ReferenceInterest(rows, p, today) == ReferenceDays(rows, p, today, 1, 0, 0, <<>>)
AtDay(rows, day, kind) ==
    Sum([i \in DOMAIN rows |-> IF rows[i].day = day /\ rows[i].kind = kind /\
        ~rows[i].reversed /\ rows[i].original = 0 THEN rows[i].amount ELSE 0])
ReferencePosted(s, p, today) ==
    LET expected == ReferenceInterest(s.rows, p, today).periods
    IN \A i \in DOMAIN expected:
        LET amount == expected[i].interest
            day == expected[i].day
        IN day <= today =>
            /\ Cardinality({j \in DOMAIN s.rows: Active(s.rows[j]) /\ Posting(s.rows[j]) /\ s.rows[j].day = day}) = 1
            /\ AtDay(s.rows, day, "interest") = Max(amount, 0)
            /\ AtDay(s.rows, day, "overdraft") = Max(-amount, 0)
            /\ AtDay(s.rows, day, "tax") = IF p.tax /\ amount > 0 THEN (amount + 2) \div 4 ELSE 0

Obs == phase = "observe"
Committed == observed.reason = "commit"
RefCommitted == baseline.reason = "commit"
Seed == History(Config.history, SettingsNow, Empty)
SameSummary(keys) == \A k \in keys: limited.sum[k] = full.sum[k]

FullArithmetic == (Obs /\ RefCommitted) =>
    full.sum.earned = ReferenceInterest(full.rows, SettingsNow, Request.today).earned
FullBooks == (Obs /\ RefCommitted) =>
    /\ ReferenceRunning(full)
    /\ full.sum.balance = RefEnding(full.rows)
    /\ full.journal = ReferenceJournal(full)

TrigNew == Obs /\ sample \in {"empty", "newDeposit", "beforePost"}
UnreachedNew == ~TrigNew
CheckNew == TrigNew =>
    /\ Committed
    /\ SameSummary({"balance", "deposits", "withdrawals", "earned", "interest", "tax"})
    /\ ReferenceRunning(limited)

TrigCutoff == Obs /\ sample \in {"quiet", "sameDay"} /\ Request.kind # "withdraw"
UnreachedCutoff == ~TrigCutoff
CheckCutoff == TrigCutoff =>
    /\ Committed /\ SameSummary({"balance", "deposits", "withdrawals", "interest"})
    /\ Available(limited, SettingsNow) = Available(full, SettingsNow)
    /\ ReferenceRunning(limited)

TrigSilent == Obs /\ sample = "quiet" /\ Request.kind = "calculate"
UnreachedSilent == ~TrigSilent
CheckSilent == TrigSilent =>
    /\ Committed
    /\ limited.sum.earned = ReferenceInterest(limited.rows, SettingsNow, Request.today).earned
    /\ limited.sum.interest = Seed.sum.interest

TrigEmptyCut == Obs /\ observed.cut > 1 /\ observed.loaded = 0
UnreachedEmptyCut == ~TrigEmptyCut
CheckEmptyCut == TrigEmptyCut =>
    /\ Committed
    /\ SameSummary({"balance", "interest", "overdraft", "tax", "earned"})

TrigSameDay == Obs /\ sample = "sameDay" /\ Request.kind = "withdraw"
UnreachedSameDay == ~TrigSameDay
CheckSameDay == TrigSameDay =>
    /\ Committed /\ limited.sum.balance = Seed.sum.balance + 1500
    /\ ReferenceRunning(limited) /\ limited.journal = ReferenceJournal(limited)

TrigGrace == Obs /\ sample \in {"graceGap", "gracePrior"} /\ Request.kind = "deposit"
UnreachedGrace == ~TrigGrace
CheckGrace == TrigGrace =>
    /\ Committed
    /\ SameSummary({"balance", "earned", "interest"})
    /\ ReferencePosted(limited, SettingsNow, Request.today)
    /\ SemanticJournal(limited.journal) = SemanticJournal(full.journal)

TrigDate == Obs /\ sample \in {"tooEarly", "future"}
UnreachedDate == ~TrigDate
CheckDate == TrigDate =>
    /\ observed.reason = IF sample = "tooEarly" THEN "cutoff" ELSE "date"
    /\ limited = Seed

TrigOrdinaryFee == Obs /\ sample = "ordinaryFee" /\ Request.kind = "withdraw"
UnreachedOrdinaryFee == ~TrigOrdinaryFee
CheckOrdinaryFee == TrigOrdinaryFee =>
    /\ Committed /\ limited.sum.fees = 125 /\ limited.sum.balance = 8875
    /\ ReferenceRunning(limited) /\ limited.journal = ReferenceJournal(limited)
    /\ SameSummary({"earned", "fees", "feeCharge"})

TrigFreeFee == Obs /\ sample = "freeFee" /\ Request.kind = "withdraw"
UnreachedFreeFee == ~TrigFreeFee
CheckFreeFee == TrigFreeFee =>
    /\ Committed
    /\ limited.sum.fees = IF chosen = 1 THEN 0 ELSE 125
    /\ limited.sum.balance = 10000 - 1000 * chosen - (IF chosen = 1 THEN 0 ELSE 125)
    /\ limited.journal = ReferenceJournal(limited)
    /\ SemanticJournal(limited.journal) = SemanticJournal(full.journal)

TrigWaive == Obs /\ sample = "waived" /\ Request.kind = "waive"
UnreachedWaive == ~TrigWaive
CheckWaive == TrigWaive =>
    /\ Committed /\ limited.waived /\ limited.sum.waived = 175
    /\ AtDay(limited.rows, Request.today, "waive") = 175
    /\ SameSummary({"balance", "earned", "waived"})
    /\ SemanticJournal(limited.journal) = SemanticJournal(full.journal)

TrigTax == Obs /\ sample \in {"withheld", "revisedTax"} /\ Request.kind \in {"deposit", "post"}
UnreachedTax == ~TrigTax
CheckTax == TrigTax =>
    /\ Committed /\ limited.sum.tax = full.sum.tax
    /\ ReferencePosted(limited, SettingsNow, Request.today)
    /\ SemanticJournal(limited.journal) = SemanticJournal(full.journal)

TrigOD == Obs /\ sample = "odPost" /\ Request.kind \in {"post", "calculate"}
UnreachedOD == ~TrigOD
CheckOD == TrigOD =>
    /\ Committed /\ limited.sum.overdraft > 0
    /\ SameSummary({"balance", "overdraft", "earned"})
    /\ (Request.kind = "post" => ReferencePosted(limited, SettingsNow, Request.today))
    /\ SemanticJournal(limited.journal) = SemanticJournal(full.journal)

TrigOldReversal == Obs /\ sample = "alreadyRev"
UnreachedOldReversal == ~TrigOldReversal
CheckOldReversal == TrigOldReversal =>
    /\ Committed /\ SameSummary({"balance", "deposits", "earned"})
    /\ ReferenceRunning(limited) /\ limited.journal = ReferenceJournal(limited)

TrigReverse == Obs /\ sample = "reversed" /\ Request.kind = "reverse"
UnreachedReverse == ~TrigReverse
CheckReverse == TrigReverse =>
    /\ Committed /\ limited.rows[Request.target].reversed
    /\ Cardinality({i \in DOMAIN limited.rows: limited.rows[i].original = Request.target}) = 1
    /\ limited.sum.balance = Seed.sum.balance
    /\ limited.journal = ReferenceJournal(limited)

TrigFunds == Obs /\ sample \in {"odLimit", "frozen", "locked", "minimumOnly"}
UnreachedFunds == ~TrigFunds
CheckFunds == TrigFunds =>
    LET expected == IF sample = "locked" THEN "frozen"
                    ELSE IF sample = "frozen" /\ chosen = 2 THEN "commit" ELSE "funds"
    IN /\ observed.reason = expected
       /\ (expected = "commit" => Available(limited, SettingsNow) = 2000)
       /\ (expected # "commit" => limited = Seed)

TrigConcurrency == Obs /\ Config.racing /\ pending = {}
UnreachedConcurrency == ~TrigConcurrency
CheckConcurrency == TrigConcurrency =>
    LET successful == {completed[i].request: i \in {j \in DOMAIN completed: completed[j].ok}}
        expected == Seed.sum.balance + Sum([i \in DOMAIN Config.requests |->
                    IF i \in successful THEN (IF Config.requests[i].kind = "deposit" THEN 1 ELSE -1)
                        * Config.requests[i].amount ELSE 0])
        number == IF sample = "competition" THEN 1 ELSE 2
    IN /\ Cardinality(successful) = number
       /\ limited.sum.balance = expected
       /\ limited.journal = ReferenceJournal(limited)
       /\ SemanticJournal(limited.journal) = SemanticJournal(full.journal)

===========================================================================
