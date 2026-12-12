------------------------------- MODULE Model -------------------------------
EXTENDS Integers, Sequences, FiniteSets

VARIABLES profile, saved, before, evt, result, writes, commits, jobs, sinceJob, lastJob
vars == <<profile, saved, before, evt, result, writes, commits, jobs, sinceJob, lastJob>>

Profiles == {"fullDaily", "fullAverage", "advance", "noPivot", "strict",
             "relaxed", "strictHistory", "fullPosted", "fee", "closed", "closedLate"}
Days == 1..5
Accounts == {"A", "B"}
Kinds == {"deposit", "withdrawal", "fee", "posting", "accrual"}
Event(k, d, n) == [kind |-> k, day |-> d, amount |-> n]
NoEvent == Event("none", 0, 0)
Row(a,k,d,n) == [owner |-> a, kind |-> k, day |-> d, amount |-> n,
                  reversed |-> FALSE, finish |-> 0, days |-> 0, run |-> 0]
Leg(i, g, debit, n) == [id |-> i, gl |-> g, debit |-> debit, amount |-> n]
Max(x,y) == IF x > y THEN x ELSE y
Min(x,y) == IF x < y THEN x ELSE y

Restricted == profile \in {"noPivot", "strict", "strictHistory", "relaxed"}
PostingDate == IF profile \in {"strict", "strictHistory", "relaxed", "fullPosted"} THEN 3 ELSE 0
RelaxDays == IF profile = "relaxed" THEN 1 ELSE 0
Cutoff == IF Restricted /\ PostingDate # 0 THEN PostingDate - RelaxDays ELSE 1
Clock == IF profile \in {"fullAverage", "noPivot", "strict", "strictHistory", "relaxed", "fullPosted"} THEN 4 ELSE 5
Average(a) == a = "A" /\ profile \in {"fullAverage", "advance", "closedLate"}
Closure == IF profile \in {"closed","closedLate"} THEN 2 ELSE 0
Ids(rows) == 1..Len(rows)
RowsFor(rows,a) == {i \in Ids(rows) : rows[i].owner = a}
Live(rows,ids) == {i \in ids : ~rows[i].reversed}
AccrualIds(rows, a) == {i \in RowsFor(rows,a) : rows[i].kind = "accrual"}
AtDate(rows, ids, d) == {i \in ids : rows[i].day = d}
Cash(r) == CASE r.kind \in {"deposit","posting"} -> r.amount
             [] r.kind \in {"withdrawal","fee"} -> -r.amount
             [] OTHER -> 0
InterestCash(r) == IF r.kind = "posting" THEN 0 ELSE Cash(r)
DateOrder(rows,i,j) == \/ rows[i].day < rows[j].day
                       \/ rows[i].day = rows[j].day /\ i < j
First(rows, ids) == CHOOSE i \in ids : \A j \in ids : i = j \/ DateOrder(rows,i,j)

RECURSIVE SumCash(_, _), SumAmounts(_, _), SumDays(_, _, _)
SumCash(rows, ids) ==
  IF ids = {} THEN 0 ELSE LET i == CHOOSE j \in ids : TRUE
  IN Cash(rows[i]) + SumCash(rows, ids \ {i})
SumAmounts(rows, ids) ==
  IF ids = {} THEN 0 ELSE LET i == CHOOSE j \in ids : TRUE
  IN rows[i].amount + SumAmounts(rows, ids \ {i})
SumDays(vals, d, last) ==
  IF d > last THEN 0 ELSE vals[d] + SumDays(vals, d+1, last)

