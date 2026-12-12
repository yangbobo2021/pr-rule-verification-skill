----------------------------- MODULE Model -----------------------------
EXTENDS Integers, Sequences, FiniteSets, TLC

VARIABLES scenario, db, jobs, owner, seeded
vars == <<scenario, db, jobs, owner, seeded>>

Kinds == {"dep", "wd", "fee", "charge", "waive", "int", "od", "tax"}
Debits == {"wd", "fee", "charge", "od", "tax"}
Posting == {"int", "od"}
Actors == 1..2
NoBalance == -999999
Day0 == 1
Abs(n) == IF n < 0 THEN -n ELSE n
Min(x,y) == IF x < y THEN x ELSE y
Max(x,y) == IF x > y THEN x ELSE y
Round(n, divisor) ==
    IF n < 0 THEN -((-n + divisor \div 2) \div divisor)
    ELSE (n + divisor \div 2) \div divisor

Row(id, kind, day, value, order) ==
    [id |-> id, kind |-> kind, day |-> day, amount |-> value,
     order |-> order, rev |-> FALSE, marker |-> FALSE, run |-> NoBalance,
     od |-> 0, target |-> 0]
Rows(seq) == {seq[i] : i \in 1..Len(seq)}
IDs(seq) == {r.id : r \in Rows(seq)}
Active(r) == ~r.rev /\ ~r.marker
ById(seq, id) == CHOOSE r \in Rows(seq) : r.id = id
Before(x,y) ==
    x.day < y.day \/ (x.day = y.day /\ (x.order < y.order \/ (x.order = y.order /\ x.id < y.id)))
Exclude(seq, ids) == SelectSeq(seq, LAMBDA r: r.id \notin ids)
Keep(seq, ids) == SelectSeq(seq, LAMBDA r: r.id \in ids)
RECURSIVE Sort(_)
Sort(seq) ==
    IF seq = <<>> THEN <<>>
    ELSE LET first == CHOOSE x \in Rows(seq) : \A y \in Rows(seq) : x = y \/ Before(x,y)
         IN <<first>> \o Sort(Exclude(seq,{first.id}))
FirstOrZero(seq) == IF Len(seq) = 0 THEN 0 ELSE Head(seq).id
LastOrZero(seq) == IF Len(seq) = 0 THEN 0 ELSE seq[Len(seq)].id
MarkReverse(seq, ids) == [i \in 1..Len(seq) |-> IF seq[i].id \in ids THEN [seq[i] EXCEPT !.rev = TRUE] ELSE seq[i]]
RECURSIVE SumKind(_, _), SumSeq(_)
SumKind(seq, k) ==
    IF seq = <<>> THEN 0 ELSE (IF Active(Head(seq)) /\ Head(seq).kind = k THEN Head(seq).amount ELSE 0)
                                   + SumKind(Tail(seq), k)
SumSeq(seq) == IF seq = <<>> THEN 0 ELSE Head(seq) + SumSeq(Tail(seq))
Totals(seq) == [k \in Kinds |-> SumKind(seq,k)]
Signed(r) ==
    IF ~Active(r) THEN 0
    ELSE IF r.kind \in {"dep", "int"} THEN r.amount
    ELSE IF r.kind \in Debits THEN -r.amount ELSE 0
Balance(t) == t["dep"] + t["int"] - t["wd"] - t["fee"] - t["charge"] - t["od"] - t["tax"]
Canonical(seq) == Balance(Totals(seq))
LatestPosting(seq, fallback) ==
    LET ps == SelectSeq(seq, LAMBDA r: Active(r) /\ r.kind \in Posting)
    IN IF Len(ps) = 0 THEN fallback ELSE ps[Len(ps)].day

Empty ==
    [rows |-> <<>>, gl |-> <<>>, ver |-> 0, pivot |-> 0, accrual |-> 0,
     balance |-> 0, sums |-> [k \in Kinds |-> 0], free |-> 0, waived |-> FALSE, calculated |-> 0]
Setting(grace, fee, tax, od, min, hold, blocked, rate, gl) ==
    [grace |-> grace, fee |-> fee, tax |-> tax, od |-> od, min |-> min,
     hold |-> hold, blocked |-> blocked, rate |-> rate, gl |-> gl]
Plain == Setting(0,"none",FALSE,0,0,0,FALSE,TRUE,TRUE)
Opt(s) ==
    CASE s = "graceGap" \/ s = "graceAnchor" -> [Plain EXCEPT !.grace = 1, !.tax = TRUE]
      [] s = "freeFee" -> [Plain EXCEPT !.fee = "free"]
      [] s \in {"ordinaryFee","reverseFee"} -> [Plain EXCEPT !.fee = "paid"]
      [] s \in {"tax","taxFresh"} -> [Plain EXCEPT !.tax = TRUE]
      [] s = "overdraft" \/ s = "overdraftLimit" -> [Plain EXCEPT !.od = 4000]
      [] s = "minimum" -> [Plain EXCEPT !.min = 4000]
      [] s = "held" -> [Plain EXCEPT !.hold = 4000]
      [] s = "blocked" -> [Plain EXCEPT !.blocked = TRUE]
      [] s \in {"emptyWindow", "batchEmptyWindow", "batchAccumulate", "batchRace", "batchNew"} -> [Plain EXCEPT !.gl = FALSE]
      [] s \in {"raceTwo", "raceReject", "raceWaive"} -> [Plain EXCEPT !.rate = FALSE]
      [] OTHER -> Plain

Op(kind, day, amount, today, target) ==
    [kind |-> kind, day |-> day, amount |-> amount, today |-> today, target |-> target]
