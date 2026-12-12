------------------------------- MODULE Model -------------------------------
EXTENDS Integers, Sequences, FiniteSets, TLC

VARIABLE s

Cases == {
  "Priority", "Tie", "Page", "Empty", "Window", "DailyOff", "WeeklyHit",
  "WeeklyOff", "MonthEnd", "MonthOff", "Leap", "YearOff",
  "Dues", "DuesFixed", "DuesByPeriod", "DuesPeriodOff", "DuesNotToday",
  "DuesEmpty", "DuesZero", "Partial", "FeePart", "NoPart", "ZeroPart",
  "Hold", "Overdraft", "Charge", "Refund", "CannotRefund", "Unsupported",
  "Currency", "Mixed", "MixedPartial", "Reprice", "SharedNumericKey", "Long", "Prep", "HistoryDown", "Clock",
  "Concurrent", "ConcurrentPartial", "Rounded", "Optimistic", "OptimisticAgain",
  "ClaimOverlap", "OldDate", "SameDate", "BadMapping", "ReadDown", "StartDown",
  "OpenDown", "PrepareDown", "WriteDown", "CommitDown"
}
Accounts == 1..8
Workers == 1..3
Loans == {7, 8}
AccountKey(a) == IF a = 7 THEN 1 ELSE IF a = 8 THEN 2 ELSE a
Days == 0..366
Money == (-30000)..30000
NoLast == -1
Min(a, b) == IF a <= b THEN a ELSE b
Pos(x) == IF x > 0 THEN x ELSE 0
Normalize(x) == ((x + 5) \div 10) * 10
FloorCurrency(x) == IF x >= 0 THEN (x \div 10) * 10 ELSE -((-x \div 10) * 10)
WindowDay(q) == CASE q = "Leap" -> 58
                 [] q = "YearOff" -> 59
                 [] q = "MonthOff" -> 118
                 [] OTHER -> 119
Starts(q) == CASE q \in {"WeeklyHit", "DailyOff", "WeeklyOff", "DuesPeriodOff"}
                      -> 112
              [] q \in {"MonthEnd", "MonthOff"} -> 30
              [] q \in {"Leap", "YearOff"} -> 0
              [] OTHER -> WindowDay(q)
OldDay == 118

Row(fromAccount, toAccount, priority, amount, fromDay) ==
  [source |-> fromAccount, target |-> toAccount, priority |-> priority,
   amount |-> amount, active |-> TRUE, start |-> fromDay, stop |-> 366,
   periodic |-> TRUE, interval |-> 1, freq |-> "day", month |-> 0, date |-> 0,
   duesAmount |-> FALSE, partial |-> FALSE,
   transfer |-> "regular"]

Rows(q) ==
  LET d == WindowDay(q)
      a == Row(1, 4, 1, 1000, Starts(q))
      b == Row(1, 5, 1, 1000, d)
      c == Row(2, 4, 1, 1000, d)
      l == Row(1, 7, 1, 2000, Starts(q))
  IN CASE q = "Empty" -> << >>
       [] q = "Priority" -> << [a EXCEPT !.priority = 4], b >>
       [] q \in {"Tie", "Page", "ReadDown", "OpenDown"} -> <<a, b>>
       [] q = "Window" ->
          << [a EXCEPT !.active = FALSE], [a EXCEPT !.stop = d],
             [a EXCEPT !.start = d+1], a >>
       [] q = "DailyOff" -> << [a EXCEPT !.interval = 2] >>
       [] q = "WeeklyHit" -> << [a EXCEPT !.freq = "week"] >>
       [] q = "WeeklyOff" -> << [a EXCEPT !.freq = "week", !.start = 111] >>
       [] q \in {"MonthEnd", "MonthOff"} -> << [a EXCEPT !.freq = "month", !.month = 1, !.date = 31] >>
       [] q \in {"Leap", "YearOff"} -> << [a EXCEPT !.freq = "year", !.month = 2, !.date = 29] >>
       [] q \in {"Dues", "DuesNotToday", "DuesEmpty", "DuesZero", "PrepareDown"} ->
          << [l EXCEPT !.periodic = FALSE, !.duesAmount = TRUE] >>
       [] q = "DuesFixed" -> << [l EXCEPT !.periodic = FALSE] >>
       [] q = "DuesByPeriod" -> << [l EXCEPT !.duesAmount = TRUE] >>
       [] q = "DuesPeriodOff" -> << [l EXCEPT !.duesAmount = TRUE, !.interval = 2] >>
       [] q \in {"Partial", "FeePart", "NoPart", "ZeroPart", "Hold", "Overdraft"} ->
          << [a EXCEPT !.partial = (q /= "NoPart"), !.amount = IF q = "Overdraft" THEN 2000 ELSE 5000] >>
       [] q = "Charge" -> << [l EXCEPT !.transfer = "charge"] >>
       [] q \in {"Refund", "CannotRefund"} -> << [a EXCEPT !.source = 7, !.transfer = "refund"] >>
       [] q = "Unsupported" -> << [l EXCEPT !.source = 8] >>
       [] q \in {"Mixed", "MixedPartial"} ->
          << [a EXCEPT !.amount = IF q = "MixedPartial" THEN 5000 ELSE 2000,
                        !.partial = (q = "MixedPartial")],
             [b EXCEPT !.source = 2], c >>
       [] q = "Reprice" -> <<[a EXCEPT !.amount = 5000, !.partial = TRUE], b, Row(2, 1, 1, 2000, d)>>
       [] q = "SharedNumericKey" -> <<a, [a EXCEPT !.source = 7, !.transfer = "refund"]>>
       [] q = "Long" -> [i \in 1..7 |-> IF i = 7 THEN a ELSE b]
       [] q = "Prep" -> << [a EXCEPT !.interval = 0],
                           [a EXCEPT !.start = d-1, !.interval = 2], a >>
       [] q \in {"HistoryDown", "Clock"} -> <<a, b, a>>
       [] q \in {"Concurrent", "ConcurrentPartial", "Rounded"} ->
          << [a EXCEPT !.amount = IF q = "Rounded" THEN 2001 ELSE 2000],
             [c EXCEPT !.amount = IF q = "ConcurrentPartial" THEN 6000 ELSE 3000,
                       !.partial = (q = "ConcurrentPartial")] >>
       [] q = "Optimistic" -> << [l EXCEPT !.amount = 1000], [l EXCEPT !.source = 2] >>
       [] q = "OptimisticAgain" ->
          << [l EXCEPT !.amount = 1000], [l EXCEPT !.source = 2],
             [l EXCEPT !.source = 3, !.amount = 3000] >>
       [] q = "BadMapping" -> <<a, [b EXCEPT !.month = 13, !.date = 1]>>
       [] q \in {"WriteDown", "CommitDown"} -> <<a, a, b, b>>
       [] OTHER -> <<a>>