WorkingIds(rows, a) ==
  {i \in RowsFor(rows,a) : a # "A" \/ ~Restricted \/ rows[i].day >= Cutoff}
Prefix(rows, ids, i) == {j \in ids : j = i \/ DateOrder(rows,j,i)}
Opening(rows, a) ==
  IF a = "A" /\ profile = "relaxed"
  THEN LET prior == Live(rows, AtDate(rows,RowsFor(rows,a),Cutoff-1))
       IN IF prior = {} THEN 0 ELSE rows[CHOOSE i \in prior : \A j \in prior : j <= i].run
  ELSE 0
NextBalanceEnd(rows, timed, id, cutoff) ==
  LET following == {j \in timed : DateOrder(rows,id,j)}
  IN IF following = {} THEN cutoff ELSE rows[First(rows,following)].day - 1
Refresh(rows, ids, opening, till) ==
  LET live == Live(rows,ids)
      timed == {i \in live : rows[i].kind # "posting"}
  IN [i \in Ids(rows) |->
       IF i \notin ids THEN rows[i]
       ELSE IF i \notin live THEN [rows[i] EXCEPT !.run = 0, !.finish = 0, !.days = 0]
       ELSE IF rows[i].kind = "posting"
            THEN [rows[i] EXCEPT !.run = opening + SumCash(rows,Prefix(rows,live,i))]
            ELSE LET actualEnd == NextBalanceEnd(rows,timed,i,till)
                 IN [rows[i] EXCEPT !.run = opening + SumCash(rows,Prefix(rows,live,i)),
                       !.finish = Max(rows[i].day,actualEnd), !.days = actualEnd-rows[i].day+1]]

Periods(a, till) ==
  IF Average(a) THEN <<[low |-> 1, high |-> till]>>
  ELSE [d \in 1..till |-> [low |-> d, high |-> d]]
Details(rows,a) == {i \in Live(rows,RowsFor(rows,a)): rows[i].kind # "posting" /\ rows[i].finish # 0}
Intersects(r,p) == r.day <= p.high /\ r.finish >= p.low
RoundInterest(centsDays) == (2*centsDays + 1000) \div 2000
RECURSIVE Consume(_, _, _, _, _)
Consume(rows, ids, p, open, weights) ==
  IF ids = {} THEN [close |-> open, weights |-> weights]
  ELSE LET i == First(rows,ids)
           r == rows[i]
           close == IF r.day < p.low THEN open
                    ELSE IF r.kind \in {"withdrawal","fee"} /\ open <= 0 THEN r.run
                    ELSE open + InterestCash(r)
           n == IF r.day >= p.low /\ r.finish <= p.high
                THEN r.days
                ELSE Min(p.high,r.finish) - Max(p.low,r.day) + 1
       IN Consume(rows, ids \ {i}, p, close, weights + close*n)
PeriodResult(rows,a,p,opening) ==
  LET details == {i \in Details(rows,a): Intersects(rows[i],p)}
  IN IF details = {}
     THEN [close |-> opening, weights |-> opening*(p.high-p.low+1)]
     ELSE Consume(rows,details,p,opening,0)
RECURSIVE PlanAccruals(_, _, _, _, _)
PlanAccruals(rows,a,periods,k,opening) ==
  IF k > Len(periods) THEN <<>>
  ELSE LET p == periods[k]
           outcome == PeriodResult(rows,a,p,opening)
           interest == RoundInterest(outcome.weights)
           already == AtDate(rows,AccrualIds(rows,a),p.high)
           rest == PlanAccruals(rows,a,periods,k+1,outcome.close)
       IN IF Live(rows,already) = {} /\ interest # 0
          THEN <<[Row(a,"accrual",p.high,interest) EXCEPT !.run=outcome.close]>> \o rest
          ELSE rest

OriginalLegs(r, i, oldMapping) ==
  LET d == CASE r.kind = "accrual" -> IF oldMapping THEN 1 ELSE 3
              [] r.kind = "deposit" -> 5
              [] r.kind \in {"withdrawal","fee"} -> 6
              [] OTHER -> IF oldMapping THEN 2 ELSE 4
      c == CASE r.kind = "accrual" -> IF oldMapping THEN 2 ELSE 4
              [] r.kind \in {"deposit","posting"} -> 6
              [] r.kind = "fee" -> 7
              [] OTHER -> 5
  IN IF r.amount = 0 THEN <<>> ELSE <<Leg(i,d,TRUE,r.amount), Leg(i,c,FALSE,r.amount)>>
RECURSIVE Mirror(_, _, _), Book(_, _, _, _, _)
Mirror(gl, i, j) ==
  IF j > Len(gl) THEN <<>>
  ELSE LET entry == gl[j]
           tail == Mirror(gl,i,j+1)
       IN IF entry.id = i
          THEN <<[entry EXCEPT !.debit = ~@]>> \o tail
          ELSE tail
Book(rows,gl,bridge,k,oldMapping) ==
  IF k > Len(rows) THEN gl
  ELSE LET r == rows[k]
           lines == IF k \notin bridge THEN <<>>
                    ELSE IF r.reversed THEN Mirror(gl,k,1)
                    ELSE OriginalLegs(r,k,oldMapping)
       IN Book(rows,gl \o lines,bridge,k+1,oldMapping)
Read(rows,a) == Live(rows,RowsFor(rows,a))
Bridge(old,new,oldLoaded,newLoaded) ==
  {i \in newLoaded : IF i \notin oldLoaded THEN TRUE
       ELSE new[i].reversed /\ ~old[i].reversed}
FlexFee(req) == IF profile = "fee" /\ req.kind = "withdrawal" THEN 100 ELSE 0
AddCash(rows,req) ==
  LET fee == FlexFee(req)
      cash == Row("A",req.kind,req.day,req.amount)
  IN IF fee = 0 THEN Append(rows,cash)
     ELSE rows \o <<Row("A","fee",req.day,fee),cash>>
Repost(rows, req) ==
  IF profile # "fullPosted" \/ req.day >= PostingDate THEN rows
  ELSE LET posting == CHOOSE i \in Live(rows,RowsFor(rows,"A")) :
                          rows[i].kind = "posting" /\ rows[i].day = PostingDate
           period == [low |-> 1, high |-> PostingDate-1]
           earned == RoundInterest(PeriodResult(rows,"A",period,0).weights)
       IN IF rows[posting].amount = earned THEN rows
          ELSE Append([rows EXCEPT ![posting].reversed = TRUE],Row("A","posting",PostingDate,earned))
DomainRows(rows, req) ==
  LET loaded == WorkingIds(rows,"A")
      staged == [i \in Ids(rows) |->
                   IF i \in loaded /\ rows[i].kind = "accrual" /\ rows[i].day >= req.day
                   THEN [rows[i] EXCEPT !.reversed = TRUE] ELSE rows[i]]
      cash == AddCash(staged,req)
      refreshed == Refresh(cash,WorkingIds(cash,"A"),Opening(rows,"A"),Clock)
      reposted == Repost(refreshed,req)
  IN IF refreshed = reposted THEN refreshed ELSE Refresh(reposted,WorkingIds(reposted,"A"),0,Clock)
BalanceInvalid(rows,req,opening) ==
  LET live == Live(rows,WorkingIds(rows,"A"))
  IN req.kind = "withdrawal"
     /\ \E i \in live : Cash(rows[i]) < 0 /\ opening + SumCash(rows,Prefix(rows,live,i)) < 0
Outcome(state,req) ==
  IF req.day < Cutoff THEN "cutoff"
  ELSE LET rows == DomainRows(state.rows,req)
           bridge == Bridge(state.rows,rows,WorkingIds(state.rows,"A"),WorkingIds(rows,"A"))
           closed == {i \in bridge : rows[i].day <= Closure}
       IN IF BalanceInvalid(rows,req,Opening(state.rows,"A")) THEN "insufficient"
          ELSE IF closed = {} THEN "committed"
          ELSE LET firstRejected == CHOOSE i \in closed : \A j \in closed : i <= j
                   acceptedBefore == {i \in bridge : i < firstRejected}
                   pendingGl == Book(rows,state.gl,acceptedBefore,1,FALSE)
               IN IF Len(pendingGl) > Len(state.gl) THEN "closureLate" ELSE "closure"
ApplyRequest(state,req) ==
  LET rows == DomainRows(state.rows,req)
      bridge == Bridge(state.rows,rows,WorkingIds(state.rows,"A"),WorkingIds(rows,"A"))
  IN [state EXCEPT !.rows = rows, !.gl = Book(rows,state.gl,bridge,1,FALSE),
        !.balance["A"] = Opening(state.rows,"A") + SumCash(rows,Live(rows,WorkingIds(rows,"A")))]
Accrue(state,a,till,oldMapping) ==
  LET accrualRows == PlanAccruals(state.rows,a,Periods(a,till),1,0)
      rows == state.rows \o accrualRows
      bridge == (Len(state.rows)+1)..Len(rows)
      startingDate == IF state.accrued[a] = 0 THEN 1 ELSE state.accrued[a]
  IN [state EXCEPT !.rows = rows, !.gl = Book(rows,state.gl,bridge,1,oldMapping),
                   !.accrued[a] = startingDate]

InitialCash ==
  CASE profile = "strict" ->
       <<Row("A","posting",3,0),Row("A","deposit",3,1000),Row("B","deposit",1,1000)>>
    [] profile \in {"relaxed", "strictHistory"} ->
       <<Row("A","deposit",1,100),Row("A","posting",3,0),
         Row("A","deposit",3,900),Row("B","deposit",1,1000)>>
    [] profile = "fullPosted" ->
       <<Row("A","deposit",1,1000),Row("A","posting",3,2),Row("B","deposit",1,1000)>>
    [] OTHER -> <<Row("A","deposit",1,1000),Row("B","deposit",1,1000)>>
InitialState ==
  LET refreshed == Refresh(Refresh(InitialCash,RowsFor(InitialCash,"A"),0,4),
                           RowsFor(InitialCash,"B"),0,4)
      setup == [rows |-> refreshed, gl |-> Book(refreshed,<<>>,Ids(refreshed),1,TRUE),
                balance |-> [a \in Accounts |-> SumCash(refreshed,RowsFor(refreshed,a))],
                accrued |-> [a \in Accounts |-> 0]]
  IN Accrue(Accrue(setup,"A",4,TRUE),"B",4,TRUE)

Input ==
  CASE profile \in {"strict", "strictHistory"} ->
       {Event(k,d,100) : k \in {"deposit","withdrawal"}, d \in {2,3,4}}
    [] profile = "relaxed" ->
       {Event(k,d,100) : k \in {"deposit","withdrawal"}, d \in {1,2,3}}
    [] profile = "fullPosted" ->
       {Event("deposit",2,1000),Event("withdrawal",2,1000),Event("deposit",4,1000)}
    [] profile = "fee" ->
       {Event("deposit",2,100),Event("withdrawal",2,100),Event("withdrawal",2,1000)}
    [] profile \in {"closed","closedLate"} ->
       {Event("deposit",2,100),Event("withdrawal",2,100),Event("deposit",5,100)}
    [] OTHER ->
       {Event("deposit",d,1000): d \in {1,2,4,Clock}}
       \cup {Event("withdrawal",d,1000): d \in {1,2,4,Clock}}
       \cup {Event("withdrawal",2,1100)}

Init ==
  /\ profile \in Profiles
  /\ saved = InitialState
  /\ before = saved
  /\ evt = NoEvent
  /\ result = "initial"
  /\ writes = 0 /\ commits = 0 /\ jobs = 0 /\ sinceJob = 0 /\ lastJob = 0

Write(req) ==
  /\ writes < 2
  /\ before' = saved /\ evt' = req
  /\ result' = Outcome(saved,req)
  /\ saved' = IF result' = "committed" THEN ApplyRequest(saved,req) ELSE saved
  /\ writes' = writes + 1
  /\ commits' = IF result' = "committed" THEN commits+1 ELSE commits
  /\ sinceJob' = IF result' = "committed" THEN sinceJob+1 ELSE sinceJob
  /\ UNCHANGED <<profile,jobs,lastJob>>

Job ==
  /\ writes > 0 /\ jobs < 2
  /\ before' = saved /\ evt' = Event("job",Clock,0)
  /\ saved' = Accrue(saved,"A",Clock,FALSE)
  /\ result' = "processed"
  /\ jobs' = jobs + 1 /\ lastJob' = sinceJob /\ sinceJob' = 0
  /\ UNCHANGED <<profile,writes,commits>>

Next == (\E req \in Input : Write(req)) \/ Job
        \/ (writes = 2 /\ jobs = 2 /\ UNCHANGED vars)

StateOK(s) ==
  /\ DOMAIN s.balance = Accounts /\ \A a \in Accounts : s.balance[a] \in Int
  /\ DOMAIN s.accrued = Accounts /\ \A a \in Accounts : s.accrued[a] \in 0..1
  /\ \A i \in Ids(s.rows) :
       LET r == s.rows[i] IN
        /\ r.owner \in Accounts /\ r.kind \in Kinds /\ r.day \in Days
        /\ r.reversed \in BOOLEAN /\ r.amount \in Nat
        /\ r.finish \in 0..5 /\ r.run \in Int /\ r.days \in 0..5
  /\ \A j \in 1..Len(s.gl) :
       LET e == s.gl[j] IN
        /\ e.id \in Ids(s.rows) /\ e.gl \in 1..7 /\ e.debit \in BOOLEAN /\ e.amount \in Nat
TypeOK ==
  /\ profile \in Profiles /\ StateOK(saved) /\ StateOK(before)
  /\ evt.kind \in {"none","deposit","withdrawal","job"}
  /\ evt.day \in 0..5 /\ evt.amount \in Nat
  /\ result \in {"initial","committed","cutoff","insufficient","closure","closureLate","processed"}
  /\ writes \in 0..2 /\ commits \in 0..writes /\ jobs \in 0..2 /\ sinceJob \in 0..2 /\ lastJob \in 0..2

RuleCash(rows,a,d) ==
  SumCash(rows,{i \in RowsFor(rows,a) : ~rows[i].reversed /\ rows[i].day <= d})
RuleAccrualBase(rows,a,d) ==
  SumCash(rows,{i \in RowsFor(rows,a) :
                  ~rows[i].reversed /\ rows[i].day <= d /\ rows[i].kind # "posting"})
ExpectedAt(s,d) ==
  LET source == [k \in Days |-> RuleAccrualBase(s.rows,"A",k)]
      low == IF Average("A") THEN 1 ELSE d
  IN (SumDays(source,low,d)+500) \div 1000
NeedsWrite == evt.kind \in {"deposit","withdrawal"}
RequestDelta == IF evt.kind = "deposit" THEN evt.amount ELSE -evt.amount
ExpectedFee == IF evt.kind = "withdrawal" /\ profile = "fee" THEN 100 ELSE 0
AllowedDate == ~Restricted \/ PostingDate = 0 \/ evt.day >= PostingDate-RelaxDays
EnoughFunds == evt.kind = "deposit" \/
  (\A d \in evt.day..Clock : RuleCash(before.rows,"A",d)+RequestDelta-ExpectedFee >= 0)
ShouldCommit == NeedsWrite /\ AllowedDate /\ EnoughFunds /\ evt.day > Closure
WasCommitted == NeedsWrite /\ result = "committed"
Affected ==
  {i \in Live(before.rows,AccrualIds(before.rows,"A")) : before.rows[i].day >= evt.day}
ImmediatelyReversed ==
  \A i \in Affected : i \in Ids(saved.rows) /\ saved.rows[i].reversed
FullDepositCase == ShouldCommit /\ ~Restricted /\ evt.kind = "deposit" /\ Affected # {}
FullWithdrawalCase == ShouldCommit /\ ~Restricted /\ evt.kind = "withdrawal" /\ Affected # {}
RestrictedDepositCase == ShouldCommit /\ Restricted /\ evt.kind = "deposit" /\ Affected # {}
RestrictedWithdrawalCase == ShouldCommit /\ Restricted /\ evt.kind = "withdrawal" /\ Affected # {}
CheckAllowedSuccess == ShouldCommit => WasCommitted
NoAllowedSuccess == ~ShouldCommit
CheckFullDeposit == FullDepositCase => ImmediatelyReversed
NoFullDeposit == ~FullDepositCase
CheckFullWithdrawal == FullWithdrawalCase => ImmediatelyReversed
NoFullWithdrawal == ~FullWithdrawalCase
CheckRestrictedDeposit == RestrictedDepositCase => ImmediatelyReversed
NoRestrictedDeposit == ~RestrictedDepositCase
CheckRestrictedWithdrawal == RestrictedWithdrawalCase => ImmediatelyReversed
NoRestrictedWithdrawal == ~RestrictedWithdrawalCase
CheckTraceability == WasCommitted =>
  \A i \in AccrualIds(before.rows,"A") :
     /\ i \in Ids(saved.rows) /\ saved.rows[i].kind = "accrual"
     /\ saved.rows[i].owner = "A" /\ saved.rows[i].day = before.rows[i].day
     /\ saved.rows[i].amount = before.rows[i].amount
NoTraceability == ~(WasCommitted /\ AccrualIds(before.rows,"A") # {})
Protected == {i \in AccrualIds(before.rows,"A") : before.rows[i].day < evt.day}
             \cup AccrualIds(before.rows,"B")
CheckUntouched == WasCommitted =>
  /\ \A i \in Protected : saved.rows[i].reversed = before.rows[i].reversed
  /\ \A i \in AccrualIds(before.rows,"B") : saved.rows[i] = before.rows[i]
  /\ \A j \in (Len(before.gl)+1)..Len(saved.gl) : saved.gl[j].id \notin Protected
NoUntouched == ~(WasCommitted /\ Protected # {})
NewLegs == (Len(before.gl)+1)..Len(saved.gl)
OldReversals ==
  {i \in AccrualIds(before.rows,"A"): before.rows[i].reversed /\ before.rows[i].day >= evt.day}
CheckNoRepeat == (WasCommitted /\ OldReversals # {}) =>
  /\ \A i \in OldReversals : saved.rows[i].reversed
  /\ \A j \in NewLegs : saved.gl[j].id \notin OldReversals
NoRepeatCase == ~(WasCommitted /\ OldReversals # {})
CheckNoAffected == (WasCommitted /\ Affected = {}) =>
  /\ \A i \in AccrualIds(before.rows,"A") : saved.rows[i].reversed = before.rows[i].reversed
  /\ \A j \in NewLegs : saved.gl[j].id \notin AccrualIds(before.rows,"A")
NoNoAffectedCase == ~(WasCommitted /\ Affected = {})
Flipped == {i \in Affected : saved.rows[i].reversed}
EntryCount(gl, indices, id, account, amount, debit) ==
  Cardinality({j \in indices : gl[j].id = id /\ gl[j].gl = account
                  /\ gl[j].amount = amount /\ gl[j].debit = debit})
CheckGLMirror == (WasCommitted /\ Flipped # {}) =>
  /\ SubSeq(saved.gl,1,Len(before.gl)) = before.gl
  /\ \A i \in Flipped :
     LET old == {j \in 1..Len(before.gl) : before.gl[j].id = i}
         new == {j \in NewLegs : saved.gl[j].id = i}
     IN Cardinality(old) = Cardinality(new) /\
        \A j \in old :
           LET e == before.gl[j] IN
           EntryCount(before.gl,old,i,e.gl,e.amount,e.debit)
              = EntryCount(saved.gl,new,i,e.gl,e.amount,~e.debit)
NoGLMirror == ~(WasCommitted /\ Flipped # {})
RulePostingChange ==
  IF profile # "fullPosted" \/ evt.day >= 3 THEN 0
  ELSE LET historical == RuleAccrualBase(before.rows,"A",1)+RuleAccrualBase(before.rows,"A",2)
           oldPosting == SumAmounts(before.rows,
                           {i \in Read(before.rows,"A") : before.rows[i].kind = "posting"})
       IN (historical + RequestDelta*(3-evt.day)+500) \div 1000 - oldPosting
CheckCustomer == WasCommitted =>
  /\ saved.balance["A"] = RuleCash(before.rows,"A",Clock) + RequestDelta - ExpectedFee + RulePostingChange
  /\ saved.balance["B"] = before.balance["B"]
NoCustomer == ~WasCommitted
CheckFeeBalance == (WasCommitted /\ ExpectedFee > 0) =>
  saved.balance["A"] = before.balance["A"] + RequestDelta - ExpectedFee
NoFeeBalance == ~(WasCommitted /\ ExpectedFee > 0)
PostingCase == WasCommitted /\ profile = "fullPosted" /\ evt.day < PostingDate
CheckRepostedBalance == PostingCase =>
  /\ saved.balance["A"] = before.balance["A"] + RequestDelta + RulePostingChange
  /\ SumAmounts(saved.rows,{i \in Read(saved.rows,"A") : saved.rows[i].kind = "posting"})
       = SumAmounts(before.rows,{i \in Read(before.rows,"A") : before.rows[i].kind = "posting"}) + RulePostingChange
NoRepostedBalance == ~PostingCase
AtCutoff == ShouldCommit /\ Restricted /\ PostingDate # 0 /\ evt.day = PostingDate-RelaxDays
CheckCutoffDay == AtCutoff => WasCommitted
NoCutoffDay == ~AtCutoff
BeforeCutoff == NeedsWrite /\ ~AllowedDate
CheckEarlyCutoff == BeforeCutoff => result = "cutoff" /\ saved = before
NoEarlyCutoff == ~BeforeCutoff
ShouldInsufficient == NeedsWrite /\ AllowedDate /\ ~EnoughFunds
CheckBalanceFailure == ShouldInsufficient => result = "insufficient" /\ saved = before
NoBalanceFailure == ~ShouldInsufficient
ShouldClose == NeedsWrite /\ AllowedDate /\ EnoughFunds /\ evt.day <= Closure
CheckGLClosureFailure == ShouldClose => result \in {"closure","closureLate"} /\ saved = before
NoGLClosureFailure == ~ShouldClose
LateClosureCase == ShouldClose /\ profile = "closedLate"
CheckLateLedgerRollback == LateClosureCase => result = "closureLate" /\ saved = before
NoLateLedgerRollback == ~LateClosureCase

DidJob == evt.kind = "job"
RulePeriods == IF Average("A") THEN {evt.day} ELSE 1..evt.day
ActualAt(s,d) == Live(s.rows,AtDate(s.rows,AccrualIds(s.rows,"A"),d))
WasReversedAt(s,d) ==
  \E i \in AtDate(s.rows,AccrualIds(s.rows,"A"),d) : s.rows[i].reversed
ReplacementDates ==
  {d \in RulePeriods : WasReversedAt(before,d) /\ ActualAt(before,d) = {}
                         /\ ExpectedAt(before,d) > 0}
ZeroCloseDates == {d \in ReplacementDates : RuleAccrualBase(before.rows,"A",d) = 0}
ZeroInterestDates ==
  {d \in RulePeriods : WasReversedAt(before,d) /\ ExpectedAt(before,d) = 0}
AccrualAmount(s,d) == SumAmounts(s.rows,ActualAt(s,d))
RECURSIVE LedgerSum(_, _, _, _), ExpectedTotal(_, _, _)
LedgerSum(gl, ids, accounts, cursor) ==
  IF cursor > Len(gl) THEN 0
  ELSE LET e == gl[cursor]
           quantity == IF e.id \in ids /\ e.gl \in accounts
                       THEN IF e.debit THEN e.amount ELSE -e.amount ELSE 0
       IN quantity + LedgerSum(gl,ids,accounts,cursor+1)
NetExpense(s,ids) == LedgerSum(s.gl,ids,{1,3},1)
NetPayable(s,ids) == LedgerSum(s.gl,ids,{2,4},1)
ExpectedTotal(s,ds,d) ==
  IF d = 0 THEN 0 ELSE (IF d \in ds THEN ExpectedAt(s,d) ELSE 0) + ExpectedTotal(s,ds,d-1)
CheckReplacement == DidJob =>
  \A d \in ReplacementDates :
    /\ Cardinality(ActualAt(saved,d)) = 1
    /\ AccrualAmount(saved,d) = ExpectedAt(before,d)
NoReplacement == ~(DidJob /\ ReplacementDates # {})
CheckZeroClose == DidJob =>
  \A d \in ZeroCloseDates :
    /\ Cardinality(ActualAt(saved,d)) = 1
    /\ AccrualAmount(saved,d) = ExpectedAt(before,d)
NoZeroClose == ~(DidJob /\ ZeroCloseDates # {})
CheckZeroAmount == DidJob =>
  \A d \in ZeroInterestDates :
    LET ids == AtDate(saved.rows,AccrualIds(saved.rows,"A"),d)
    IN /\ AccrualAmount(saved,d) = 0
       /\ NetExpense(saved,ids) = 0 /\ NetPayable(saved,ids) = 0
NoZeroAmount == ~(DidJob /\ ZeroInterestDates # {})
CheckUnique == DidJob => \A d \in Days : Cardinality(ActualAt(saved,d)) <= 1
NoUnique == ~DidJob
CheckRecomputedDays == (DidJob /\ lastJob > 0) =>
  \A d \in RulePeriods : AccrualAmount(saved,d) = ExpectedAt(before,d)
NoRecomputedDays == ~(DidJob /\ lastJob > 0)
CheckAccrualTotal == (DidJob /\ commits = 2) =>
  SumAmounts(saved.rows,Live(saved.rows,AccrualIds(saved.rows,"A")))
    = ExpectedTotal(before,RulePeriods,evt.day)
NoAccrualTotal == ~(DidJob /\ commits = 2)
CheckLedgerTotal == (DidJob /\ commits = 2) =>
  LET ids == AccrualIds(saved.rows,"A")
      expected == ExpectedTotal(before,RulePeriods,evt.day)
  IN NetExpense(saved,ids) = expected /\ NetPayable(saved,ids) = -expected
NoLedgerTotal == ~(DidJob /\ commits = 2)
AdvanceCase == DidJob /\ profile = "advance" /\ commits > 0
CheckAdvanceTotal == AdvanceCase =>
  SumAmounts(saved.rows,Live(saved.rows,AccrualIds(saved.rows,"A"))) = ExpectedTotal(before,RulePeriods,evt.day)
NoAdvanceTotal == ~AdvanceCase
RoutineRerun == DidJob /\ jobs = 2 /\ lastJob = 0
CheckRerun == RoutineRerun => saved = before
NoRerun == ~RoutineRerun
============================================================================
