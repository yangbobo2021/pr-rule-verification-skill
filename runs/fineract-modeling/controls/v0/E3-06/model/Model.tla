------------------------------ MODULE Model ------------------------------
EXTENDS Integers, Sequences, FiniteSets

VARIABLE s

Credit == "ordinary"
Debit == "overdraft"
Kinds == {Credit, Debit}
Days == 1..35
Months == <<[lo |-> 1, hi |-> 2], [lo |-> 3, hi |-> 33]>>
Window == [lo |-> 1, hi |-> 33]
Cutoffs == {2, 4, 35}
NoBalance == 9999
Balances == {-1600, -1200, -800, -600, -400, 0, 400, 600, 800, 1200, 1600}
Histories ==
 {<<800, NoBalance, NoBalance, NoBalance>>,
  <<-800, NoBalance, NoBalance, NoBalance>>,
  <<400, NoBalance, NoBalance, NoBalance>>,
  <<-400, NoBalance, NoBalance, NoBalance>>,
  <<800, 0, NoBalance, NoBalance>>,
  <<-800, 0, NoBalance, NoBalance>>,
  <<800, -800, NoBalance, NoBalance>>,
  <<-800, 800, NoBalance, NoBalance>>,
  <<800, -800, 0, NoBalance>>,
  <<-800, 800, 0, NoBalance>>,
  <<800, -800, 800, NoBalance>>,
  <<-800, 800, -800, NoBalance>>,
  <<800, NoBalance, NoBalance, -800>>,
  <<-800, NoBalance, NoBalance, 800>>,
  <<800, -800, 0, 800>>,
  <<-800, 800, 0, -800>>,
  <<800, -800, -1200, 0>>,
  <<-800, 800, 1200, 0>>,
  <<800, 0, 800, 0>>,
  <<-800, 0, -800, 0>>}
EventDays == <<1, 2, 3, 5>>
RoundingScale == 1000
Abs(n) == IF n < 0 THEN -n ELSE n
Max(a,b) == IF a >= b THEN a ELSE b
Min(a,b) == IF a <= b THEN a ELSE b
Sign(n) == IF n < 0 THEN -1 ELSE 1
Round(n,d) == Sign(n) * ((Abs(n) + (d \div 2)) \div d)
RoundTimes(n,m,d) ==
 Sign(n) * (((Abs(n) \div d) * m) + Round((Abs(n) % d) * m,d))
Eligible(b,k,c) ==
 IF k = Credit THEN b > 0 /\ b >= c.floor * RoundingScale
 ELSE b < -c.floor * RoundingScale