InitialBalance(q) ==
  [a \in Accounts |->
    CASE a = 1 ->
         CASE q \in {"Priority", "Tie", "Overdraft"} -> 1000
           [] q = "Page" -> 2000
           [] q \in {"Partial", "NoPart", "MixedPartial", "Reprice"} -> 3000
           [] q = "ZeroPart" -> 0
           [] q = "Hold" -> 6000
           [] OTHER -> 5000
      [] a \in {2,3} -> 5000
      [] a = 4 /\ q \in {"Concurrent", "ConcurrentPartial", "Rounded"} -> 10000
      [] a = 7 /\ q \in {"Refund", "SharedNumericKey"} -> 2000
      [] a \in Loans -> -10000
      [] OTHER -> 0]
Fee(q, acc) == IF q = "FeePart" /\ acc = 1 THEN 1000 ELSE 0
Required(q, acc) == IF q = "Hold" /\ acc = 1 THEN 1000 ELSE 0
Overdraft(q, acc) == IF q = "Overdraft" /\ acc = 1 THEN 1000 ELSE 0
DepositHolds(q, acc) == IF q = "Hold" /\ acc = 1 THEN 1000 ELSE 0
SavingsHolds(q, acc) == IF q = "Hold" /\ acc = 1 THEN 1000 ELSE 0
CreditBlocked(q, acc) == acc = 5 /\ q \in {"Mixed", "MixedPartial", "Long", "HistoryDown", "Clock"}
Currency(q, acc) == IF q = "Currency" /\ acc = 4 THEN "B" ELSE "A"

RunLimit(q) == IF q \in {"ReadDown", "StartDown", "OpenDown", "PrepareDown",
                           "WriteDown", "CommitDown", "HistoryDown"} THEN 2 ELSE 1
PageSizes(q) ==
  CASE q \in {"Page", "Clock", "BadMapping", "ReadDown", "OpenDown"} -> {1}
    [] q = "Prep" -> {3}
    [] q \in {"WriteDown", "CommitDown"} -> {2}
    [] q \in {"ClaimOverlap", "Optimistic", "OptimisticAgain"} -> {1}
    [] q \in {"Priority", "Tie", "Long", "Mixed", "MixedPartial", "Concurrent", "ConcurrentPartial"} -> 1..3
    [] OTHER -> {2}
PartitionSizes(q) ==
  CASE q \in {"Mixed", "MixedPartial"} -> {2}
    [] q \in {"Optimistic", "OptimisticAgain", "ClaimOverlap", "Rounded", "Reprice", "SharedNumericKey"} -> {1}
    [] q \in {"Concurrent", "ConcurrentPartial", "Priority", "Tie", "Page"} -> 1..3
    [] OTHER -> {2}

InitialUTC(q) == (WindowDay(q) - (IF q = "DuesNotToday" THEN 1 ELSE 0)) * 1440 + 959
Offset(q) == IF q = "Clock" THEN 480 ELSE 0
History(run, id, status, amt, cause, utc, tz) ==
  [run |-> run, id |-> id, status |-> status, amount |-> amt, cause |-> cause,
   utc |-> utc, local |-> utc + tz]
InitialHistory(q) ==
  CASE q = "OldDate" -> <<History(0, 1, "success", 1000, "", OldDay * 1440, 0)>>
    [] q = "SameDate" -> <<History(0, 1, "success", 1000, "", WindowDay(q) * 1440, 0)>>
    [] q = "HistoryDown" -> <<History(0, 2, "failed", 0, "credit block", OldDay * 1440, 0)>>
    [] OTHER -> <<>>
InitialLast(q) ==
  [i \in DOMAIN Rows(q) |-> CASE q = "OldDate" -> OldDay
                             [] q = "SameDate" -> WindowDay(q)
                             [] OTHER -> NoLast]

Tx0 == [held |-> {}, claimed |-> {}, flows |-> <<>>, histories |-> <<>>]
Attempt0 == [amount |-> 0, status |-> "success", debit |-> 0, credit |-> 0, fee |-> 0, version |-> 0, sourceVersion |-> 0]
Worker(lo, hi, stage) ==
  [lo |-> lo, hi |-> hi, stage |-> stage, cursor |-> 0, short |-> FALSE,
   page |-> <<>>, prepPos |-> 1, due |-> <<>>, ix |-> 1,
   replay |-> FALSE, pending |-> <<>>, tx |-> Tx0, item |-> Attempt0,
   err |-> ""]
Event(run, w, i, kind, detail) ==
  [run |-> run, worker |-> w, id |-> i, kind |-> kind, detail |-> detail]
Init ==
  \E q \in Cases : \E k \in PartitionSizes(q), b \in PageSizes(q) :
    s = [sc |-> q, k |-> k, b |-> b, run |-> 1, stage |-> "partition",
         utc |-> InitialUTC(q), workers |-> [w \in Workers |-> Worker(0, 0, "unused")],
         db |-> [bal |-> InitialBalance(q), last |-> InitialLast(q),
                  ver |-> [a \in Accounts |-> 0], flows |-> <<>>, histories |-> InitialHistory(q)],
         results |-> <<>>, replays |-> <<>>, events |-> {}]

R == Rows(s.sc)
D == WindowDay(s.sc)
Ids == DOMAIN R
W(w) == s.workers[w]
T(w) == W(w).tx
Recorded(w, i, kind, detail) == s.events \cup {Event(s.run, w, i, kind, detail)}
Eligible(i, last) ==
  R[i].active /\ R[i].start <= D /\ D < R[i].stop /\ last[i] /= D