None == Op("none",1,0,1,0)

\* The same accounting amount and the running balance deliberately use separate inputs.
RECURSIVE Rebuild(_, _)
Rebuild(seq, opening) ==
    IF Len(seq) = 0 THEN <<>>
    ELSE LET r == Head(seq)
             bal == opening + Signed(r)
             odPart == IF ~Active(r) THEN 0
                       ELSE IF Signed(r) > 0 /\ opening < 0 THEN Min(r.amount,-opening)
                       ELSE IF Signed(r) < 0 /\ opening < 0 THEN r.amount
                       ELSE Max(0,-bal)
             updated == [r EXCEPT !.run = IF Active(r) THEN bal ELSE 0, !.od = odPart]
         IN <<updated>> \o Rebuild(Tail(seq), bal)

\* Day 1 is January 29. The next calendar month boundaries are February 1, March 1 and April 1.
NextMonth(day) == IF day < 4 THEN 4 ELSE IF day < 32 THEN 32 ELSE 63
InterestRows(seq) == SelectSeq(seq, LAMBDA r: Active(r) /\ r.kind \notin Posting)
InterestClose(r, opening, bounded, option, dto) ==
    CASE r.kind = "dep" -> IF dto /\ ~bounded THEN r.run
                           ELSE IF bounded /\ ~dto THEN opening ELSE opening + r.amount
      [] r.kind \in {"wd","fee","charge"} ->
         IF dto /\ ((r.kind = "wd" /\ ~bounded) \/ (bounded /\ opening < 0 /\ option.od > 0)) THEN r.run
         ELSE IF opening > 0 \/ option.od > 0 THEN opening - r.amount ELSE r.run
      [] OTHER -> opening

RECURSIVE AccrueSpans(_, _, _, _, _, _, _, _, _)
AccrueSpans(seq, start, stop, today, opening, weighted, days, option, dto) ==
    IF seq = <<>> THEN
        IF days = 0 THEN [close |-> opening, weights |-> opening * (Min(stop,today) - start + 1),
                          days |-> Min(stop,today) - start + 1]
        ELSE [close |-> opening, weights |-> weighted, days |-> days]
    ELSE LET r == Head(seq)
             spanLast == IF Len(seq) = 1 THEN today ELSE seq[2].day - 1
             firstDay == Max(start,r.day)
             lastDay == Min(Min(stop,today),spanLast)
             hasSpan == Min(Min(stop,today),Max(r.day,spanLast)) >= firstDay
             bounded == spanLast > stop \/ r.day < start
             endBal == IF ~hasSpan \/ r.day < start THEN opening ELSE InterestClose(r,opening,bounded,option,dto)
             length == Max(0,lastDay - firstDay + 1)
         IN AccrueSpans(Tail(seq),start,stop,today,endBal,weighted+endBal*length,days+length,option,dto)

RECURSIVE Periods(_, _, _, _, _, _, _)
Periods(seq,start,today,opening,carry,option,dto) ==
    IF start > today \/ ~option.rate THEN <<>>
    ELSE LET post == NextMonth(start)
             p == AccrueSpans(seq,start,post-1,today,opening,0,0,option,dto)
             milli == IF p.weights >= 0 \/ option.od > 0 THEN p.weights + (carry * p.days) \div 1000 ELSE 0
             rest == Periods(seq,post,today,p.close,carry+milli,option,dto)
         IN <<[day |-> post, earned |-> Round(milli,1000)]>> \o rest

SetMax(xs) == CHOOSE x \in xs : \A y \in xs : y <= x