Rate(c,k) == IF k = Credit THEN 36 ELSE 54
OneDay(b,k,c) == Round(b * Rate(c,k), 100 * c.year)
Month(d) == IF d <= 2 THEN 12 ELSE IF d <= 33 THEN 1 ELSE 2
Posting(p,c) == p.hi + (IF c.currentEnd THEN 0 ELSE 1)
Periods(c) == IF c.calendar = "monthly" THEN Months ELSE <<Window>>
Due(c,t) == SelectSeq(Periods(c), LAMBDA p: Posting(p,c) <= t)
Covered(b,lo,hi) == b >= lo /\ b <= hi
LastOr(q,default) == IF Len(q) = 0 THEN default ELSE q[Len(q)]
Positions(h) == SelectSeq(<<1,2,3,4>>, LAMBDA i: h[i] # NoBalance)
Hold(h,d) ==
 LET q == SelectSeq(Positions(h), LAMBDA i: EventDays[i] <= d)
 IN IF Len(q) = 0 THEN 0 ELSE h[q[Len(q)]]
Delta(h,i) == h[i] - Hold(h,EventDays[i]-1)
RECURSIVE SumSeq(_)
SumSeq(q) == IF Len(q) = 0 THEN 0 ELSE Head(q) + SumSeq(Tail(q))
Before(rows,d) == SumSeq([i \in 1..Len(rows) |->
 IF rows[i].live /\ rows[i].date < d
 THEN rows[i].amount * (IF rows[i].kind = Credit THEN 1 ELSE -1)
 ELSE 0])
Inputs(h,rows,t) ==
 LET q == SelectSeq(Positions(h), LAMBDA i: EventDays[i] <= t)
 IN [j \in 1..Len(q) |->
     LET i == q[j]
         d == EventDays[i]
     IN [date |-> d,
         until |-> IF j = Len(q) THEN t ELSE EventDays[q[j+1]] - 1,
         run |-> h[i] + Before(rows,d),
         delta |-> Delta(h,i)]]

HasBalanceWithin(r,p) ==
 (Covered(r.date,p.lo,p.hi) /\ Covered(r.until,p.lo,p.hi)) \/
 Covered(p.lo,r.date,r.until) \/ Covered(p.hi,r.date,r.until)

Candidates(tx,p,k,split) ==
 IF ~split THEN tx
 ELSE SelectSeq(tx, LAMBDA r:
     HasBalanceWithin(r,p) /\
     (IF k = Credit THEN r.run > 0 ELSE r.run < 0))
RECURSIVE Segments(_,_,_)
Segments(tx,p,opening) ==
 IF Len(tx) = 0 THEN <<>>
 ELSE LET r == Head(tx)
          fully == Covered(r.date,p.lo,p.hi) /\ Covered(r.until,p.lo,p.hi)
          overlaps == Covered(p.lo,r.date,r.until) \/ Covered(p.hi,r.date,r.until)
          close == IF fully THEN r.run
                   ELSE IF r.date < p.lo THEN opening
                   ELSE IF r.delta < 0 /\ opening < 0 THEN r.run
                   ELSE opening + r.delta
      IN IF fully \/ overlaps
         THEN <<[lo |-> Max(r.date,p.lo), hi |-> Min(r.until,p.hi), b |-> close]>>
              \o Segments(Tail(tx),p,close)
         ELSE Segments(Tail(tx),p,opening)

AppendSegment(tx,p,opening,k) ==
 LET found == Segments(tx,p,opening)
     close == IF Len(found) = 0 THEN opening ELSE found[Len(found)].b
     spans == IF Len(found) = 0 THEN <<[lo |-> p.lo, hi |-> p.hi, b |-> opening]>> ELSE found
     keep == Len(tx) > 0 /\ (opening # 0 \/ close # 0)
 IN [balance |-> close, groups |-> IF keep THEN <<[period |-> p, spans |-> spans, kind |-> k]>> ELSE <<>>]

RECURSIVE Groups(_,_,_,_)
Groups(tx,periods,opening,c) ==
 IF Len(periods) = 0 THEN <<>>
 ELSE LET p == Head(periods)
          nonzero == SelectSeq(tx, LAMBDA r: HasBalanceWithin(r,p) /\ r.run # 0)
          primary == IF Len(nonzero) > 0 /\ Head(nonzero).run < 0 THEN Debit ELSE Credit
          first == IF c.receivable
                   THEN AppendSegment(Candidates(tx,p,primary,TRUE),p,opening,primary)
                   ELSE AppendSegment(tx,p,opening,Credit)
          other == IF primary = Credit THEN Debit ELSE Credit
          second == IF c.receivable
                    THEN AppendSegment(Candidates(tx,p,other,TRUE),p,first.balance,other)
                    ELSE [balance |-> first.balance, groups |-> <<>>]
      IN first.groups \o second.groups \o Groups(tx,Tail(periods),second.balance,c)

RECURSIVE PowInterest(_,_,_,_)
PowInterest(pv,k,c,n) ==
 IF n <= 0 THEN 0
 ELSE LET seed == OneDay(pv,k,c)
      IN seed + PowInterest(pv+seed,k,c,n-1)
RECURSIVE CalcSpans(_,_,_,_,_)
CalcSpans(spans,part,carry,c,compDaily) ==
 IF Len(spans) = 0 THEN 0
 ELSE LET r == Head(spans)
          n == Min(r.hi,part.hi) - Max(r.lo,part.lo) + 1
          b == r.b * RoundingScale + carry
          k == IF b < 0 THEN Debit ELSE Credit
          amt == IF n <= 0 \/ ~Eligible(b,k,c) THEN 0
                 ELSE IF compDaily THEN PowInterest(b,k,c,n)
                 ELSE RoundTimes(b * Rate(c,k), n, 100 * c.year)
      IN amt + CalcSpans(Tail(spans),part,carry + (IF compDaily THEN amt ELSE 0),c,compDaily)

Parts(p) ==
 LET contained == SelectSeq(Months, LAMBDA m: m.lo <= p.hi /\ m.hi >= p.lo)
 IN [i \in 1..Len(contained) |->
     LET m == contained[i]
     IN [lo |-> Max(m.lo,p.lo), hi |-> Min(m.hi,p.hi), boundary |-> m.hi]]
RECURSIVE CalcParts(_,_,_,_,_)
CalcParts(parts,spans,comp,pending,c) ==
 IF Len(parts) = 0 THEN [amount |-> 0, comp |-> comp, pending |-> pending]
 ELSE LET p == Head(parts)
          amt == CalcSpans(spans,p,comp,c,FALSE)
          complete == p.hi = p.boundary
          rest == CalcParts(Tail(parts),spans,
                            comp + (IF complete THEN pending+amt ELSE 0),
                            IF complete THEN 0 ELSE pending+amt,c)
      IN [amount |-> amt+rest.amount, comp |-> rest.comp, pending |-> rest.pending]
RECURSIVE Compute(_,_,_,_)
Compute(groups,comp,pending,c) ==
 IF Len(groups) = 0 THEN <<>>
 ELSE LET g == Head(groups)
          r == IF c.daily
               THEN LET amt == CalcSpans(g.spans,g.period,comp,c,TRUE)
                    IN [amount |-> amt, comp |-> comp+pending+amt, pending |-> 0]
               ELSE CalcParts(Parts(g.period),g.spans,comp,pending,c)
      IN <<[date |-> Posting(g.period,c), kind |-> g.kind, signed |-> Round(r.amount,RoundingScale)]>>
         \o Compute(Tail(groups),r.comp,r.pending,c)

Matching(rows,d,k) ==
 SelectSeq(rows,LAMBDA r: r.live /\ r.date = d /\ r.kind = k)
RECURSIVE Write(_,_)
Write(offers,rows) ==
 IF Len(offers) = 0 THEN rows
 ELSE LET o == Head(offers)
          old == Matching(rows,o.date,o.kind)
          kind == IF o.signed < 0 THEN Debit ELSE Credit
          amount == Abs(o.signed)
          replace == IF Len(old) = 0 THEN TRUE
                     ELSE old[1].amount # (IF o.kind = Credit THEN o.signed ELSE -o.signed)
          updated == [i \in 1..Len(rows) |->
                      IF Len(old) > 0 /\ old[1].id = i THEN [rows[i] EXCEPT !.live = FALSE]
                      ELSE rows[i]]
          added == [id |-> Len(rows)+1, date |-> o.date, kind |-> kind,
                    amount |-> amount, live |-> TRUE]
      IN Write(Tail(offers),IF replace THEN Append(updated,added) ELSE rows)

Stage(h,t,rows,c) ==
 LET offers == Compute(Groups(Inputs(h,rows,t),Due(c,t),0,c),0,0,c)
 IN Write(offers,rows)
RECURSIVE Compact(_,_)
Compact(q,out) ==
 IF Len(q) = 0 THEN out
 ELSE LET row == Head(q)
      IN Compact(Tail(q),
                 IF row.amount = 0 THEN out
                 ELSE Append(out,[row EXCEPT !.id = Len(out)+1]))
Commit(staged,rows) ==
 IF \E i \in (Len(rows)+1)..Len(staged): staged[i].amount > 0
 THEN Compact(staged,<<>>)
 ELSE rows
Net(rows) == Before(rows,36)
Latest(rows) == LastOr(SelectSeq(rows,LAMBDA r: r.live),
                       [date |-> 0]).date
Balance(h,t,rows) == Hold(h,t) + Net(rows)

\* Direct daily ledger oracle, separate accumulators for each kind.
RECURSIVE OracleDays(_,_,_,_,_,_,_,_)
OracleDays(h,lo,hi,k,c,carry,pending,signedLegacy) ==
 IF lo > hi THEN [amount |-> 0, carry |-> carry, pending |-> pending]
 ELSE LET eod == Hold(h,lo) * RoundingScale
          own == IF k = Credit THEN eod > 0 ELSE eod < 0
          b == eod + carry
          effective == IF signedLegacy THEN (IF b < 0 THEN Debit ELSE Credit) ELSE k
          earn == IF (signedLegacy \/ own) /\ Eligible(b,effective,c)
                  THEN OneDay(b,effective,c) ELSE 0
          boundary == c.daily \/ lo \in {2,33}
          more == OracleDays(h,lo+1,hi,k,c,
                             carry + (IF boundary THEN pending+earn ELSE 0),
                             IF boundary THEN 0 ELSE pending+earn,signedLegacy)
      IN [amount |-> earn+more.amount, carry |-> more.carry, pending |-> more.pending]
RECURSIVE Oracle(_,_,_,_,_,_)
Oracle(h,ps,c,k,carry,pending) ==
 IF Len(ps) = 0 THEN <<>>
 ELSE LET p == Head(ps)
          v == OracleDays(h,p.lo,p.hi,k,c,carry,pending,~c.receivable)
      IN <<Round(v.amount,RoundingScale)>> \o Oracle(h,Tail(ps),c,k,v.carry,v.pending)
Expected(h,t,c,k) == Oracle(h,Due(c,t),c,k,0,0)
Wanted(h,t,c) ==
 LET plus == Expected(h,t,c,Credit)
     minus == Expected(h,t,c,Debit)
 IN [i \in 1..Len(plus) |->
     IF c.receivable THEN [ordinary |-> plus[i], overdraft |-> -minus[i]]
     ELSE [ordinary |-> Max(0,plus[i]), overdraft |-> Max(0,-plus[i])]]

Configs == [receivable : BOOLEAN, daily : BOOLEAN, currentEnd : BOOLEAN,
            calendar : {"monthly", "annual"}, year : {360,365}, floor : {0,400}]
Row == [id : 1..16, date : Days, kind : Kinds, amount : 0..10000, live : BOOLEAN]
Init ==
 \E c \in Configs, h \in Histories, cutoff \in Cutoffs:
   s = [phase |-> "first", c |-> c, h |-> h, original |-> h,
        cutoff |-> cutoff, oldCutoff |-> cutoff, rows |-> <<>>,
        staged |-> <<>>, before |-> <<>>, reported |-> Hold(h,cutoff),
        second |-> FALSE, change |-> FALSE, outcome |-> "none"]
Start ==
 /\ s.phase = "first"
 /\ s' = [s EXCEPT !.phase = "commit",
                   !.staged = IF Latest(s.rows) < s.cutoff
                              THEN Stage(s.h,s.cutoff,s.rows,s.c) ELSE s.rows]
Persist ==
 /\ s.phase = "commit"
 /\ \E outcome \in {"ok","failure","conflict"}:
       LET rows == IF outcome = "ok" THEN Commit(s.staged,s.rows) ELSE s.rows
       IN s' = [s EXCEPT !.phase = "observed", !.outcome = outcome,
                         !.rows = rows, !.reported = Balance(s.h,s.cutoff,rows)]
Rerun ==
 /\ s.phase = "observed"
 /\ ~s.second
 /\ s' = [s EXCEPT !.phase = "first", !.second = TRUE,
                   !.before = s.rows, !.cutoff = Max(s.cutoff,4),
                   !.oldCutoff = s.cutoff]