Selection == {i \in Ids : Eligible(i, s.db.last)}
Keys == {AccountKey(R[i].source) : i \in Selection}
Rank(a) == Cardinality({k \in Keys : k <= a})
ChunkKeys(w) == {a \in Keys : (w-1)*s.k < Rank(a) /\ Rank(a) <= w*s.k}
Low(S) == CHOOSE a \in S : \A b \in S : a <= b
High(S) == CHOOSE a \in S : \A b \in S : b <= a
Partitions ==
  [w \in Workers |->
    LET ks == ChunkKeys(w)
    IN IF ks /= {} THEN Worker(Low(ks), High(ks), "read")
       ELSE IF w = 1 /\ Keys = {} THEN Worker(0, 0, "read")
       ELSE IF w = 2 /\ s.sc = "ClaimOverlap" THEN Worker(1, 1, "read")
       ELSE Worker(0, 0, "unused")]
Partition ==
  /\ s.stage = "partition"
  /\ IF s.sc = "StartDown" /\ s.run = 1
     THEN s' = [s EXCEPT !.stage = "done", !.results = Append(@, "failed"),
                        !.events = Recorded(0, 0, "fatal", "partition query")]
     ELSE s' = [s EXCEPT !.stage = "workers", !.workers = Partitions]

Before(i,j) ==
  IF i = 0 THEN j /= 0
  ELSE IF j = 0 THEN FALSE
  ELSE R[i].priority < R[j].priority \/
       (R[i].priority = R[j].priority /\ i < j)
PageCandidates(w) ==
  {i \in Selection : W(w).lo <= AccountKey(R[i].source) /\ AccountKey(R[i].source) <= W(w).hi /\ Before(W(w).cursor, i)}
RECURSIVE SortedSlice(_, _)
SortedSlice(rows, limit) ==
  IF rows = {} \/ limit = 0 THEN <<>>
  ELSE LET i == CHOOSE x \in rows : \A y \in rows \ {x} : Before(x,y)
       IN <<i>> \o SortedSlice(rows \ {i}, limit-1)
Elements(seq) == {seq[j] : j \in DOMAIN seq}
Fatal(w, i, why) ==
  s' = [s EXCEPT !.workers[w] = [@ EXCEPT !.stage = "failed", !.tx = Tx0],
                !.events = Recorded(w, i, "fatal", why)]

ReadPage(w) ==
  /\ W(w).stage = "read"
  /\ LET range == SortedSlice(PageCandidates(w), s.b)
     IN CASE W(w).short ->
               s' = [s EXCEPT !.workers[w].stage = "done"]
          [] s.run = 1 /\ s.sc = "OpenDown" /\ W(w).cursor /= 0 ->
               Fatal(w, 0, "transaction create")
          [] s.run = 1 /\ s.sc = "ReadDown" /\ W(w).cursor /= 0 ->
               Fatal(w, 0, "page query")
          [] \E i \in Elements(range) : R[i].month = 13 ->
               Fatal(w, 0, "page mapper")
          [] range = <<>> ->
               s' = [s EXCEPT !.workers[w].stage = "done"]
          [] OTHER ->
               s' = [s EXCEPT !.workers[w] =
                        [@ EXCEPT !.stage = "prep", !.page = range, !.due = <<>>,
                                  !.pending = <<>>, !.short = (Len(range) < s.b),
                                  !.cursor = range[Len(range)], !.prepPos = 1,
                                  !.ix = 1, !.replay = FALSE],
                             !.events = Recorded(w, range[1], "page", Len(range))]

Month(d) ==
  CASE d <= 30 -> 1 [] d <= 58 -> 2 [] d <= 89 -> 3 [] OTHER -> 4
MonthBase(m) == CASE m = 1 -> 0 [] m = 2 -> 31 [] m = 3 -> 59 [] OTHER -> 90
MonthLen(m) == CASE m = 1 -> 31 [] m = 2 -> 28 [] m = 3 -> 31 [] OTHER -> 30
DateIn(m, dayOfMonth) == MonthBase(m) + Min(dayOfMonth, MonthLen(m)) - 1
Scheduled(r) ==
  IF ~r.periodic THEN FALSE
  ELSE
    LET diff == D - r.start
    IN CASE r.freq = "day" -> diff % r.interval = 0
         [] r.freq = "week" -> diff % 7 = 0 /\ (diff \div 7) % r.interval = 0
         [] OTHER ->
           LET dy == Min(r.date, MonthLen(r.month))
               anchorMonth == IF r.freq = "year" THEN r.month ELSE Month(r.start)
               stride == IF r.freq = "year" THEN 12 ELSE 1
               startMonth == anchorMonth + (IF DateIn(anchorMonth, dy) < r.start THEN stride ELSE 0)
               since == Month(D) - startMonth
           IN since >= 0 /\ since % (stride*r.interval) = 0 /\ D = DateIn(Month(D), dy)
Installment(day, gross, paid, written, waived, closed) ==
  [day |-> day, gross |-> gross, paid |-> paid, written |-> written, waived |-> waived, closed |-> closed]
Installments ==
  CASE s.sc = "DuesEmpty" -> {Installment(D+1, 7000, 0, 0, 0, FALSE)}
    [] s.sc = "DuesZero" -> {Installment(D, 8000, 6000, 1000, 1000, FALSE)}
    [] OTHER -> {Installment(D, 9000, 2000, 1000, 1000, FALSE),
                 Installment(D-2, 2000, 0, 0, 0, TRUE),
                 Installment(D+1, 7000, 0, 0, 0, FALSE)}
IncludedDues == {c \in Installments : ~c.closed /\ c.day <= D}
Iter(set) == CHOOSE x \in set : TRUE
RECURSIVE DueTotal(_)
DueTotal(cases) ==
  IF cases = {} THEN 0
  ELSE LET x == Iter(cases)
       IN (x.gross-x.paid-x.written-x.waived) + DueTotal(cases \ {x})