\* The JPA and JDBC readers load different sets and choose different anchors.
Window(d, mode, option) ==
    LET cutoff == IF d.pivot = 0 THEN 0 ELSE Max(1,d.pivot-option.grace)
        window == IF mode \in {"full","dtoFull"} \/ d.pivot = 0
                  THEN Sort(d.rows)
                  ELSE Sort(SelectSeq(d.rows,LAMBDA r: r.day >= IF mode = "dto" THEN d.pivot ELSE cutoff))
        exactDay == SelectSeq(d.rows,LAMBDA r: Active(r) /\ r.day = cutoff-1)
        previous == IF exactDay = <<>> THEN 0 ELSE SetMax(IDs(exactDay))
        dtoPosts == SelectSeq(window,LAMBDA r: Active(r) /\ r.kind \in Posting)
        dtoAnchor == FirstOrZero(dtoPosts)
        dtoRest == IF dtoAnchor = 0 THEN <<>>
                   ELSE SelectSeq(window,LAMBDA r: Before(ById(window,dtoAnchor),r))
        opening == CASE mode = "dto" /\ d.pivot > 0 /\ dtoAnchor # 0 -> ById(window,dtoAnchor).run
                     [] mode = "limited" /\ option.grace > 0 /\ previous # 0 -> ById(exactDay,previous).run
                     [] OTHER -> 0
        start == CASE mode = "dto" /\ d.pivot > 0 -> d.pivot
                   [] mode = "limited" /\ d.pivot > 0 /\ option.grace > 0 /\ Len(window) > 0 -> cutoff
                   [] OTHER -> Day0
    IN [rows |-> IF mode = "dto" /\ d.pivot > 0 THEN dtoRest ELSE window,
        raw |-> window, cutoff |-> cutoff, opening |-> opening,
        start |-> start, hasDtoAnchor |-> dtoAnchor # 0]

\* Entity recalculation overwrites selected cumulative fields. DTO recalculation increments three fields.
Summary(d, seq, mode, opening, accrual, today, incremental) ==
    LET sum == Totals(seq)
        updatedKinds == IF mode = "dto" THEN {"dep","wd"} ELSE {"dep","wd","int","od","tax"}
        dtoCumulative == {"int","od","tax"}
        sums == IF mode = "full" THEN sum
                ELSE IF mode = "dtoFull" THEN [sum EXCEPT !["charge"] = sum["waive"]]
                ELSE [k \in Kinds |->
                       CASE k \in updatedKinds -> sum[k]
                         [] mode = "dto" /\ k \in dtoCumulative -> d.sums[k] + sum[k]
                         [] OTHER -> incremental[k]]
        balance == IF mode \in {"full","dtoFull"} THEN Balance(sums)
                   ELSE opening + sum["dep"] + sum["int"] - sum["wd"] - sum["tax"] - sum["od"]
    IN [d EXCEPT !.balance = balance, !.sums = sums, !.pivot = LatestPosting(seq,d.pivot),
                 !.calculated = today, !.accrual = accrual]

TxnID(actor, off) == actor * 1000 + off
\* Use a logical timestamp so same-day order follows the actual acquisition and commit order.
WithCreationOrder(rows, before, priorVersion) ==
    [i \in 1..Len(rows) |-> IF rows[i].id \in IDs(before) THEN rows[i]
       ELSE [rows[i] EXCEPT !.order = priorVersion * 100000 + rows[i].id]]
NewRow(actor, off, kind, day, amount) == Row(TxnID(actor,off),kind,day,amount,TxnID(actor,off))

TaxRows(actor, p, opt, active) ==
    IF opt.tax /\ active /\ p.earned > 0 /\ Round(p.earned,5) > 0
    THEN <<NewRow(actor,p.day*3+101,"tax",p.day,Round(p.earned,5))>>
    ELSE <<>>

RECURSIVE Publish(_, _, _, _, _, _)
Publish(periods, seq, actor, today, opt, explicitMarker) ==
    IF periods = <<>> THEN seq
    ELSE LET p == Head(periods)
             oldp == FirstOrZero(SelectSeq(seq,LAMBDA r: Active(r) /\ r.kind \in Posting /\ r.day = p.day))
             oldt == FirstOrZero(SelectSeq(seq,LAMBDA r: Active(r) /\ r.kind = "tax" /\ r.day = p.day))
             kind == IF p.earned < 0 THEN "od" ELSE "int"
             corrected == IF oldp = 0 THEN FALSE ELSE
                ById(seq,oldp).amount # (IF ById(seq,oldp).kind = "int" THEN p.earned ELSE -p.earned)
             revs == IF corrected THEN {oldp} \cup (IF oldt = 0 THEN {} ELSE {oldt}) ELSE {}
             fresh == IF p.day > today \/ (oldp # 0 /\ ~corrected) THEN seq
                      ELSE MarkReverse(seq,revs)
                          \o <<NewRow(actor,p.day*3+100,kind,p.day,Abs(p.earned))>>
                          \o TaxRows(actor,p,opt,oldp=0 \/ oldt#0)
                          \o (IF explicitMarker /\ corrected
                              THEN <<[NewRow(actor,p.day*3+102,ById(seq,oldp).kind,p.day,ById(seq,oldp).amount)
                                      EXCEPT !.marker = TRUE, !.target = oldp]>>
                              ELSE <<>>)
         IN Publish(Tail(periods),fresh,actor,today,opt,explicitMarker)

Entry(id, undo, kind, amount) == [id |-> id, undo |-> undo, kind |-> kind, amount |-> amount]
Journalizable(r) == ~r.marker /\ r.kind # "waive" /\ r.amount > 0
RECURSIVE Entries(_, _, _)
Entries(seq, before, dto) ==
    IF seq = <<>> THEN <<>>
    ELSE LET r == Head(seq)
             new == r.id \notin IDs(before)
             flip == IF new THEN FALSE ELSE r.rev /\ ~ById(before,r.id).rev
             emit == Journalizable(r) /\ (new \/ (~dto /\ flip))
         IN (IF emit THEN <<Entry(r.id,r.rev,r.kind,r.amount)>> ELSE <<>>) \o Entries(Tail(seq),before,dto)

ReadBack(all, updated, extra) == Exclude(all,IDs(updated)) \o updated \o extra
TerminalBalance(seq, opening) == opening + SumSeq([i \in 1..Len(seq) |-> Signed(seq[i])])
Floor(opt) == opt.min - opt.od
HistoryAllowed(seq, opening, opt) ==
    LET rs == Rebuild(Sort(seq),opening)
        ending == TerminalBalance(rs,opening)
    IN /\ IF opt.od > 0 THEN ending >= Floor(opt)
          ELSE \A r \in Rows(rs) : (Active(r) /\ r.kind \in Debits) => r.run >= Floor(opt)
       /\ (opt.hold > 0 => ending >= opt.hold + (IF opt.min > 0 THEN Floor(opt) ELSE 0))

Result(status, d, w, penalty) == [status |-> status, state |-> d, window |-> w, feeDue |-> penalty]

Dto(mode) == mode \in {"dto","dtoFull"}
Limited(mode) == mode \in {"limited","dto"}

\* Build one local transaction result. The commit boundary is in Finish.
Execute(d, op, mode, opt, actor) ==
    LET w == Window(d,mode,opt)
        base == w.rows
        target == IF op.target \in IDs(d.rows) THEN ById(d.rows,op.target) ELSE Row(0,"dep",1,0,0)
        actionDay == IF op.kind = "reverse" THEN target.day ELSE op.day
        rejectedDate == Limited(mode) /\ op.kind \in {"dep","wd","reverse","post"} /\ actionDay < w.cutoff
        rejectedAction == (op.kind = "wd" /\ opt.blocked) \/ (op.kind = "waive" /\ d.waived)
                       \/ (op.kind = "reverse" /\ (target.id = 0 \/ ~Active(target)))
        feeDue == op.kind = "wd" /\ (opt.fee = "paid" \/ (opt.fee = "free" /\ d.free >= 1))
        fee == IF feeDue THEN <<NewRow(actor,1,"fee",actionDay,250)>> ELSE <<>>
        hiddenFee == IF feeDue /\ opt.fee = "free" /\ mode = "limited" THEN fee ELSE <<>>
        isSimple == op.kind \in {"dep","wd","waive","charge"}
        cash == IF isSimple THEN <<NewRow(actor,2,op.kind,actionDay,op.amount)>> ELSE <<>>
        changed == (IF op.kind = "reverse" THEN MarkReverse(base,{target.id}) ELSE base)
                    \o (IF hiddenFee = <<>> THEN fee ELSE <<>>) \o cash
        incr == [d.sums EXCEPT
                    !["fee"] = d.sums["fee"] + SumKind(fee,"fee") - SumKind(hiddenFee,"fee"),
                    !["charge"] = d.sums["charge"] + SumKind(cash,"charge")
                                     + SumKind(fee,"fee") - SumKind(hiddenFee,"fee"),
                    !["waive"] = SumKind(cash,"waive")]
        ordered == Rebuild(Sort(WithCreationOrder(changed,base,d.ver)),w.opening)
        openingPeriod == CASE mode = "dto" /\ d.pivot > 0 -> w.opening
                           [] mode = "limited" /\ w.start # Day0
                              /\ \E r \in Rows(changed) : Active(r) /\ r.day = w.start -> w.opening
                           [] OTHER -> 0
        periods == Periods(InterestRows(ordered),w.start,op.today,openingPeriod,0,opt,Dto(mode))
        earned == SumSeq([i \in 1..Len(periods) |-> periods[i].earned])
        repost == op.kind \in {"dep","wd","reverse","waive","charge"} /\ actionDay < d.pivot
        willPost == op.kind \in {"post","batch"} \/ repost
        amended == IF willPost THEN Publish(periods,changed,actor,op.today,opt,op.kind="reverse") ELSE changed
        recalced == Rebuild(Sort(WithCreationOrder(amended,base,d.ver)),w.opening)
        finalLocal == IF Dto(mode) THEN SelectSeq(recalced,LAMBDA r: r.id \in IDs(base) \/ r.amount # 0)
                      ELSE recalced
        periodSummary == IF opt.rate THEN earned ELSE d.accrual
        summarized == Summary(d,amended,mode,w.opening,periodSummary,op.today,incr)
        twiceDto == IF mode = "dto" /\ willPost
                    THEN [summarized EXCEPT
                         !.sums["int"] = @ + SumKind(changed,"int"),
                         !.sums["od"] = @ + SumKind(changed,"od"),
                         !.sums["tax"] = @ + SumKind(changed,"tax")]
                    ELSE summarized
        invalidFunds == CASE op.kind = "wd" -> ~HistoryAllowed(finalLocal,w.opening,opt)
                          [] op.kind = "waive" ->
                             (IF opt.od > 0 THEN TerminalBalance(finalLocal,w.opening) < Floor(opt)
                              ELSE ~(\A r \in Rows(finalLocal) :
                                  (Active(r) /\ r.kind \in Debits) => r.run >= Floor(opt)))
                          [] op.kind = "reverse" ->
                             (opt.od = 0 /\ twiceDto.balance < Floor(opt))
                               \/ (opt.hold > 0 /\ twiceDto.balance < opt.hold + IF opt.min > 0 THEN Floor(opt) ELSE 0)
                          [] OTHER -> FALSE
        newRows == IDs(finalLocal) \ IDs(base)
        batchEmpty == Dto(mode) /\ (Len(w.raw) = 0 \/ Cardinality(newRows) = 0
                            \/ (d.pivot > 0 /\ d.pivot >= op.today))
        failedGl == mode = "dto" /\ opt.gl /\ Cardinality(newRows) > 0
        status == CASE rejectedDate -> "date"
                    [] rejectedAction -> "guard"
                    [] invalidFunds -> "funds"
                    [] batchEmpty -> "skipped"
                    [] failedGl -> "glRollback"
                    [] OTHER -> "ok"
        marker == IF op.kind = "reverse" /\ target.id # 0
                  THEN <<[NewRow(actor,3,target.kind,target.day,target.amount)
                           EXCEPT !.marker = TRUE, !.target = target.id, !.run = 0]>>
                  ELSE <<>>
    IN Result(status,
        IF status # "ok" THEN d ELSE
        [twiceDto EXCEPT
          !.rows = ReadBack(d.rows,finalLocal,WithCreationOrder(hiddenFee \o marker,base,d.ver)),
          !.gl = d.gl \o (IF opt.gl THEN Entries(finalLocal,base,Dto(mode)) ELSE <<>>),
          !.ver = d.ver + 1,
          !.free = d.free + IF op.kind = "wd" /\ opt.fee="free" /\ d.free<1 THEN 1 ELSE 0,
          !.waived = IF op.kind = "waive" THEN TRUE
                     ELSE IF op.kind = "reverse" /\ target.kind = "waive" THEN FALSE ELSE d.waived],
        w, feeDue)

\* Historical fixtures run through the normal full-history transitions.
ExecSeed(d,op,opt,id) == Execute(d,op,"full",opt,id).state
Seed(s) ==
    LET opt == Opt(s)
        fundingDay == IF s = "graceAnchor" THEN 2 ELSE 1
        regular == ExecSeed(Empty,Op("dep",fundingDay,10000,fundingDay,0),opt,1)
        odFunded == ExecSeed(regular,Op("wd",1,12500,1,0),opt,2)
        feeFunded == ExecSeed(regular,Op("wd",2,500,2,0),opt,2)
        plainExtras == ExecSeed(regular,Op("charge",4,100,4,0),opt,3)
        taxable == ExecSeed(plainExtras,Op("post",4,0,4,0),opt,4)
        silentFunded == ExecSeed(regular,Op("waive",4,400,4,0),opt,3)
        silent == ExecSeed(silentFunded,Op("post",4,0,4,0),opt,4)
        batchPrev == ExecSeed(silentFunded,Op("post",4,0,4,0),opt,4)
    IN CASE s = "new" -> Empty
         [] s \in {"noPivot","minimum","held","blocked","raceTwo","raceReject","raceWaive","batchNew","batchRace","batchGL","overdraftLimit"} -> regular
         [] s \in {"ordinaryFee","freeFee","reverse","reverseFee","waive"} -> feeFunded
         [] s \in {"tax","graceGap","graceAnchor"} -> taxable
         [] s = "overdraft" -> odFunded
         [] s = "taxFresh" -> silentFunded
         [] s \in {"emptyWindow","batchEmptyWindow"} -> [regular EXCEPT !.pivot = 6, !.calculated = 6, !.ver = @ + 1]
         [] s = "batchAccumulate" -> batchPrev
         [] OTHER -> silent

Scenarios == {"new","noPivot","after","at","silent","emptyWindow","graceGap","graceAnchor","tooOld",
              "ordinaryFee","freeFee","waive","reverse","reverseFee","tax","taxFresh","overdraft","overdraftLimit",
              "minimum","held","blocked","raceTwo","raceReject","raceWaive","batchNew","batchRace","batchGL","batchAccumulate","batchEmptyWindow"}
Second(s) == s \in {"waive","reverse","freeFee","raceTwo","raceReject","raceWaive","batchRace"}
Parallel(s) == s \in {"raceTwo","raceReject","raceWaive","batchRace"}
Options(s,i) ==
    IF i = 2 THEN
        CASE s = "waive" -> {Op("calc",5,0,5,0)}
          [] s = "reverse" -> {Op("reverse",5,0,5,10002)}
          [] s = "freeFee" -> {Op("calc",5,0,5,0)}
          [] s = "raceTwo" -> {Op("wd",5,4000,5,0),Op("dep",5,1000,5,0)}
          [] s = "raceReject" -> {Op("wd",5,7000,5,0)}
          [] s = "raceWaive" -> {Op("dep",5,2000,5,0)}
          [] OTHER -> {Op("dep",30,5000,32,0)}
    ELSE
        CASE s = "new" -> {Op("dep",1,3500,1,0),Op("calc",1,0,1,0)}
          [] s = "noPivot" -> {Op("calc",2,0,2,0),Op("wd",2,2000,2,0)}
          [] s = "after" -> {Op("dep",5,1200,5,0),Op("wd",5,1200,5,0)}
          [] s = "at" -> {Op("dep",4,1000,5,0)}
          [] s = "silent" -> {Op("calc",5,0,5,0)}
          [] s = "emptyWindow" -> {Op("calc",7,0,7,0)}
          [] s = "batchEmptyWindow" -> {Op("batch",32,0,32,0)}
          [] s \in {"graceGap","graceAnchor"} -> {Op("dep",3,3000,5,0),Op("wd",3,1000,5,0)}
          [] s = "tooOld" -> {Op("dep",3,1500,5,0)}
          [] s \in {"ordinaryFee","freeFee","reverse"} -> {Op("wd",4,1500,4,0)}
          [] s \in {"waive","raceWaive"} -> {Op("waive",5,400,5,0)}
          [] s = "reverseFee" -> {Op("reverse",4,0,4,2001)}
          [] s = "taxFresh" -> {Op("post",4,0,4,0)}
          [] s = "tax" -> {Op("post",32,0,32,0),Op("calc",6,0,6,0)}
          [] s = "overdraft" -> {Op("post",4,0,4,0)}
          [] s \in {"overdraftLimit","minimum","held","blocked"} ->
                {Op("wd",5,5000,5,0),Op("wd",5,8000,5,0),Op("wd",5,15000,5,0)}
          [] s = "raceTwo" -> {Op("wd",5,4000,5,0)}
          [] s = "raceReject" -> {Op("wd",5,7000,5,0)}
          [] s = "batchAccumulate" -> {Op("batch",32,0,32,0)}
          [] OTHER -> {Op("batch",4,0,4,0),Op("batch",32,0,32,0)}

JobEmpty ==
    [phase |-> "new", task |-> None, snap |-> Empty, read |-> Empty, outcome |-> "none",
     full |-> Empty, fullOutcome |-> "none", prior |-> Empty, result |-> Empty,
     trigger |-> FALSE, feeDue |-> FALSE, mode |-> "limited"]

Init ==
    /\ scenario \in Scenarios
    /\ db = Empty
    /\ jobs = [i \in Actors |-> JobEmpty]
    /\ owner = 0
    /\ seeded = FALSE

Prepare ==
    /\ ~seeded
    /\ db' = Seed(scenario)
    /\ seeded' = TRUE
    /\ UNCHANGED <<scenario,jobs,owner>>

Finished(i) == jobs[i].phase = "done"
Mode(op) == IF op.kind = "batch" THEN "dto" ELSE "limited"

\* Charge navigation or the scheduled query can capture the account before history is locked.
Begin(i,op) ==
    /\ seeded
    /\ jobs[i].phase = "new"
    /\ i = 1 \/ (Second(scenario) /\ (Parallel(scenario) \/ Finished(1)))
    /\ op \in Options(scenario,i)
    /\ jobs' = [jobs EXCEPT ![i].phase = "begun", ![i].task = op,
                             ![i].snap = IF op.kind \in {"waive","batch"} THEN db ELSE Empty,
                             ![i].mode = Mode(op)]
    /\ UNCHANGED <<scenario,db,owner,seeded>>

Load(i) ==
    LET task == jobs[i].task
        locksRowsOrAccount == task.kind # "batch"
        view == IF task.kind = "batch" THEN jobs[i].snap
                ELSE IF task.kind = "waive" THEN [jobs[i].snap EXCEPT !.rows = db.rows, !.gl = db.gl]
                ELSE db
    IN /\ jobs[i].phase = "begun"
       /\ ~locksRowsOrAccount \/ owner = 0
       /\ jobs' = [jobs EXCEPT ![i].phase = "loaded", ![i].read = view,
                    ![i].trigger = \E j \in Actors \ {i} : jobs[j].phase \in {"begun","loaded"}]
       /\ owner' = IF locksRowsOrAccount THEN i ELSE owner
       /\ UNCHANGED <<scenario,db,seeded>>

Finish(i) ==
    LET j == jobs[i]
        opt == Opt(scenario)
        localResult == Execute(j.read,j.task,j.mode,opt,9+i)
        fullMode == IF j.mode = "dto" THEN "dtoFull" ELSE "full"
        fullResult == Execute(db,j.task,fullMode,opt,9+i)
        stale == j.read.ver # db.ver
        status == IF stale /\ localResult.status = "ok" THEN "version" ELSE localResult.status
        nextDb == IF status = "ok" THEN localResult.state ELSE db
    IN /\ j.phase = "loaded"
       /\ owner \in {0,i}
       /\ db' = nextDb
       /\ jobs' = [jobs EXCEPT ![i].phase = "done", ![i].outcome = status,
                    ![i].prior = db, ![i].result = nextDb, ![i].full = fullResult.state,
                    ![i].fullOutcome = fullResult.status, ![i].feeDue = localResult.feeDue]
       /\ owner' = 0
       /\ UNCHANGED <<scenario,seeded>>

Done == Finished(1) /\ (~Second(scenario) \/ Finished(2))
Next ==
    Prepare
    \/ \E i \in Actors : Load(i) \/ Finish(i) \/ (\E op \in Options(scenario,i) : \* Charge navigation or the scheduled query can capture the account before history is locked.
Begin(i,op))
    \/ (Done /\ UNCHANGED vars)

Outcomes == {"none","ok","date","guard","funds","skipped","glRollback","version"}
RowType ==
    [id: Nat, kind: Kinds, day: 1..63, amount: Nat, order: Nat, rev: BOOLEAN,
     marker: BOOLEAN, run: Int, od: Nat, target: Nat]
LedgerType == [id: Nat, undo: BOOLEAN, kind: Kinds, amount: Nat]
StateType(d) ==
    /\ d.ver \in 0..12
    /\ d.pivot \in 0..63
    /\ d.calculated \in 0..63
    /\ d.accrual \in Int
    /\ d.balance \in Int
    /\ DOMAIN d.sums = Kinds
    /\ \A k \in Kinds : d.sums[k] \in Nat
    /\ d.free \in 0..1
    /\ d.waived \in BOOLEAN
    /\ Len(d.rows) <= 20
    /\ Rows(d.rows) \subseteq RowType
    /\ Len(d.rows) = Cardinality(IDs(d.rows))
    /\ Len(d.gl) <= 24
    /\ Rows(d.gl) \subseteq LedgerType

TypeOK ==
    /\ scenario \in Scenarios
    /\ seeded \in BOOLEAN
    /\ owner \in Actors \cup {0}
    /\ owner # 0 => jobs[owner].phase = "loaded"
    /\ StateType(db)
    /\ DOMAIN jobs = Actors
    /\ \A i \in Actors :
         /\ jobs[i].phase \in {"new","begun","loaded","done"}
         /\ jobs[i].task \in Options(scenario,i) \cup {None}
         /\ jobs[i].outcome \in Outcomes
         /\ jobs[i].fullOutcome \in Outcomes
         /\ jobs[i].trigger \in BOOLEAN
         /\ jobs[i].feeDue \in BOOLEAN
         /\ jobs[i].mode \in {"limited","dto"}
         /\ StateType(jobs[i].snap)
         /\ StateType(jobs[i].read)
         /\ StateType(jobs[i].prior)
         /\ StateType(jobs[i].result)
         /\ StateType(jobs[i].full)

J == jobs[1]
One(s) == scenario = s /\ Finished(1)
Cases(ss) == scenario \in ss /\ Finished(1)
SameStatus(j) == j.outcome = j.fullOutcome
SameFunds(j,opt) ==
    /\ j.result.balance = j.full.balance
    /\ j.result.balance-opt.hold = j.full.balance-opt.hold
    /\ j.result.sums = j.full.sums
\* Independent ledger expectations use all persisted rows, including rows outside the last query.
VerifiedRunning(d) ==
    \A r \in Rows(d.rows) :
        IF Active(r)
        THEN r.run = SumSeq([i \in 1..Len(d.rows) |->
                   IF d.rows[i].id = r.id \/ Before(d.rows[i],r) THEN Signed(d.rows[i]) ELSE 0])
        ELSE r.run = 0
CountGL(d, id, undo) == Cardinality({i \in 1..Len(d.gl) : d.gl[i].id = id /\ d.gl[i].undo = undo})
VerifiedGL(d) ==
    /\ \A r \in Rows(d.rows) :
          /\ CountGL(d,r.id,FALSE) = IF Journalizable(r) THEN 1 ELSE 0
          /\ CountGL(d,r.id,TRUE) = IF Journalizable(r) /\ r.rev THEN 1 ELSE 0
    /\ \A e \in Rows(d.gl) :
         /\ e.id \in IDs(d.rows)
         /\ e.amount = ById(d.rows,e.id).amount
         /\ e.kind = ById(d.rows,e.id).kind

GNew == One("new") /\ J.read.rows = <<>> /\ J.read.pivot = 0
NewAccount == GNew => SameStatus(J) /\ SameFunds(J,Opt(scenario)) /\ J.result.accrual = J.full.accrual
NewUnreached == ~GNew
GNoPivot == One("noPivot") /\ J.read.pivot = 0 /\ Len(J.read.rows) > 0
NoPivotAccount == GNoPivot => SameStatus(J) /\ SameFunds(J,Opt(scenario)) /\ J.result.accrual = J.full.accrual
NoPivotUnreached == ~GNoPivot

GCut == Cases({"after","at"}) /\ J.read.pivot > 0 /\ J.task.day >= J.read.pivot
CutBalance == GCut => SameStatus(J) /\ SameFunds(J,Opt(scenario))
CutUnreached == ~GCut
GCutRows == GCut /\ J.task.kind = "dep"
CutRunning == GCutRows => J.outcome = "ok" /\ VerifiedRunning(J.result)
CutRunningUnreached == ~GCutRows

GSilent == One("silent") /\ J.read.pivot > 0 /\ SumKind(J.read.rows,"dep") > 0
SilentInterest == GSilent => SameStatus(J) /\ SameFunds(J,Opt(scenario)) /\ J.result.accrual = J.full.accrual
SilentUnreached == ~GSilent
GEmptyWindow == One("emptyWindow") /\ Window(J.read,"limited",Opt(scenario)).rows = <<>>
EmptyWindow == GEmptyWindow => SameStatus(J) /\ SameFunds(J,Opt(scenario)) /\ J.result.accrual = J.full.accrual
EmptyWindowUnreached == ~GEmptyWindow
GGrace == Cases({"graceAnchor","graceGap"}) /\ J.task.day = J.read.pivot - Opt(scenario).grace
GraceInterest == GGrace => SameStatus(J) /\ SameFunds(J,Opt(scenario))
        /\ J.result.accrual = J.full.accrual /\ Rows(J.result.gl) = Rows(J.full.gl)
        /\ VerifiedRunning(J.result)
GraceUnreached == ~GGrace
GExactAnchor == One("graceAnchor") /\ Window(J.read,"limited",Opt(scenario)).opening > 0
ExactAnchor == GExactAnchor => SameStatus(J) /\ SameFunds(J,Opt(scenario)) /\ J.result.accrual = J.full.accrual
ExactAnchorUnreached == ~GExactAnchor
GTooOld == One("tooOld") /\ J.task.day < J.read.pivot
TooOld == GTooOld => J.outcome = "date" /\ J.result = J.prior
TooOldUnreached == ~GTooOld

GRegularFee == One("ordinaryFee") /\ J.feeDue
RegularFee == GRegularFee => SameStatus(J) /\ SameFunds(J,Opt(scenario)) /\ VerifiedGL(J.result)
RegularFeeUnreached == ~GRegularFee
GFree == One("freeFee") /\ J.read.free = 1
ExhaustedFreeFee == GFree =>
    /\ SameStatus(J)
    /\ J.result.sums["fee"] = J.read.sums["fee"] + 250
    /\ J.result.balance = J.prior.balance - J.task.amount - 250
    /\ VerifiedGL(J.result)
ExhaustedFreeFeeUnreached == ~GFree
GFeeFollow == One("freeFee") /\ Finished(2) /\ J.feeDue
FeeFollowup == GFeeFollow => db.balance = Canonical(db.rows) /\ db.sums["fee"] = SumKind(db.rows,"fee") /\ VerifiedGL(db)
FeeFollowupUnreached == ~GFeeFollow

GWaive == One("waive")
WaiveNow == GWaive => J.outcome = "ok" /\ J.result.waived
          /\ J.result.sums["waive"] = J.task.amount /\ J.result.balance = J.prior.balance /\ VerifiedGL(J.result)
WaiveUnreached == ~GWaive
GWaiveFollow == GWaive /\ Finished(2)
WaiveFollowup == GWaiveFollow => db.waived /\ db.sums["waive"] = SumKind(db.rows,"waive")
WaiveFollowupUnreached == ~GWaiveFollow
GReverse == One("reverse") /\ Finished(2) /\ J.outcome = "ok"
ReverseOnce == GReverse =>
    /\ jobs[2].outcome = "ok"
    /\ db.balance = Canonical(db.rows)
    /\ ById(db.rows,jobs[2].task.target).rev
    /\ Cardinality({r \in Rows(db.rows) : r.marker /\ r.target = jobs[2].task.target}) = 1
    /\ VerifiedGL(db)
ReverseUnreached == ~GReverse
GTax == One("tax") /\ J.task.kind = "post" /\ SumKind(J.prior.rows,"tax") > 0
TaxInterest == GTax => SameStatus(J) /\ SameFunds(J,Opt(scenario))
        /\ J.result.accrual = J.full.accrual /\ Rows(J.result.gl) = Rows(J.full.gl)
TaxInterestUnreached == ~GTax
GOverdraft == One("overdraft") /\ Canonical(J.prior.rows) < 0
OverdraftInterest == GOverdraft => SameStatus(J) /\ J.result.sums["od"] = J.full.sums["od"]
      /\ J.result.sums["od"] > 0 /\ J.result.balance = J.full.balance /\ VerifiedGL(J.result)
OverdraftInterestUnreached == ~GOverdraft
GConstraint(s) == One(s) /\ J.task.kind = "wd"
Constraint(s) ==
    LET product == Opt(s)
        fundsLeft == Canonical(J.prior.rows) - J.task.amount
        expected == IF product.blocked THEN "guard"
                    ELSE IF (fundsLeft < Max(Floor(product), product.hold + product.min) /\ product.hold > 0)
                         \/ (fundsLeft < Floor(product)) THEN "funds" ELSE "ok"
    IN GConstraint(s) => J.outcome = expected /\ SameStatus(J)
           /\ (IF J.outcome = "ok" THEN J.result.balance = fundsLeft ELSE J.result = J.prior)
OverdraftLimit == Constraint("overdraftLimit")
OverdraftLimitUnreached == ~GConstraint("overdraftLimit")
MinimumBalance == Constraint("minimum")
MinimumUnreached == ~GConstraint("minimum")
HeldBalance == Constraint("held")
HeldUnreached == ~GConstraint("held")
BlockedWithdrawal == Constraint("blocked")
BlockedUnreached == ~GConstraint("blocked")

GConcurrent(s) == scenario = s /\ Done /\ (jobs[1].trigger \/ jobs[2].trigger)
CommittedAmount(i) ==
    LET j == jobs[i] IN IF j.outcome # "ok" THEN 0
                        ELSE IF j.task.kind = "dep" THEN j.task.amount ELSE -j.task.amount
RaceBoth == GConcurrent("raceTwo") =>
    /\ \A i \in Actors : jobs[i].outcome = "ok"
    /\ db.balance = Canonical(Seed(scenario).rows) + SumSeq(<<CommittedAmount(1),CommittedAmount(2)>>)
    /\ VerifiedRunning(db) /\ VerifiedGL(db)
RaceBothUnreached == ~GConcurrent("raceTwo")
RaceFunds == GConcurrent("raceReject") =>
    /\ Cardinality({i \in Actors : jobs[i].outcome = "ok"}) = 1
    /\ Cardinality({i \in Actors : jobs[i].outcome = "funds"}) = 1
    /\ db.balance = Canonical(Seed(scenario).rows) + SumSeq(<<CommittedAmount(1),CommittedAmount(2)>>)
    /\ VerifiedGL(db)
RaceFundsUnreached == ~GConcurrent("raceReject")
GBatchRace == GConcurrent("batchRace") /\ J.read.ver < J.prior.ver
BatchVersion == GBatchRace => J.outcome \in {"version","skipped"} /\ J.result = J.prior
BatchVersionUnreached == ~GBatchRace
GBatchNew == One("batchNew") /\ J.read.pivot = 0 /\ Len(J.read.rows) > 0
BatchNew == GBatchNew => SameStatus(J) /\ SameFunds(J,Opt(scenario)) /\ J.result.accrual = J.full.accrual
BatchNewUnreached == ~GBatchNew
GBatchGL == One("batchGL") /\ J.task.day >= 4 /\ Opt(scenario).gl
BatchJournal == GBatchGL => SameStatus(J) /\ VerifiedGL(J.result) /\ Rows(J.result.gl) = Rows(J.full.gl)
BatchJournalUnreached == ~GBatchGL
GBatchAccum == One("batchAccumulate") /\ SumKind(J.read.rows,"int") > 0
BatchCumulative == GBatchAccum => SameStatus(J) /\ SameFunds(J,Opt(scenario)) /\ J.result.accrual = J.full.accrual
BatchCumulativeUnreached == ~GBatchAccum

GReverseFee == One("reverseFee") /\ J.task.target \in IDs(J.prior.rows)
ReverseFee == GReverseFee =>
    /\ J.outcome = "ok" /\ J.result.balance = Canonical(J.result.rows)
    /\ J.result.sums["fee"] = SumKind(J.result.rows,"fee")
    /\ VerifiedGL(J.result)
ReverseFeeUnreached == ~GReverseFee

GNewTax == One("taxFresh") /\ J.task.day = 4 /\ Opt(scenario).tax
NewTax == GNewTax =>
    /\ J.outcome = "ok" /\ J.fullOutcome = "ok"
    /\ J.result.balance = J.full.balance
    /\ J.result.sums["int"] = J.full.sums["int"]
    /\ J.result.sums["tax"] > 0
    /\ J.result.sums["tax"] = J.full.sums["tax"]
    /\ VerifiedGL(J.result)
NewTaxUnreached == ~GNewTax

GWaiveRace == GConcurrent("raceWaive") /\ J.read.ver < J.prior.ver
WaiveVersion == GWaiveRace =>
    /\ J.outcome = "version" /\ J.result = J.prior
    /\ jobs[2].outcome = "ok"
    /\ db.balance = Canonical(Seed(scenario).rows) + jobs[2].task.amount
    /\ VerifiedGL(db)
WaiveVersionUnreached == ~GWaiveRace

GBatchEmpty == One("batchEmptyWindow") /\ Window(J.read,"dto",Opt(scenario)).raw = <<>>
BatchEmptyWindow == GBatchEmpty => SameStatus(J) /\ SameFunds(J,Opt(scenario))
        /\ J.result.accrual = J.full.accrual
BatchEmptyUnreached == ~GBatchEmpty

=============================================================================