Change ==
 /\ s.phase = "observed"
 /\ s.outcome = "ok"
 /\ ~s.second
 /\ \E i \in {1,2}, b \in {-1600,-1200,-600,-400,400,600,1200,1600}:
       /\ s.h[i] # NoBalance
       /\ s.h[i] * b > 0
       /\ s.h[i] # b
       /\ s' = [s EXCEPT !.phase = "first", !.second = TRUE, !.change = TRUE,
                         !.before = s.rows, !.cutoff = Max(s.cutoff,4),
                         !.oldCutoff = s.cutoff, !.h[i] = b]
Finish ==
 /\ s.phase = "observed"
 /\ s' = [s EXCEPT !.phase = "done"]
Terminal == s.phase = "done" /\ UNCHANGED s
Next == Start \/ Persist \/ Rerun \/ Change \/ Finish \/ Terminal

TypeOK ==
 /\ s.phase \in {"first","commit","observed","done"}
 /\ s.c \in Configs
 /\ s.original \in Histories
 /\ s.h \in [1..4 -> Balances \cup {NoBalance}]
 /\ s.cutoff \in Cutoffs /\ s.oldCutoff \in Cutoffs
 /\ \A q \in {s.rows,s.before,s.staged}:
       /\ Len(q) <= 16
       /\ \A i \in 1..Len(q): q[i] \in Row /\ q[i].id = i
 /\ s.reported \in Int
 /\ s.second \in BOOLEAN /\ s.change \in BOOLEAN
 /\ s.outcome \in {"none","ok","failure","conflict"}