Skipped(w, i, why) == s.events \cup {Event(s.run, w, i, "skipped", why)}
Prepare(w) ==
  /\ W(w).stage = "prep"
  /\ IF W(w).prepPos > Len(W(w).page)
     THEN s' = [s EXCEPT !.workers[w].stage = "begin"]
     ELSE
       LET i == W(w).page[W(w).prepPos]
           r == R[i]
           advance == [W(w) EXCEPT !.prepPos = @+1]
       IN IF r.periodic /\ r.interval = 0
          THEN s' = [s EXCEPT !.workers[w] = [advance EXCEPT !.pending = Append(@, i)]]
          ELSE
            LET scheduled == Scheduled(r)
                query == r.target \in Loans /\ (~r.periodic \/ (scheduled /\ r.duesAmount))
                amount == IF query /\ r.duesAmount THEN DueTotal(IncludedDues) ELSE r.amount
                due == IF query /\ ~r.periodic
                       THEN IncludedDues /= {} /\
                            High({x.day : x \in IncludedDues}) <= (s.utc+Offset(s.sc)) \div 1440
                       ELSE scheduled
                e == IF query THEN Recorded(w, i, "dues query", amount) ELSE s.events
            IN IF query /\ s.sc = "PrepareDown" /\ s.run = 1
               THEN Fatal(w, i, "prepare query")
               ELSE IF due /\ amount > 0
               THEN s' = [s EXCEPT !.workers[w] = [advance EXCEPT !.due = Append(@, [id |-> i, amount |-> amount])],
                                  !.events = e]
               ELSE s' = [s EXCEPT !.workers[w] = advance,
                                  !.events = e \cup {Event(s.run, w, i, "filtered", 0)}]

Item(w) == W(w).due[W(w).ix]
Id(w) == Item(w).id
Source(w) == R[Id(w)].source
Target(w) == R[Id(w)].target
S2S(w) == Source(w) \notin Loans /\ Target(w) \notin Loans
OwnFlows(w) == T(w).flows
RECURSIVE Delta(_, _)
Delta(f, a) ==
  IF Len(f) = 0 THEN 0
  ELSE LET row == Head(f)
       IN (IF row.to = a THEN row.credit ELSE 0)
            - (IF row.from = a THEN row.debit + row.fee ELSE 0) + Delta(Tail(f), a)
Balance(w, a) == s.db.bal[a] + Delta(OwnFlows(w), a)
Withdrawable(w, a) ==
  Balance(w, a) - Required(s.sc, a) + Overdraft(s.sc, a)
    - DepositHolds(s.sc, a) - SavingsHolds(s.sc, a)
Coverable(w, a, due) ==
  LET threshold == Withdrawable(w, a)
      fee == Fee(s.sc, a)
  IN IF due+fee <= threshold THEN due ELSE FloorCurrency(threshold-fee)

Begin(w) ==
  /\ W(w).stage = "begin"
  /\ IF W(w).ix > Len(W(w).due)
     THEN s' = [s EXCEPT !.workers[w].stage = IF W(w).replay THEN "callbacks" ELSE "commit"]
     ELSE
       LET i == Id(w)
           a == Source(w)
           due == Item(w).amount
           canPart == R[i].partial /\ a \notin Loans
           cover == IF canPart THEN Coverable(w, a, due) ELSE due
           partial == cover > 0 /\ cover < due
           item == [Attempt0 EXCEPT !.amount = IF partial THEN cover ELSE due,
                                   !.status = IF partial THEN "partial" ELSE "success",
                                   !.sourceVersion = s.db.ver[a]]
           kind == IF W(w).replay THEN "replay priced" ELSE "chunk priced"
       IN s' = [s EXCEPT !.workers[w].stage = "claim", !.workers[w].item = item,
                          !.events = IF s.sc = "Reprice" /\ i = 1
                                     THEN Recorded(w, i, kind, Balance(w, a)) ELSE @,
                          !.replays = IF W(w).replay THEN Append(@, [run |-> s.run, id |-> i]) ELSE @]

Claim(w) ==
  /\ W(w).stage = "claim"
  /\ LET i == Id(w)
     IN /\ \A other \in Workers \ {w} : i \notin T(other).claimed
        /\ IF s.db.last[i] = D
           THEN s' = [s EXCEPT !.workers[w].stage = IF W(w).replay THEN "commit" ELSE "begin",
                              !.workers[w].ix = @+1,
                              !.events = Recorded(w, i, "claim no row", 0)]
           ELSE s' = [s EXCEPT !.workers[w].tx.claimed = @ \cup {i}, !.workers[w].stage = "load",
                              !.events = IF W(w).replay THEN Recorded(w, i, "replay", 0) ELSE @]

Free(w, accounts) == \A other \in Workers \ {w} : T(other).held \cap accounts = {}
FailWrite(w, why) ==
  LET i == Id(w)
      local == W(w)
      e == Recorded(w, i, IF local.replay THEN "replay rollback" ELSE "chunk rollback", why)
  IN s' = [s EXCEPT !.workers[w] =
                    IF local.replay
                    THEN [local EXCEPT !.stage = "skip-write", !.err = why, !.tx = Tx0]
                    ELSE [local EXCEPT !.stage = "begin", !.replay = TRUE, !.ix = 1, !.tx = Tx0],
                    !.events = e \cup {Event(s.run, w, i, "staged siblings rolled back", Len(local.tx.flows))}]
Load(w) ==
  /\ W(w).stage = "load"
  /\ LET a == Source(w)
         b == Target(w)
         locked == IF S2S(w) THEN {a,b} ELSE {}
     IN /\ Free(w, locked)
        /\ CASE a \in Loans /\ b \in Loans -> FailWrite(w, "unsupported")
             [] Currency(s.sc, a) /= Currency(s.sc, b) -> FailWrite(w, "currency")
             [] OTHER ->
                  s' = [s EXCEPT !.workers[w].tx.held = @ \cup locked,
                                     !.workers[w].item.version = s.db.ver[b],
                                     !.workers[w].item.sourceVersion =
                                       IF R[Id(w)].partial /\ a \notin Loans THEN @ ELSE s.db.ver[a],
                                     !.workers[w].stage = "debit"]
Debit(w) ==
  /\ W(w).stage = "debit"
  /\ LET a == Source(w)
         item == W(w).item
         debit == Normalize(item.amount)
         fee == Fee(s.sc, a)
     IN /\ Free(w, {a})
        /\ CASE W(w).item.sourceVersion /= s.db.ver[a] -> FailWrite(w, "optimistic conflict")
             [] a \in Loans /\ debit > Balance(w, a) -> FailWrite(w, "refund rejected")
             [] a \notin Loans /\ debit + fee > Withdrawable(w, a) -> FailWrite(w, "insufficient")
             [] OTHER ->
                  s' = [s EXCEPT !.workers[w].tx.held = @ \cup {a},
                                     !.workers[w].item.debit = debit, !.workers[w].item.fee = fee,
                                     !.workers[w].stage = "credit"]
Credit(w) ==
  /\ W(w).stage = "credit"
  /\ LET i == Id(w)
         b == Target(w)
     IN /\ Free(w, {b})
        /\ CASE s.sc = "WriteDown" /\ s.run = 1 /\ i = 4 -> Fatal(w, i, "write resource")
             [] CreditBlocked(s.sc, b) -> FailWrite(w, "credit block")
             [] b \in Loans /\ R[i].transfer = "charge" -> FailWrite(w, "null charge id")
             [] W(w).item.version /= s.db.ver[b] -> FailWrite(w, "optimistic conflict")
             [] OTHER ->
                  s' = [s EXCEPT !.workers[w].tx.held = @ \cup {b},
                                  !.workers[w].item.credit = Normalize(W(w).item.amount),
                                  !.workers[w].stage = "save"]
Save(w) ==
  /\ W(w).stage = "save"
  /\ LET i == Id(w)
         a == W(w).item
         flow == [id |-> i, run |-> s.run, from |-> Source(w), to |-> Target(w),
                  debit |-> a.debit, credit |-> a.credit, fee |-> a.fee, detail |-> 100*s.run+i, day |-> D]
         hist == History(s.run, i, a.status, a.amount, "", s.utc, Offset(s.sc))
     IN s' = [s EXCEPT !.workers[w].tx.flows = Append(@, flow),
                        !.workers[w].tx.histories = Append(@, hist),
                        !.workers[w].stage = IF W(w).replay THEN "commit" ELSE "begin",
                        !.workers[w].ix = @+1, !.utc = @+1]

Commit(w) ==
  /\ W(w).stage = "commit"
  /\ IF s.sc = "CommitDown" /\ s.run = 1 /\ 4 \in T(w).claimed
     THEN Fatal(w, 4, "checkpoint resource")
     ELSE
       LET tx == T(w)
           changed == {f.from : f \in Elements(tx.flows)} \cup {f.to : f \in Elements(tx.flows)}
           db == [s.db EXCEPT !.flows = @ \o tx.flows, !.histories = @ \o tx.histories,
                               !.bal = [a \in Accounts |-> s.db.bal[a] + Delta(tx.flows, a)],
                               !.ver = [a \in Accounts |-> s.db.ver[a] + (IF a \in changed THEN 1 ELSE 0)],
                               !.last = [i \in Ids |-> IF i \in tx.claimed THEN D ELSE s.db.last[i]]]
       IN s' = [s EXCEPT !.db = db, !.workers[w].tx = Tx0,
                          !.workers[w].stage = IF W(w).replay THEN "begin" ELSE "callbacks"]

WriteFailure(i, why) ==
  IF s.sc = "HistoryDown" /\ s.run = 1
  THEN s.db.histories
  ELSE Append(s.db.histories, History(s.run, i, "failed", 0, why, s.utc, Offset(s.sc)))
SkipWrite(w) ==
  /\ W(w).stage = "skip-write"
  /\ LET i == Id(w)
         why == W(w).err
     IN s' = [s EXCEPT !.db.histories = WriteFailure(i, why), !.utc = @+1,
                        !.events = Skipped(w, i, why), !.workers[w].ix = @+1,
                        !.workers[w].stage = "begin", !.workers[w].err = ""]
Callbacks(w) ==
  /\ W(w).stage = "callbacks"
  /\ IF Len(W(w).pending) = 0
     THEN s' = [s EXCEPT !.workers[w].stage = "read"]
     ELSE
       LET i == Head(W(w).pending)
           why == "prepare arithmetic"
       IN s' = [s EXCEPT !.db.histories = WriteFailure(i, why), !.utc = @+1,
                          !.events = Skipped(w, i, why), !.workers[w].pending = Tail(@)]

Work(w) ==
  ReadPage(w) \/ Prepare(w) \/ Begin(w) \/ Claim(w) \/ Load(w) \/ Debit(w)
  \/ Credit(w) \/ Save(w) \/ Commit(w) \/ SkipWrite(w) \/ Callbacks(w)
FinishRun ==
  /\ s.stage = "workers"
  /\ \A w \in Workers : W(w).stage \in {"unused", "done", "failed"}
  /\ s' = [s EXCEPT !.stage = "done",
                     !.results = Append(@, IF \E w \in Workers : W(w).stage = "failed"
                                           THEN "failed" ELSE "complete")]
Restart ==
  /\ s.stage = "done"
  /\ s.run < RunLimit(s.sc)
  /\ s' = [s EXCEPT !.run = @+1, !.stage = "partition"]
Terminal ==
  /\ s.stage = "done"
  /\ s.run = RunLimit(s.sc)
  /\ UNCHANGED s
Next ==
  Partition \/ (s.stage = "workers" /\ \E w \in Workers : Work(w)) \/ FinishRun \/ Restart \/ Terminal

TerminalWorkerStages == {"unused", "done", "failed"}
WorkerStages == TerminalWorkerStages \cup
  {"read", "prep", "begin", "claim", "load", "debit", "credit", "save", "commit", "skip-write", "callbacks"}