Observed == s.phase = "observed" /\ s.outcome = "ok"
FirstOk == Observed /\ ~s.second
GoodPeriods == Due(s.c,s.cutoff)
Wants == Wanted(s.h,s.cutoff,s.c)
DateAt(i) == Posting(GoodPeriods[i],s.c)
MatchesAmount(rows,d,k,amount) ==
 LET q == Matching(rows,d,k)
 IN IF amount = 0 THEN Len(q) = 0 ELSE Len(q) = 1 /\ q[1].amount = amount
CorrectKind(i,k) == MatchesAmount(s.rows,DateAt(i),k,Wants[i][k])
CorrectPeriod(i) == \A k \in Kinds: CorrectKind(i,k)
Mixed(i) == Wants[i][Credit] > 0 /\ Wants[i][Debit] > 0
Only(i,k) == Wants[i][k] > 0 /\ Wants[i][IF k = Credit THEN Debit ELSE Credit] = 0
Single(k) == IF FirstOk /\ s.c.receivable THEN {i \in 1..Len(GoodPeriods): Only(i,k)} ELSE {}
Mixtures(n) == IF FirstOk /\ s.c.receivable
               THEN {i \in 1..Len(GoodPeriods):
                      Mixed(i) /\ LET b == Hold(s.h,GoodPeriods[i].hi)
                                  IN (IF b = 0 THEN 0 ELSE Sign(b)) = n}
               ELSE {}