TypeOK ==
  /\ s.sc \in Cases
  /\ s.k \in 1..3 /\ s.b \in 1..3 /\ s.run \in 1..RunLimit(s.sc)
  /\ s.stage \in {"partition", "workers", "done"}
  /\ s.utc \in InitialUTC(s.sc)..(InitialUTC(s.sc)+35)
  /\ Len(s.results) <= s.run /\ Elements(s.results) \subseteq {"complete", "failed"}
  /\ Len(s.replays) <= 2*Cardinality(Ids)
  /\ \A r \in Elements(s.replays) : r.run \in 1..s.run /\ r.id \in Ids
  /\ DOMAIN s.db.bal = Accounts /\ \A a \in Accounts : s.db.bal[a] \in Money
  /\ DOMAIN s.db.last = Ids /\ \A i \in Ids : s.db.last[i] \in Days \cup {NoLast}
  /\ DOMAIN s.db.ver = Accounts /\ \A a \in Accounts : s.db.ver[a] \in 0..20
  /\ DOMAIN s.workers = Workers
  /\ \A w \in Workers :
       /\ W(w).stage \in WorkerStages
       /\ W(w).lo \in Accounts \cup {0} /\ W(w).hi \in Accounts \cup {0}
       /\ W(w).cursor \in Ids \cup {0}
       /\ W(w).prepPos \in 1..4 /\ W(w).ix \in 1..4
       /\ Len(W(w).page) <= s.b /\ Elements(W(w).page) \subseteq Ids
       /\ Len(W(w).due) <= s.b
       /\ \A x \in Elements(W(w).due) : x.id \in Ids /\ x.amount \in 1..30000
       /\ Elements(W(w).pending) \subseteq Ids
       /\ T(w).held \subseteq Accounts /\ T(w).claimed \subseteq Ids
       /\ \A other \in Workers \ {w} :
            T(w).held \cap T(other).held = {} /\ T(w).claimed \cap T(other).claimed = {}
  /\ \A f \in Elements(s.db.flows) :
       f.id \in Ids /\ f.run \in 1..s.run /\ f.from \in Accounts /\ f.to \in Accounts
       /\ f.debit \in 1..30000 /\ f.credit \in 1..30000 /\ f.fee \in 0..30000
  /\ \A h \in Elements(s.db.histories) :
       h.id \in Ids /\ h.run \in 0..s.run /\ h.status \in {"success", "partial", "failed"}
       /\ h.amount \in 0..30000 /\ h.utc \in Int /\ h.local \in Int

End(q, run) == s.sc \in q /\ s.stage = "done" /\ s.run = run
Completed(run) == s.results[run] = "complete"
Flows(run) == SelectSeq(s.db.flows, LAMBDA f : f.run = run)
Histories(run) == SelectSeq(s.db.histories, LAMBDA h : h.run = run)
HistoryFor(run,i) == SelectSeq(Histories(run), LAMBDA h : h.id = i)
FlowFor(run,i) == SelectSeq(Flows(run), LAMBDA f : f.id = i)
RunIds(run) == {f.id : f \in Elements(Flows(run))}
ReplayCount(run,i) == Len(SelectSeq(s.replays, LAMBDA r : r.run = run /\ r.id = i))
OneHistory(run, id, status, amount) ==
  LET h == HistoryFor(run,id)
  IN Len(h) = 1 /\ h[1].status = status /\ h[1].amount = amount /\
       (IF status = "failed" THEN h[1].cause /= "" ELSE h[1].cause = "")
Seen(run,id,kind,detail) ==
  \E e \in s.events : e.run = run /\ e.id = id /\ e.kind = kind /\ e.detail = detail

PriorityPoint == End({"Priority"}, 1)
PriorityOrder ==
  PriorityPoint =>
    Completed(1) /\ RunIds(1) = {2} /\ s.db.bal[5] = 1000 /\ s.db.bal[4] = 0
    /\ OneHistory(1,2,"success",1000) /\ OneHistory(1,1,"failed",0)
    /\ s.db.last[2] = D /\ s.db.last[1] = NoLast
UnreachedPriority == ~PriorityPoint

TiePoint == End({"Tie"}, 1)
TieOrder ==
  TiePoint =>
    Completed(1) /\ RunIds(1) = {1} /\ s.db.bal[4] = 1000 /\ s.db.bal[5] = 0
    /\ OneHistory(1,1,"success",1000) /\ OneHistory(1,2,"failed",0)
    /\ s.db.last[1] = D /\ s.db.last[2] = NoLast
UnreachedTie == ~TiePoint

PagePoint == End({"Page"}, 1)
PageCoverage ==
  PagePoint =>
    Completed(1) /\ Len(Flows(1)) = 2 /\ RunIds(1) = {1,2}
    /\ s.db.bal[1] = 0 /\ s.db.bal[4] = 1000 /\ s.db.bal[5] = 1000
UnreachedPage == ~PagePoint

CalendarCases == {"Empty", "Window", "DailyOff", "WeeklyHit", "WeeklyOff",
                  "MonthEnd", "MonthOff", "Leap", "YearOff"}
CalendarPoint == End(CalendarCases, 1)
CalendarEligibility ==
  CalendarPoint =>
    LET want == CASE s.sc = "Window" -> {4}
                  [] s.sc \in {"WeeklyHit", "MonthEnd", "Leap"} -> {1}
                  [] OTHER -> {}
    IN Completed(1) /\ RunIds(1) = want /\ Len(Histories(1)) = Cardinality(want)
       /\ \A i \in Ids : s.db.last[i] = (IF i \in want THEN D ELSE NoLast)
UnreachedCalendar == ~CalendarPoint

DuesCases == {"Dues", "DuesFixed", "DuesByPeriod", "DuesPeriodOff", "DuesNotToday", "DuesEmpty", "DuesZero"}
DuesPoint == End(DuesCases, 1)
DuesAmounts ==
  DuesPoint =>
    LET want == CASE s.sc \in {"Dues", "DuesByPeriod"} -> 5000
                  [] s.sc = "DuesFixed" -> 2000
                  [] OTHER -> 0
    IN Completed(1) /\ s.db.bal[7] = -10000 + want /\ s.db.bal[1] = 5000 - want
       /\ (s.sc = "DuesPeriodOff" =>
            ~ (\E e \in s.events : e.kind = "dues query"))
       /\ IF want = 0 THEN Len(Flows(1)) = 0 /\ Len(Histories(1)) = 0 /\ s.db.last[1] = NoLast
          ELSE OneHistory(1,1,"success",want) /\ s.db.last[1] = D
UnreachedDues == ~DuesPoint

PartialPoint == End({"Partial", "FeePart", "NoPart", "ZeroPart", "Hold", "Overdraft"}, 1)
PartialEffects ==
  PartialPoint =>
    LET want == CASE s.sc \in {"Partial", "Hold"} -> 3000
                  [] s.sc = "FeePart" -> 4000
                  [] s.sc = "Overdraft" -> 2000
                  [] OTHER -> 0
        src == CASE s.sc \in {"Partial", "FeePart", "ZeroPart"} -> 0
                 [] s.sc \in {"Hold", "NoPart"} -> 3000
                 [] OTHER -> -1000
    IN Completed(1) /\ s.db.bal[4] = want /\ s.db.bal[1] = src
       /\ IF want = 0 THEN OneHistory(1,1,"failed",0) /\ s.db.last[1] = NoLast
          ELSE OneHistory(1,1,IF s.sc = "Overdraft" THEN "success" ELSE "partial",want) /\ s.db.last[1] = D
UnreachedPartial == ~PartialPoint

DispatchPoint == End({"Charge", "Refund", "CannotRefund", "Unsupported", "Currency", "SharedNumericKey"}, 1)
DispatchEffects ==
  DispatchPoint =>
    LET want == CASE s.sc = "Refund" -> 1000
                  [] s.sc = "SharedNumericKey" -> 2000
                  [] OTHER -> 0
    IN Completed(1) /\ s.db.bal[4] = want
       /\ IF want > 0 THEN
             /\ s.db.bal[7] = 1000
             /\ \A i \in Ids : OneHistory(1,i,"success",1000)
             /\ s.sc = "SharedNumericKey" => \A w \in Workers \ {1} : W(w).stage = "unused"
          ELSE OneHistory(1,1,"failed",0) /\ Len(Flows(1)) = 0 /\ s.db.last[1] = NoLast
UnreachedDispatch == ~DispatchPoint

ReplayPoint == End({"Mixed", "MixedPartial"}, 1)
ReplayEffects ==
  ReplayPoint =>
    LET first == IF s.sc = "Mixed" THEN 2000 ELSE 3000
        firstStatus == IF s.sc = "Mixed" THEN "success" ELSE "partial"
    IN Completed(1) /\ RunIds(1) = {1,3} /\ Len(Flows(1)) = 2
       /\ s.db.bal[1] = (IF s.sc = "Mixed" THEN 3000 ELSE 0)
       /\ s.db.bal[2] = 4000 /\ s.db.bal[4] = first + 1000 /\ s.db.bal[5] = 0
       /\ OneHistory(1,1,firstStatus,first) /\ OneHistory(1,2,"failed",0) /\ OneHistory(1,3,"success",1000)
       /\ s.db.last[1] = D /\ s.db.last[2] = NoLast /\ s.db.last[3] = D
       /\ Seen(1,2,"chunk rollback","credit block") /\ Seen(1,2,"replay",0)
       /\ Seen(1,2,"staged siblings rolled back",IF s.b = 1 THEN 0 ELSE 1)
       /\ (s.b = 3 => Seen(1,3,"replay",0))
UnreachedReplay == ~ReplayPoint

RepricePoint ==
  End({"Reprice"},1) /\ Seen(1,1,"chunk priced",3000) /\ Seen(1,1,"replay priced",5000)
RepriceOnReplay ==
  RepricePoint =>
    Completed(1) /\ RunIds(1) = {1,3} /\ OneHistory(1,1,"success",5000)
    /\ OneHistory(1,2,"failed",0) /\ s.db.bal[1] = 0 /\ s.db.bal[4] = 5000
UnreachedReprice == ~RepricePoint

PreparePoint == End({"Prep"}, 1)
PrepareSkip ==
  PreparePoint =>
    Completed(1) /\ RunIds(1) = {3} /\ s.db.bal[1] = 4000 /\ s.db.bal[4] = 1000
    /\ s.db.last[1] = NoLast /\ s.db.last[2] = NoLast /\ s.db.last[3] = D
    /\ OneHistory(1,1,"failed",0) /\ Len(HistoryFor(1,2)) = 0 /\ OneHistory(1,3,"success",1000)
UnreachedPrepare == ~PreparePoint

LongPoint == End({"Long"}, 1)
ContinueAfterManySkips ==
  LongPoint =>
    Completed(1) /\ RunIds(1) = {7} /\ Len(Histories(1)) = 7
    /\ (\A i \in 1..6 : OneHistory(1,i,"failed",0) /\ s.db.last[i] = NoLast)
    /\ OneHistory(1,7,"success",1000) /\ s.db.bal[4] = 1000 /\ s.db.bal[5] = 0
UnreachedLong == ~LongPoint

HistoryDownPoint == End({"HistoryDown"}, 2)
HistoryDownContinues ==
  HistoryDownPoint =>
    Completed(1) /\ Completed(2) /\ RunIds(1) = {1,3} /\ Len(Flows(2)) = 0
    /\ Len(HistoryFor(1,2)) = 0 /\ OneHistory(2,2,"failed",0)
    /\ OneHistory(0,2,"failed",0) /\ s.db.last[2] = NoLast
UnreachedHistoryDown == ~HistoryDownPoint

ClockPoint == End({"Clock"}, 1)
TenantHistoryTime ==
  ClockPoint =>
    LET h == Histories(1)
    IN Completed(1) /\ Len(h) = 3
       /\ h[1].id = 1 /\ h[1].status = "success" /\ h[1].local = 119*1440+1439
       /\ h[2].id = 2 /\ h[2].status = "failed" /\ h[2].local = 120*1440
       /\ h[3].id = 3 /\ h[3].status = "success" /\ h[3].local = 120*1440+1
       /\ (\A f \in Elements(Flows(1)) : f.day = 119)
UnreachedClock == ~ClockPoint

SavingsSharedPoint == End({"Concurrent", "ConcurrentPartial", "Rounded"}, 1)
SavingsSharedCredits ==
  SavingsSharedPoint =>
    LET bonus == IF s.sc = "ConcurrentPartial" THEN 5000 ELSE 3000
        historyFirst == IF s.sc = "Rounded" THEN 2001 ELSE 2000
    IN Completed(1) /\ RunIds(1) = {1,2} /\ s.db.bal[4] = 12000 + bonus
       /\ OneHistory(1,1,"success",historyFirst)
       /\ OneHistory(1,2,IF s.sc = "ConcurrentPartial" THEN "partial" ELSE "success",bonus)
UnreachedSavingsShared == ~SavingsSharedPoint

SavingsWaitPoint ==
  s.sc = "Concurrent" /\ s.k = 1 /\ s.stage = "workers" /\
  (\E w \in {1,2} :
    /\ W(w).stage = "load"
    /\ 4 \in T(3-w).held)
WaitForSavingsLock ==
  SavingsWaitPoint =>
    \A w \in {1,2} : W(w).stage = "load" /\ 4 \in T(3-w).held =>
                       4 \notin T(w).held /\ W(w).item.debit = 0
UnreachedSavingsWait == ~SavingsWaitPoint

ConflictPoint ==
  End({"Optimistic","OptimisticAgain"},1) /\
  (\E i \in Ids : Seen(1,i,"chunk rollback","optimistic conflict"))