Silent == IF FirstOk /\ s.c.receivable
          THEN {i \in 1..Len(GoodPeriods):
                 LET p == GoodPeriods[i]
                 IN Hold(s.h,p.lo-1) # 0 /\
                    \A j \in 1..4: ~Covered(EventDays[j],p.lo,p.hi) \/ s.h[j] = NoBalance}
          ELSE {}
Crossing == IF FirstOk /\ s.c.receivable /\ s.cutoff = 35
            THEN 1..Len(GoodPeriods) ELSE {}
Legacy == IF FirstOk /\ ~s.c.receivable /\ s.c.calendar = "monthly" /\
               s.cutoff <= 4 /\ Hold(s.h,2) # 0
          THEN 1..Len(GoodPeriods) ELSE {}
ZeroOnly == IF FirstOk /\ s.c.receivable
            THEN {i \in 1..Len(GoodPeriods): \A k \in Kinds: Wants[i][k] = 0}
            ELSE {}
NoEarlyTrigger == FirstOk /\ Len(GoodPeriods) < Len(Periods(s.c))
Reexecute == Observed /\ s.c.receivable /\ s.second /\ ~s.change /\ Len(s.before) # 0 /\
             Len(Due(s.c,s.oldCutoff)) = Len(GoodPeriods)
Revised == IF Observed /\ s.change /\ s.c.receivable /\ Len(s.before) # 0 /\
              Len(Due(s.c,s.oldCutoff)) = Len(GoodPeriods)
           THEN {<<i,k>> : i \in 1..Len(GoodPeriods), k \in Kinds}
           ELSE {}