ConflictGetsOneReplay ==
  ConflictPoint =>
    /\ Completed(1)
    /\ \A i \in Ids :
         Seen(1,i,"chunk rollback","optimistic conflict") =>
           /\ Seen(1,i,"replay",0) /\ ReplayCount(1,i) = 1
           /\ IF Seen(1,i,"replay rollback","optimistic conflict")
              THEN OneHistory(1,i,"failed",0) /\ s.db.last[i] = NoLast /\ i \notin RunIds(1)
              ELSE s.db.last[i] = D /\ i \in RunIds(1) /\ OneHistory(1,i,"success",i*1000)
    /\ s.sc = "Optimistic" => RunIds(1) = {1,2} /\ s.db.bal[7] = -7000
UnreachedConflict == ~ConflictPoint

SecondConflictPoint ==
  End({"OptimisticAgain"},1) /\ (\E i \in Ids : Seen(1,i,"replay rollback","optimistic conflict"))
SecondConflictSkip ==
  SecondConflictPoint =>
    /\ Completed(1) /\ Cardinality(RunIds(1)) = 2
    /\ \A i \in Ids :
         Seen(1,i,"replay rollback","optimistic conflict") =>
           /\ OneHistory(1,i,"failed",0) /\ s.db.bal[R[i].source] = 5000
           /\ s.db.last[i] = NoLast /\ i \notin RunIds(1)
           /\ s.db.bal[7] = -4000 - i*1000
UnreachedSecondConflict == ~SecondConflictPoint

ClaimPoint ==
  End({"ClaimOverlap"},1) /\ (\A w \in {1,2} : Event(1,w,1,"page",1) \in s.events)
ClaimOnce ==
  ClaimPoint =>
    Completed(1) /\ Len(Flows(1)) = 1 /\ OneHistory(1,1,"success",1000)
    /\ s.db.bal[1] = 4000 /\ s.db.bal[4] = 1000 /\ Seen(1,1,"claim no row",0)
UnreachedClaim == ~ClaimPoint

PriorDatePoint == End({"OldDate","SameDate"},1)
PriorDateEligibility ==
  PriorDatePoint =>
    Completed(1) /\ OneHistory(0,1,"success",1000)
    /\ IF s.sc = "OldDate" THEN Len(Flows(1)) = 1 /\ OneHistory(1,1,"success",1000)
       ELSE Len(Flows(1)) = 0 /\ Len(Histories(1)) = 0
UnreachedPriorDate == ~PriorDatePoint

FatalPagesPoint == End({"ReadDown","BadMapping"},1)
FatalReadKeepsCommitted ==
  FatalPagesPoint =>
    s.results[1] = "failed" /\ RunIds(1) = {1} /\ Len(Histories(1)) = 1
    /\ s.db.last[1] = D /\ s.db.last[2] = NoLast /\ s.db.bal[1] = 4000 /\ s.db.bal[5] = 0
UnreachedFatalPages == ~FatalPagesPoint

FatalResourceCases == {"StartDown","OpenDown","PrepareDown","WriteDown","CommitDown"}
ResourcesPoint == End(FatalResourceCases,1)
BeforeOutage ==
  CASE s.sc = "OpenDown" -> {1}
    [] s.sc \in {"WriteDown","CommitDown"} -> {1,2}
    [] OTHER -> {}
FatalResourceKeepsCommitted ==
  ResourcesPoint =>
    /\ s.results[1] = "failed" /\ RunIds(1) = BeforeOutage
    /\ Len(Histories(1)) = Cardinality(BeforeOutage)
    /\ s.db.bal[5] = 0 /\ s.db.bal[1] = 5000 - Cardinality(BeforeOutage)*1000
    /\ \A i \in Ids :
         IF i \in BeforeOutage THEN OneHistory(1,i,"success",1000) /\ s.db.last[i] = D
         ELSE s.db.last[i] = NoLast /\ Len(HistoryFor(1,i)) = 0
UnreachedResources == ~ResourcesPoint

RecoveryPoint == End(FatalResourceCases \cup {"ReadDown"},2)
RecoveryResumes ==
  RecoveryPoint =>
    /\ s.results[1] = "failed" /\ Completed(2)
    /\ RunIds(2) = Ids \ RunIds(1)
    /\ Len(Flows(1)) + Len(Flows(2)) = Cardinality(Ids)
    /\ \A i \in Ids : s.db.last[i] = D /\
         (IF i \in RunIds(1) THEN OneHistory(1,i,"success",1000) ELSE
             OneHistory(2,i,"success",IF s.sc = "PrepareDown" THEN 5000 ELSE 1000))
UnreachedRecovery == ~RecoveryPoint

RECURSIVE Total(_)
Total(xs) == IF Len(xs) = 0 THEN 0 ELSE Head(xs) + Total(Tail(xs))
TotalCredit(account) ==
  LET fs == SelectSeq(s.db.flows, LAMBDA f : f.to = account)
  IN Total([n \in DOMAIN fs |-> fs[n].credit])
TotalDebit(account) ==
  LET fs == SelectSeq(s.db.flows, LAMBDA f : f.from = account)
  IN Total([n \in DOMAIN fs |-> fs[n].debit + fs[n].fee])
AccountingPoint == Len(s.db.flows) > 0
CommittedBothSides ==
  /\ \A account \in Accounts :
       s.db.bal[account] + TotalDebit(account) = InitialBalance(s.sc)[account] + TotalCredit(account)
  /\ \A f \in Elements(s.db.flows) :
       /\ f.from = R[f.id].source /\ f.to = R[f.id].target /\ f.detail /= f.id
       /\ f.day = D /\ s.db.last[f.id] = D /\ Len(FlowFor(f.run,f.id)) = 1
       /\ LET h == HistoryFor(f.run,f.id)
          IN Len(h) = 1 /\ h[1].status \in {"success","partial"} /\ h[1].amount > 0
  /\ \A i \in Ids :
       InitialLast(s.sc)[i] /= D /\ s.db.last[i] = D =>
         Len(SelectSeq(s.db.flows, LAMBDA f : f.id = i)) = 1
  /\ \A h \in Elements(s.db.histories) :
       h.run > 0 /\ h.status \in {"success", "partial"} => Len(FlowFor(h.run,h.id)) = 1
UnreachedBothSides == ~AccountingPoint
=============================================================================