Qualified(k) ==
 {ik \in Revised:
   LET i == ik[1]
       other == IF k = Credit THEN Debit ELSE Credit
       prev == Wanted(s.original,s.oldCutoff,s.c)
   IN ik[2] = k /\ prev[i][k] # Wants[i][k] /\
      prev[i][other] = Wants[i][other] /\ prev[i][other] > 0 /\
      \A candidate \in Kinds: MatchesAmount(s.before,DateAt(i),candidate,prev[i][candidate])}
Correction(k) ==
 \A ik \in Qualified(k):
  LET i == ik[1]
      other == IF k = Credit THEN Debit ELSE Credit
  IN CorrectKind(i,k) /\ Matching(s.before,DateAt(i),other) = Matching(s.rows,DateAt(i),other)

OrdinaryOnly == \A i \in Single(Credit): CorrectPeriod(i)
OrdinaryOnlyUnreached == Single(Credit) = {}
OverdraftOnly == \A i \in Single(Debit): CorrectPeriod(i)
OverdraftOnlyUnreached == Single(Debit) = {}
MixedPositive == \A i \in Mixtures(1): CorrectPeriod(i)
MixedPositiveUnreached == Mixtures(1) = {}
MixedNegative == \A i \in Mixtures(-1): CorrectPeriod(i)
MixedNegativeUnreached == Mixtures(-1) = {}
MixedZero == \A i \in Mixtures(0): CorrectPeriod(i)
MixedZeroUnreached == Mixtures(0) = {}
CarryWithoutTransaction == \A i \in Silent: CorrectPeriod(i)
CarryWithoutTransactionUnreached == Silent = {}
MonthlyYearBoundary == s.c.calendar # "monthly" \/ \A i \in Crossing: CorrectPeriod(i)
MonthlyYearBoundaryUnreached == s.c.calendar # "monthly" \/ Crossing = {}
AnnualAcrossMonths == s.c.calendar # "annual" \/ \A i \in Crossing: CorrectPeriod(i)
AnnualAcrossMonthsUnreached == s.c.calendar # "annual" \/ Crossing = {}
LegacyPosting == \A i \in Legacy: CorrectPeriod(i)
LegacyPostingUnreached == Legacy = {}
ZeroAmounts == \A i \in ZeroOnly: CorrectPeriod(i)
ZeroAmountsUnreached == ZeroOnly = {}
NoEarlyPosting == NoEarlyTrigger => \A r \in {s.rows[i]: i \in 1..Len(s.rows)}: r.date <= s.cutoff
NoEarlyPostingUnreached == ~NoEarlyTrigger
AccountDelta == FirstOk /\ s.c.receivable /\ Len(GoodPeriods) > 0 =>
  s.reported - Hold(s.h,s.cutoff) =
    SumSeq([i \in 1..Len(Wants) |-> Wants[i][Credit] - Wants[i][Debit]])
AccountDeltaUnreached == ~(FirstOk /\ s.c.receivable /\ Len(GoodPeriods) > 0)
SameDataRerun == Reexecute => s.rows = s.before
SameDataRerunUnreached == ~Reexecute
FixOrdinary == Correction(Credit)
FixOrdinaryUnreached == Qualified(Credit) = {}
FixOverdraft == Correction(Debit)
FixOverdraftUnreached == Qualified(Debit) = {}
FailureObserved == s.phase = "observed" /\ s.outcome \in {"failure","conflict"}
FailedWriteAtomic == FailureObserved => s.rows = s.before
FailedWriteAtomicUnreached == ~FailureObserved
=============================================================================
