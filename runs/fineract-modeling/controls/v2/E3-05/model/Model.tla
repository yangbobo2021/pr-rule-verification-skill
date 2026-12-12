----------------------------- MODULE Model -----------------------------
EXTENDS Integers, Sequences, FiniteSets, TLC

VARIABLES name, phase, full, cut, first, readFull, readCut, report
vars == <<name, phase, full, cut, first, readFull, readCut, report>>
Business == 7
Kinds == {"dep", "wd", "int", "odint", "tax", "wfee", "fee", "penalty", "annual", "waive", "waivePenalty"}
Credits == {"dep", "int"}
Debits == {"wd", "odint", "tax", "wfee", "fee", "penalty", "annual"}
FeeKinds == {"wfee", "fee", "penalty", "annual"}
PostingKinds == {"int", "odint"}
Max(a,b) == IF a >= b THEN a ELSE b
Min(a,b) == IF a <= b THEN a ELSE b
Abs(a) == Max(a, -a)
MoneyRound(a, divisor) == IF a >= 0 THEN (a + divisor \div 2) \div divisor ELSE -((-a + divisor \div 2) \div divisor)
Tx(i, d, k, a) == [id |-> i, day |-> d, created |-> i, submitted |-> i, kind |-> k, amt |-> a,
                    revoked |-> FALSE, voucher |-> FALSE, run |-> 0, od |-> 0,
                    parent |-> 0, link |-> IF k \in FeeKinds \cup {"waive", "waivePenalty"} THEN 1 ELSE 0,
                    taxParts |-> IF k = "tax" THEN a ELSE 0]
Dead(t) == [t EXCEPT !.revoked = TRUE]
Voucher(t,i) == [t EXCEPT !.id = i, !.created = i, !.submitted = i, !.revoked = FALSE, !.voucher = TRUE, !.parent = t.id, !.run = 0, !.od = 0]
Live(t) == ~t.revoked /\ ~t.voucher
Before(t,u) == (t.day < u.day) \/ (t.day = u.day /\
                  (t.created < u.created \/ (t.created = u.created /\ t.id < u.id)))
DtoOrder(t,u) == (t.day < u.day) \/ (t.day = u.day /\
                  (t.submitted < u.submitted \/ (t.submitted = u.submitted /\ t.id < u.id)))
RECURSIVE DtoSorted(_)
DtoSorted(set) ==
    IF set = {} THEN <<>> ELSE
    LET t == CHOOSE t \in set : \A u \in set : ~DtoOrder(u,t)
    IN <<t>> \o DtoSorted(set \ {t})
Rows(seq) == {seq[i] : i \in DOMAIN seq}
Ids(seq) == {t.id : t \in Rows(seq)}
RECURSIVE Sorted(_)
Sorted(set) ==
    IF set = {} THEN <<>> ELSE
    LET t == CHOOSE t \in set : \A u \in set : ~Before(u,t)
    IN <<t>> \o Sorted(set \ {t})
RECURSIVE Sum(_)
Sum(seq) == IF Len(seq) = 0 THEN 0 ELSE Head(seq) + Sum(Tail(seq))
Total(seq,k) == Sum(LET f == SelectSeq(seq,LAMBDA t: Live(t) /\ t.kind = k)
                    IN [i \in DOMAIN f |-> f[i].amt])
Delta(t) == IF ~Live(t) THEN 0 ELSE
            CASE t.kind \in Credits -> t.amt [] t.kind \in Debits -> -t.amt [] OTHER -> 0
LedgerSum(seq) == Sum([i \in DOMAIN seq |-> Delta(seq[i])])
OverdraftPart(t,b) ==
    IF ~Live(t) THEN 0
    ELSE IF t.kind \in Credits /\ b < 0 THEN Min(t.amt,-b)
    ELSE IF t.kind \in Debits /\ b < 0 THEN t.amt
    ELSE Max(0,-(b + Delta(t)))
RECURSIVE Replay(_,_)
Replay(seq,b) ==
    IF Len(seq) = 0 THEN <<>> ELSE
    LET t == Head(seq)
        b2 == b + Delta(t)
        od == OverdraftPart(t,b)
        revised == IF ~Live(t) THEN [t EXCEPT !.run = 0, !.od = 0]
                   ELSE [t EXCEPT !.run = b2, !.od = od]
    IN <<revised>> \o Replay(Tail(seq),b2)
Run(seq,b) == Replay(Sorted(Rows(seq)),b)
Find(seq,i) == CHOOSE t \in Rows(seq) : t.id = i
Effects(seq, rev) ==
    {<<t.id, rev, t.kind, t.amt>> : t \in {u \in Rows(seq) :
        ~u.voucher /\ u.amt # 0 /\ u.kind \in Credits \cup Debits}}
Journal(before, after) ==
    Effects(SelectSeq(after,LAMBDA t: t.id \notin Ids(before) /\ Live(t)), FALSE)
      \cup Effects(SelectSeq(after,LAMBDA t: t.id \in Ids(before) /\ t.revoked
                                          /\ ~Find(before,t.id).revoked), TRUE)
Amounts(seq) ==
    [dep |-> Total(seq,"dep"), wd |-> Total(seq,"wd"), ip |-> Total(seq,"int"), oi |-> Total(seq,"odint"),
     tax |-> Total(seq,"tax"), wf |-> Total(seq,"wfee"), fee |-> Total(seq,"fee"),
     pen |-> Total(seq,"penalty"), annual |-> Total(seq,"annual"), earned |-> 0, bal |-> LedgerSum(seq)]
Latest(seq, prior) ==
    LET ip == SelectSeq(seq, LAMBDA t: Live(t) /\ t.kind \in PostingKinds)
    IN IF Len(ip) = 0 THEN prior ELSE ip[Len(ip)].day

Op(kind,day,amount,id) == [kind |-> kind, day |-> day, amt |-> amount, id |-> id]
C(k,d,a) == Op(k,d,a,10)
Baseline == [tx |-> <<>>, p |-> 0, grace |-> FALSE, rate |-> FALSE, tax |-> FALSE,
             fee |-> "off", count |-> 0, match |-> TRUE, due |-> 7, minimum |-> 0,
             hold |-> 0, lien |-> 0, limit |-> 0, block |-> FALSE, waived |-> FALSE,
             book |-> TRUE, split |-> FALSE, vouchers |-> FALSE, ref |-> 0,
             peer |-> "none", concurrent |-> 0, op |-> C("calc",7,0)]
Savings == Tx(1,2,"dep",1000)
Posted == Tx(2,5,"int",30)
Taxes == Tx(3,5,"tax",8)
Cash == Tx(1,2,"dep",100)
CreditAt5 == Tx(4,5,"dep",20)
OldFlip == Dead(Tx(4,3,"dep",100))
FlipSlip == Voucher(OldFlip,5)
JPA == [Baseline EXCEPT !.tx = <<Savings,Posted>>, !.p = 5]
Relaxed == [JPA EXCEPT !.grace = TRUE]
Rate == [Relaxed EXCEPT !.rate = TRUE]
JDBC == [JPA EXCEPT !.rate = TRUE, !.book = FALSE, !.op = C("job",7,0)]
Fee == [Baseline EXCEPT !.tx = <<Cash>>, !.fee = "fixed", !.op = C("wd",7,10)]
Hold == [Baseline EXCEPT !.tx = <<Tx(1,2,"dep",20)>>, !.minimum = 5, !.hold = 4,
                            !.op = C("wd",7,11)]
OD == [Baseline EXCEPT !.tx = <<Tx(1,2,"dep",5)>>, !.limit = 10, !.op = C("wd",7,15)]
Pair == [Baseline EXCEPT !.tx = <<Cash>>, !.op = C("wd",7,60), !.concurrent = 30]
Cases ==
    [new |-> [Baseline EXCEPT !.op = C("dep",7,100)],
     unposted |-> [Baseline EXCEPT !.tx = <<Cash>>, !.op = C("dep",7,20)],
     strictDeposit |-> [JPA EXCEPT !.op = C("dep",7,10)],
     strictWithdraw |-> [JPA EXCEPT !.op = C("wd",7,50)],
     graceExact |-> [Relaxed EXCEPT !.op = C("dep",7,10)],
     carryIdOrder |-> [Relaxed EXCEPT !.tx = <<[Tx(2,2,"dep",600) EXCEPT !.created = 1],
                                        [Tx(1,2,"dep",400) EXCEPT !.created = 2],Tx(3,5,"int",30)>>,
                                    !.op = C("dep",7,10)],
     graceGap |-> [Relaxed EXCEPT !.tx = <<[Savings EXCEPT !.day = 1], Posted>>, !.op = C("dep",7,10)],
     edgeDate |-> [Relaxed EXCEPT !.op = C("dep",3,10)],
     beforeEdgeDate |-> [Relaxed EXCEPT !.op = C("dep",2,10)],
     pivotDate |-> [Rate EXCEPT !.op = C("dep",5,200)],
     justNoWindows |-> [Rate EXCEPT !.tx = <<Savings>>, !.p = 6],
     stalePosted |-> [Rate EXCEPT !.tx = <<Savings,Posted>>, !.p = 6],
     justInterest |-> Rate,
     activeD |-> [Rate EXCEPT !.tx = <<Savings,Tx(3,3,"dep",100),Tx(2,5,"int",32)>>],
     deadD |-> [Rate EXCEPT !.tx = <<Savings,OldFlip,FlipSlip,Posted>>],
     historicTotals |-> [Relaxed EXCEPT !.tx = <<Tx(1,1,"dep",1000), Tx(2,2,"int",25),
                                                Tx(3,2,"tax",6), Tx(4,2,"fee",25), Tx(6,5,"int",30)>>],
     stablePost |-> [Rate EXCEPT !.tx = <<Tx(1,3,"dep",1000),Tx(2,5,"int",20),Tx(3,5,"tax",5)>>,
                                   !.tax = TRUE, !.op = C("dep",4,1)],
     unchangedPost |-> [Rate EXCEPT !.tx = <<Savings,Tx(4,3,"dep",100),Tx(2,5,"int",32)>>,
                                     !.op = C("dep",4,1)],
     changedPost |-> [Rate EXCEPT !.tx = <<Savings,Posted,Taxes>>, !.tax = TRUE,
                                   !.op = C("dep",4,800), !.vouchers = TRUE],
     freshPost |-> [Baseline EXCEPT !.tx = <<Savings>>, !.rate = TRUE, !.tax = TRUE, !.op = C("post",7,0)],
     directPost |-> [Rate EXCEPT !.tx = <<Savings,Posted,Taxes>>, !.tax = TRUE, !.op = C("post",7,0)],
     overdraftPost |-> [OD EXCEPT !.tx = <<Tx(1,2,"dep",500),Tx(2,3,"wd",1000)>>,
                                     !.limit = 600, !.rate = TRUE, !.op = C("post",7,0)],
     fixedFee |-> Fee,
     freeAllowance |-> [Fee EXCEPT !.fee = "free"],
     spentAllowance |-> [Fee EXCEPT !.tx = <<Tx(1,2,"dep",110),Tx(2,6,"wd",10)>>,
                                      !.fee = "free", !.count = 1],
     spentFeeEvadesLimit |-> [Fee EXCEPT !.tx = <<Tx(1,2,"dep",110),Tx(2,6,"wd",10)>>,
                                           !.fee = "free", !.count = 1, !.op = C("wd",7,99)],
     paymentMismatch |-> [Fee EXCEPT !.fee = "free", !.count = 1, !.match = FALSE],
     waiveFresh |-> [Baseline EXCEPT !.tx = <<Cash>>, !.op = C("waive",7,3)],
     waivePivot |-> [JPA EXCEPT !.op = C("waive",7,3)],
     waivePenalty |-> [Rate EXCEPT !.op = C("waivePenalty",7,3), !.due = 4],
     waiveAlready |-> [Baseline EXCEPT !.tx = <<Cash,Tx(2,6,"waive",3)>>,
                                      !.waived = TRUE, !.op = C("waive",7,3)],
     reverseDep |-> [Relaxed EXCEPT !.tx = <<Savings,Posted,CreditAt5>>, !.op = C("reverse",5,4)],
     reverseBase |-> [JPA EXCEPT !.tx = <<Savings,Posted,CreditAt5>>, !.op = C("reverse",5,4)],
     replaceOD |-> [Rate EXCEPT !.tx = <<Savings,Tx(2,4,"wd",1300),Tx(3,4,"fee",100),Tx(4,5,"odint",7)>>,
                                 !.limit = 600, !.ref = 2, !.vouchers = TRUE, !.op = C("dep",3,350)],
     sameDayOrder |-> [Baseline EXCEPT !.tx = <<Tx(1,6,"dep",100),Tx(2,6,"wd",60),Tx(3,6,"dep",20)>>,
                                        !.op = C("wd",6,30)],
     freezeAt |-> Hold,
     freezeBelow |-> [Hold EXCEPT !.op = C("wd",7,12)],
     lienAt |-> [Hold EXCEPT !.hold = 0, !.lien = 4],
     lienBelow |-> [Hold EXCEPT !.hold = 0, !.lien = 4, !.op = C("wd",7,12)],
     overdraftAt |-> OD,
     overdraftBelow |-> [OD EXCEPT !.op = C("wd",7,16)],
     debitBlock |-> [Hold EXCEPT !.block = TRUE],
     pairSuccess |-> Pair,
     pairReject |-> [Pair EXCEPT !.concurrent = 50],
     pairPivot |-> [Pair EXCEPT !.tx = <<Savings,Posted>>, !.p = 5, !.concurrent = 30],
     jobEmptyAccount |-> [JDBC EXCEPT !.tx = <<>>, !.p = 0],
     jobNoRows |-> [JDBC EXCEPT !.tx = <<Savings>>, !.p = 6],
     jobQuiet |-> JDBC,
     jobQuietPeer |-> [JDBC EXCEPT !.peer = "new"],
     jobQuietPeerConflict |-> [JDBC EXCEPT !.peer = "stale"],
     jobNoInterest |-> [JDBC EXCEPT !.tx = <<Savings,Dead(Posted),CreditAt5>>],
     jobOnlyInterest |-> [JDBC EXCEPT !.tx = <<Savings,Posted,Tx(4,6,"int",10)>>],
     jobCarryTax |-> [JDBC EXCEPT !.tx = <<Savings,Posted,Taxes,CreditAt5>>, !.tax = TRUE],
     jobStripBeforePosting |-> [JDBC EXCEPT !.tx = <<Savings,Tx(2,5,"dep",10),Tx(3,6,"int",30),Tx(4,6,"dep",200)>>],
     jobMapMissing |-> [JDBC EXCEPT !.tx = <<Savings>>, !.p = 0],
     jobMapPresent |-> [JDBC EXCEPT !.tx = <<Savings>>, !.p = 0, !.book = TRUE],
     jobStale |-> [JDBC EXCEPT !.tx = <<Savings>>, !.p = 0, !.concurrent = 50],
     jobFirstThenDeposit |-> [JDBC EXCEPT !.tx = <<Savings>>, !.p = 0, !.concurrent = 50],
     jobReverseFlag |-> [JDBC EXCEPT !.tx = <<Savings,Posted,CreditAt5,Dead(Tx(5,6,"dep",1000)),
                                                          Voucher(Dead(Tx(5,6,"dep",1000)),6)>>],
     jobSplit |-> [JDBC EXCEPT !.tx = <<Savings,Posted,Tx(4,5,"wd",2000),Tx(5,6,"dep",2000)>>,
                                !.limit = 1200, !.split = TRUE]]
Names == DOMAIN Cases
Scenario == Cases[name]

Initial(q) ==
    LET rows == Run(q.tx,0)
        earned == IF q.p = 0 THEN 0 ELSE Total(rows,"int") - Total(rows,"odint")
    IN [rows |-> rows, s |-> [Amounts(rows) EXCEPT !.earned = earned],
        p |-> q.p, last |-> q.p, ver |-> 1, waived |-> q.waived, count |-> q.count,
        gl |-> Effects(SelectSeq(rows,LAMBDA t: Live(t)),FALSE),
        toRef |-> q.ref, fromRef |-> q.ref]

Overlay(all, changes) == Sorted({t \in Rows(all): t.id \notin Ids(changes)} \cup Rows(changes))
OpenEntity(db, q, limit) ==
    LET d == IF ~limit \/ db.p = 0 THEN 1 ELSE IF q.grace THEN db.p - 2 ELSE db.p
        tx == SelectSeq(db.rows,LAMBDA t: t.day >= d)
        prior == SelectSeq(db.rows,LAMBDA t: t.day = d - 1 /\ Live(t))
        found == limit /\ db.p # 0 /\ q.grace
        last == IF Len(prior) = 0 THEN 0
                ELSE (CHOOSE t \in Rows(prior) : \A u \in Rows(prior): t.id >= u.id).run
    IN [tx |-> tx, opening |-> IF found THEN last ELSE 0,
        start |-> IF found /\ Len(tx) > 0 THEN d ELSE 1, bound |-> d]

Sync(original,replayed) == [i \in DOMAIN original |-> Find(replayed,original[i].id)]
Rebuild(seq, b, q, old, offset, dto, vouchers) ==
    LET order == IF dto THEN DtoSorted(Rows(seq)) ELSE Sorted(Rows(seq))
        scratch == Replay(order,b)
        pick == SelectSeq(order,LAMBDA t: Live(t) /\ t.id \in old /\ q.rate
                                     /\ (dto \/ t.od # 0) /\ t.od # Find(scratch,t.id).od)
        update == [i \in DOMAIN seq |->
            LET t == seq[i] next == Find(scratch,t.id)
            IN IF t.id \in Ids(pick) THEN Dead([next EXCEPT !.od = t.od]) ELSE next]
        extras == [i \in DOMAIN pick |->
            LET t == pick[i] next == Find(scratch,t.id)
            IN [next EXCEPT !.id = offset + i, !.created = offset + i + 500,
                            !.submitted = offset + i + 500, !.parent = t.id]]
        copies == IF vouchers THEN [i \in DOMAIN pick |-> Voucher(pick[i],offset + 10 + i)] ELSE <<>>
    IN update \o extras \o copies

InterestTx(seq,dto) ==
    LET valid == {t \in Rows(seq) : Live(t) /\ t.kind \notin PostingKinds}
    IN IF dto THEN DtoSorted(valid) ELSE Sorted(valid)
OrderBefore(t,u,dto) == IF dto THEN DtoOrder(t,u) ELSE Before(t,u)
EndDate(seq,t,dto) ==
    LET later == SelectSeq(seq,LAMBDA u: OrderBefore(t,u,dto))
    IN IF Len(later) = 0 THEN Business ELSE Max(t.day,Head(later).day - 1)
InterestBalance(q,t,b,lo,dto,cropped) ==
    IF t.day < lo THEN b
    ELSE IF t.kind = "dep" THEN b + t.amt
    ELSE IF t.kind = "wd" \/ t.kind \in FeeKinds
         THEN IF dto /\ cropped /\ b < 0 /\ q.limit > 0 THEN t.run
              ELSE IF b > 0 \/ q.limit > 0 THEN b - t.amt ELSE t.run
    ELSE b
RECURSIVE TraceSpan(_,_,_,_,_,_,_,_)
TraceSpan(all, eligible, lo, hi, opening, q, dto, found) ==
    IF Len(eligible) = 0
    THEN [close |-> opening, weighted |-> IF found THEN 0 ELSE (hi - lo + 1) * opening]
    ELSE LET t == Head(eligible)
             later == SelectSeq(all,LAMBDA u: OrderBefore(t,u,dto))
             rawEnd == IF Len(later) = 0 THEN Business ELSE Head(later).day - 1
             days == IF lo <= t.day /\ EndDate(all,t,dto) <= hi THEN rawEnd - t.day + 1
                     ELSE Min(hi,EndDate(all,t,dto)) - Max(lo,t.day) + 1
             b == InterestBalance(q,t,opening,lo,dto,EndDate(all,t,dto) > hi)
             tail == TraceSpan(all,Tail(eligible),lo,hi,b,q,dto,TRUE)
             weight == IF b < 0 /\ q.limit = 0 THEN 0 ELSE b
         IN [close |-> tail.close, weighted |-> weight * days + tail.weighted]
OnePeriod(all, sel, lo, hi, opening, q, dto, isOD, carryEmpty) ==
    LET hits == SelectSeq(sel,LAMBDA t: t.day <= hi /\ EndDate(all,t,dto) >= lo)
        span == TraceSpan(all,hits,lo,hi,opening,q,dto,FALSE)
        skip == dto /\ Len(sel) = 0 /\ (~carryEmpty \/ opening = 0)
        keep == ~dto \/ (~skip /\ (opening # 0 \/ span.close # 0))
    IN [close |-> IF skip THEN opening ELSE span.close,
        posts |-> IF keep THEN <<[day |-> hi + 1, value |-> MoneyRound(span.weighted,100), od |-> isOD]>> ELSE <<>>]
Period(all, lo, hi, opening, q, dto) ==
    IF ~(dto /\ q.split /\ q.limit > 0) THEN OnePeriod(all,all,lo,hi,opening,q,dto,FALSE,TRUE)
    ELSE
        LET hasSpan(t) == t.day <= hi /\ EndDate(all,t,dto) >= lo
            pos == SelectSeq(all,LAMBDA t: t.run > 0 /\ hasSpan(t))
            neg == SelectSeq(all,LAMBDA t: t.run < 0 /\ hasSpan(t))
            both == DtoSorted(Rows(pos \o neg))
            negativeFirst == Len(both) > 0 /\ Head(both).run < 0
            firstPart == IF negativeFirst THEN OnePeriod(all,neg,lo,hi,opening,q,dto,TRUE,FALSE)
                         ELSE OnePeriod(all,pos,lo,hi,opening,q,dto,FALSE,FALSE)
            secondPart == IF negativeFirst THEN OnePeriod(all,pos,lo,hi,firstPart.close,q,dto,FALSE,FALSE)
                          ELSE OnePeriod(all,neg,lo,hi,firstPart.close,q,dto,TRUE,FALSE)
        IN [close |-> secondPart.close, posts |-> firstPart.posts \o secondPart.posts]
RECURSIVE Periods(_,_,_,_,_,_)
Periods(w, start, opening, q, dto, breaks) ==
    IF Len(breaks) = 0 THEN <<>>
    ELSE LET hi == Head(breaks)
         IN IF start > hi THEN Periods(w,start,opening,q,dto,Tail(breaks))
            ELSE LET period == Period(InterestTx(w,dto),start,hi,opening,q,dto)
                 IN period.posts \o Periods(w,hi+1,period.close,q,dto,Tail(breaks))
Earned(periods) == Sum([i \in DOMAIN periods |-> periods[i].value])
PostMatch(t,p,split) == Live(t) /\ t.day = p.day /\ t.kind \in PostingKinds
                        /\ (~split \/ (t.kind = "odint") = p.od)
RECURSIVE Post(_,_,_,_,_)
Post(seq, due, q, offset, dto) ==
    IF Len(due) = 0 THEN seq
    ELSE LET p == Head(due)
             old == SelectSeq(seq,LAMBDA t: PostMatch(t,p,dto /\ q.limit > 0))
             tax == SelectSeq(seq,LAMBDA t: Live(t) /\ t.kind = "tax" /\ t.day = p.day)
             oldId == IF Len(old) = 0 THEN 0 ELSE Head(old).id
             taxId == IF Len(tax) = 0 THEN 0 ELSE Head(tax).id
             signed == IF oldId = 0 THEN 0 ELSE Delta(Head(old))
             addTax == p.value > 0 /\ q.tax /\ (taxId # 0 \/ oldId = 0)
             newTax == MoneyRound(Max(0,p.value),4)
             kind == IF p.value >= 0 THEN "int" ELSE "odint"
             revised == [i \in DOMAIN seq |-> IF seq[i].id \in {oldId,taxId} THEN Dead(seq[i]) ELSE seq[i]]
             extra == <<Tx(offset,p.day,kind,Abs(p.value))>>
                      \o (IF oldId # 0 /\ q.vouchers /\ ~dto THEN <<Voucher(Head(old),offset+1)>> ELSE <<>>)
                      \o (IF addTax /\ newTax > 0 THEN <<Tx(offset+2,p.day,"tax",newTax)>> ELSE <<>>)
             next == IF oldId # 0 /\ signed = p.value THEN seq ELSE revised \o extra
         IN Post(next,Tail(due),q,offset+3,dto)

EntitySummary(seq, b, old, restricted, incfee, earned) ==
    LET tot == Amounts(seq)
    IN IF ~restricted THEN [tot EXCEPT !.earned = earned]
       ELSE [tot EXCEPT !.bal = b + tot.dep - tot.wd + tot.ip - tot.oi - tot.tax,
                        !.fee = old.fee + incfee, !.pen = old.pen, !.annual = old.annual,
                        !.wf = old.wf + incfee, !.earned = earned]
DtoSummary(seq,b,old,limit,earned) ==
    LET tot == Amounts(seq)
    IN IF ~limit THEN [tot EXCEPT !.fee = Total(seq,"waive"), !.pen = Total(seq,"waivePenalty"),
                         !.bal = tot.bal + tot.fee + tot.pen - Total(seq,"waive") - Total(seq,"waivePenalty"),
                         !.earned = earned]
       ELSE [tot EXCEPT !.bal = b + tot.dep - tot.wd + tot.ip - tot.oi - tot.tax,
                      !.ip = old.ip + tot.ip, !.oi = old.oi + tot.oi, !.tax = old.tax + tot.tax,
                      !.wf = old.wf, !.fee = old.fee, !.pen = old.pen, !.annual = old.annual, !.earned = earned]

Funding(rows, b, q) ==
    LET creditDebit == Sorted({t \in Rows(rows) : Live(t) /\ t.kind \in Credits \cup Debits})
        after == Run(creditDebit,b)
        floor == q.minimum - q.limit
        adjust(d) == IF d >= 6 THEN q.hold ELSE 0
        closing == IF Len(after) = 0 THEN b ELSE after[Len(after)].run
        closingFloor == floor + (IF Len(after) = 0 THEN 0 ELSE adjust(after[Len(after)].day))
    IN (IF q.limit > 0 THEN closing >= closingFloor
        ELSE \A t \in Rows(after) : t.kind \notin Debits \/ t.run >= floor + adjust(t.day))
       /\ (q.lien = 0 \/ closing >= (IF q.minimum > 0 THEN closingFloor ELSE 0) + q.lien)
ExpectedFee(q,count,op) ==
    IF op.kind # "wd" \/ q.fee = "off" \/ ~q.match \/ (q.fee = "free" /\ count < 1) THEN 0 ELSE 2
ChargeWithdrawal(q,count,op) ==
    op.kind = "wd" /\ q.match /\ (q.fee = "fixed" \/ (q.fee = "free" /\ count >= 1))
NewFee(q,count,op) ==
    IF ChargeWithdrawal(q,count,op) THEN <<Tx(op.id+1,op.day,"wfee",2)>> ELSE <<>>

Entity(db,q,op,restricted) ==
    LET w == OpenEntity(db,q,restricted)
        sequenceBase == db.ver * 500
        direct == op.kind \in {"dep","wd","waive","waivePenalty"}
        new == IF direct THEN <<[Tx(op.id,op.day,op.kind,op.amt) EXCEPT
                                  !.created = sequenceBase + 2, !.submitted = Business]>> ELSE <<>>
        rawFee == NewFee(q,db.count,op)
        fee == [i \in DOMAIN rawFee |-> [rawFee[i] EXCEPT !.created = sequenceBase + 1, !.submitted = Business]]
        misrouted == restricted /\ q.fee = "free" /\ Len(fee) > 0
        rev == op.kind = "reverse"
        target == IF rev THEN Find(db.rows,op.amt) ELSE Tx(0,0,"dep",0)
        temp == [i \in DOMAIN w.tx |-> IF rev /\ w.tx[i].id = target.id THEN Dead(w.tx[i]) ELSE w.tx[i]]
           \o (IF misrouted THEN <<>> ELSE fee) \o new
        base == Rebuild(temp,w.opening,q,Ids(w.tx),op.id+100,FALSE,q.vouchers)
        opening == IF w.start # 1 /\ \E t \in Rows(base): Live(t) /\ t.day = w.start
                   THEN w.opening ELSE 0
        periods == IF q.rate THEN Periods(base,w.start,opening,q,FALSE,<<4,6,7>>) ELSE <<>>
        postDate == IF op.kind \in {"waive","waivePenalty"} THEN q.due ELSE op.day
        prior == IF restricted THEN db.p ELSE Latest(db.rows,0)
        posting == op.kind = "post" \/ (op.kind # "calc" /\ postDate < prior)
        rawBooked == IF posting THEN Post(base,SelectSeq(periods,LAMBDA x: x.day <= Business),q,op.id+2,FALSE) ELSE base
        booked == [i \in DOMAIN rawBooked |-> IF rawBooked[i].id \in Ids(base) THEN rawBooked[i]
                    ELSE [rawBooked[i] EXCEPT !.created = sequenceBase + 50 + i, !.submitted = Business]]
        after == IF base = booked THEN base ELSE Rebuild(booked,w.opening,q,Ids(w.tx),op.id+130,FALSE,q.vouchers)
        earned == IF q.rate THEN Earned(periods) ELSE db.s.earned
        summary == EntitySummary(after,w.opening,db.s,restricted,
                                 IF misrouted \/ Len(fee) = 0 THEN 0 ELSE Head(fee).amt,earned)
        dateOK == ~restricted \/ op.kind \notin {"dep","wd","reverse"} \/ op.day >= w.bound
        allowed == dateOK /\ ~(q.block /\ op.kind = "wd")
                   /\ ~(op.kind \in {"waive","waivePenalty"} /\ db.waived)
                   /\ (op.kind \notin {"wd","waive","waivePenalty"} \/ Funding(after,w.opening,q))
                   /\ (~rev \/ ((q.limit > 0 \/ summary.bal >= q.minimum)
                                    /\ (q.lien = 0 \/ summary.bal >=
                                        (IF q.minimum > 0 THEN q.minimum - q.limit ELSE 0) + q.lien)))
        ledger == Overlay(db.rows,after \o (IF misrouted THEN fee ELSE <<>>)
                                     \o (IF rev THEN <<Voucher(target,op.id)>> ELSE <<>>))
        linked == SelectSeq(after,LAMBDA t: Live(t) /\ t.parent = db.toRef /\ db.toRef # 0)
        link == IF Len(linked) = 0 THEN db.toRef ELSE linked[Len(linked)].id
        db2 == [db EXCEPT !.rows = ledger, !.s = summary,
                         !.p = Latest(IF restricted THEN after ELSE Sorted(Rows(after)),db.p),
                         !.last = IF q.rate THEN Business ELSE db.last, !.ver = @ + 1,
                         !.waived = @ \/ op.kind \in {"waive","waivePenalty"},
                         !.count = IF op.kind = "wd" /\ q.fee = "free" /\ q.match /\ @ < 1 THEN @ + 1 ELSE @,
                         !.gl = @ \cup (IF q.book THEN Journal(w.tx,after) ELSE {}),
                         !.toRef = link, !.fromRef = link]
    IN [db |-> IF allowed THEN db2 ELSE db, ok |-> allowed,
        status |-> IF allowed THEN "saved" ELSE IF ~dateOK THEN "date" ELSE "rejected",
        opening |-> w.opening, interestOpen |-> opening, selected |-> Len(w.tx),
        periods |-> periods]

OpenDto(db, restricted) ==
    LET rows == SelectSeq(db.rows,LAMBDA t: ~restricted \/ db.p = 0 \/ t.day >= db.p)
        sql == [i \in DOMAIN rows |-> [rows[i] EXCEPT !.voucher = FALSE]]
        markers == SelectSeq(sql,LAMBDA t: Live(t) /\ t.kind \in PostingKinds)
        hasP == restricted /\ db.p # 0
        hasCarry == hasP /\ Len(markers) > 0
        carry == IF hasCarry THEN Head(markers) ELSE Tx(0,0,"int",0)
        remaining == IF ~hasP THEN sql ELSE IF ~hasCarry THEN <<>>
                     ELSE SelectSeq(sql,LAMBDA t: Before(carry,t))
    IN [sql |-> Len(sql), tx |-> remaining, opening |-> carry.run, start |-> IF hasP THEN db.p ELSE 1]

DtoPlan(db,q,restricted) ==
    LET w == OpenDto(db,restricted)
        base == Rebuild(w.tx,w.opening,q,Ids(w.tx),200,TRUE,FALSE)
        periods == IF q.rate THEN Periods(base,w.start,w.opening,q,TRUE,<<4,6,7>>) ELSE <<>>
        adjusted == Post(base,SelectSeq(periods,LAMBDA p: p.day <= Business),q,250,TRUE)
        calc == DtoSummary(base,w.opening,db.s,restricted,Earned(periods))
        secondOpen == IF restricted /\ (q.rate \/ db.last # 0) THEN w.opening ELSE 0
        after == IF base = adjusted THEN base ELSE Rebuild(adjusted,secondOpen,q,Ids(w.tx),300,TRUE,FALSE)
        summary == DtoSummary(after,w.opening,calc,restricted,Earned(periods))
        new == SelectSeq(after,LAMBDA t: t.id \notin Ids(w.tx) /\ t.amt # 0)
        changed == SelectSeq(after,LAMBDA t: t.id \in Ids(w.tx) \/ t.amt # 0)
    IN [included |-> w.sql > 0 /\ (~restricted \/ db.p <= Business - 1),
        selected |-> Len(w.tx), opening |-> w.opening, periods |-> periods,
        new |-> new, changed |-> changed, s |-> summary, calc |-> calc,
        p |-> Latest(after,Latest(base,db.p)),
        glFields |-> ~restricted, last |-> Business]

Job(current,snapshot,q,restricted) ==
    LET x == DtoPlan(snapshot,q,restricted)
        localNew == x.included /\ Len(x.new) > 0
        batchNew == localNew \/ q.peer # "none"
        cas == current.ver = snapshot.ver
        saveSummary == x.included /\ batchNew /\ cas
        saveRows == saveSummary /\ (localNew \/ q.peer = "new")
        glError == saveRows /\ localNew /\ q.book /\ ~x.glFields
        marks == (IF q.book THEN Effects(x.new,FALSE) ELSE {})
        writes == [i \in DOMAIN x.changed |->
            LET t == x.changed[i]
                previous == t.id \in Ids(current.rows)
            IN [t EXCEPT !.taxParts = IF previous THEN Find(current.rows,t.id).taxParts ELSE 0,
                         !.link = IF previous THEN Find(current.rows,t.id).link ELSE 0]]
        rows == IF saveRows THEN Overlay(current.rows,writes) ELSE current.rows
        jdb == [current EXCEPT !.ver = @ + 1, !.p = IF x.p = 0 THEN x.last ELSE x.p,
                               !.last = x.last, !.s = x.s, !.rows = rows,
                               !.gl = @ \cup (IF saveRows THEN marks ELSE {})]
        status == CASE ~x.included -> "omitted" [] ~batchNew -> "noNew" [] ~cas -> "stale"
                       [] glError -> "rollback" [] ~saveRows -> "summaryOnly" [] OTHER -> "saved"
    IN [db |-> IF saveSummary /\ ~glError THEN jdb ELSE current, ok |-> saveSummary /\ ~glError,
        status |-> status, opening |-> x.opening, interestOpen |-> x.opening,
        selected |-> x.selected, periods |-> x.periods]

EmptyOutcome == [ok |-> FALSE, status |-> "pending", opening |-> 0,
                 interestOpen |-> 0, selected |-> 0, periods |-> <<>>]
Trace(o) == [ok |-> o.ok, status |-> o.status, opening |-> o.opening,
              interestOpen |-> o.interestOpen, selected |-> o.selected, periods |-> o.periods]
BlankReport == [f |-> EmptyOutcome, c |-> EmptyOutcome, fprev |-> FALSE, cprev |-> FALSE]
IsJob(q) == q.op.kind = "job"
IsPair(q) == ~IsJob(q) /\ q.concurrent > 0
Other(q) == Op("wd",7,q.concurrent,40)
Init ==
    /\ name \in Names
    /\ phase = "start"
    /\ full = Initial(Scenario)
    /\ cut = full
    /\ readFull = full
    /\ readCut = cut
    /\ first = 0
    /\ report = BlankReport

RunSingle ==
    LET q == Scenario
        f == Entity(full,q,q.op,FALSE)
        c == Entity(cut,q,q.op,TRUE)
    IN /\ phase = "start" /\ ~IsJob(q) /\ ~IsPair(q)
       /\ phase' = "done"
       /\ full' = f.db /\ cut' = c.db
       /\ report' = [BlankReport EXCEPT !.f = Trace(f), !.c = Trace(c)]
       /\ UNCHANGED <<name,first,readFull,readCut>>
StartPair ==
    LET q == Scenario
    IN /\ phase = "start" /\ IsPair(q)
       /\ first' \in {10,40}
       /\ LET op == IF first' = 10 THEN q.op ELSE Other(q)
              f == Entity(full,q,op,FALSE)
              c == Entity(cut,q,op,TRUE)
          IN /\ full' = f.db /\ cut' = c.db
             /\ report' = [BlankReport EXCEPT !.fprev = f.ok, !.cprev = c.ok]
       /\ phase' = "paired"
       /\ UNCHANGED <<name,readFull,readCut>>
FinishPair ==
    LET q == Scenario
        op == IF first = 10 THEN Other(q) ELSE q.op
        f == Entity(full,q,op,FALSE)
        c == Entity(cut,q,op,TRUE)
    IN /\ phase = "paired"
       /\ phase' = "done"
       /\ full' = f.db /\ cut' = c.db
       /\ report' = [report EXCEPT !.f = Trace(f), !.c = Trace(c)]
       /\ UNCHANGED <<name,first,readFull,readCut>>
ReadJob ==
    /\ phase = "start" /\ IsJob(Scenario)
    /\ phase' = "read"
    /\ readFull' = full /\ readCut' = cut
    /\ UNCHANGED <<name,first,full,cut,report>>
OtherCommit ==
    LET q == Scenario
        dep == Op("dep",7,q.concurrent,40)
        f == Entity(full,q,dep,FALSE)
        c == Entity(cut,q,dep,TRUE)
    IN /\ phase = "read" /\ q.concurrent > 0 /\ name # "jobFirstThenDeposit"
       /\ phase' = "concurrent"
       /\ full' = f.db /\ cut' = c.db
       /\ UNCHANGED <<name,first,readFull,readCut,report>>
FinishJob ==
    LET q == Scenario
        f == Job(full,readFull,q,FALSE)
        c == Job(cut,readCut,q,TRUE)
    IN /\ phase = "concurrent" \/ (phase = "read" /\ (q.concurrent = 0 \/ name = "jobFirstThenDeposit"))
       /\ phase' = IF name = "jobFirstThenDeposit" THEN "jobSaved" ELSE "done"
       /\ full' = f.db /\ cut' = c.db
       /\ report' = [BlankReport EXCEPT !.f = Trace(f), !.c = Trace(c)]
       /\ UNCHANGED <<name,first,readFull,readCut>>
FinishAfterJob ==
    LET q == Scenario
        dep == Op("dep",7,q.concurrent,40)
        f == Entity(full,q,dep,FALSE)
        c == Entity(cut,q,dep,TRUE)
    IN /\ phase = "jobSaved"
       /\ phase' = "done" /\ full' = f.db /\ cut' = c.db
       /\ report' = [report EXCEPT !.fprev = report.f.ok, !.cprev = report.c.ok,
                                   !.f = Trace(f), !.c = Trace(c)]
       /\ UNCHANGED <<name,first,readFull,readCut>>
Next == FinishAfterJob \/ RunSingle \/ StartPair \/ FinishPair \/ ReadJob \/ OtherCommit \/ FinishJob
        \/ (phase = "done" /\ UNCHANGED vars)

DbOK(db) ==
    /\ db.ver \in 1..3 /\ db.p \in 0..Business /\ db.last \in 0..Business
    /\ db.count \in 0..1 /\ db.waived \in BOOLEAN
    /\ Cardinality(Ids(db.rows)) = Len(db.rows)
    /\ \A i \in DOMAIN db.rows: LET t == db.rows[i]
          IN /\ t.id \in 1..350 /\ t.day \in 1..Business /\ t.kind \in Kinds
             /\ t.created \in 1..2000 /\ t.submitted \in 1..2000
             /\ t.amt \in 0..5000 /\ t.run \in (-10000)..10000 /\ t.od \in 0..5000
             /\ t.revoked \in BOOLEAN /\ t.voucher \in BOOLEAN /\ t.parent \in 0..350
             /\ (i = 1 \/ Before(db.rows[i-1],t))
    /\ \A k \in DOMAIN db.s: db.s[k] \in (-10000)..10000
    /\ \A j \in db.gl: /\ j[1] \in Ids(db.rows) /\ j[2] \in BOOLEAN
                       /\ j[3] \in Kinds /\ j[4] \in 1..5000
    /\ \A r \in {db.toRef, db.fromRef}: r \in Ids(db.rows) \cup {0}
TraceOK(t) == t.ok \in BOOLEAN /\ t.status \in {"pending","saved","date","rejected",
                                             "omitted","noNew","stale","rollback","summaryOnly"}
              /\ t.selected \in 0..30 /\ t.opening \in (-10000)..10000
              /\ t.interestOpen \in (-10000)..10000
              /\ \A i \in DOMAIN t.periods: t.periods[i].day \in 2..8
TypeOK ==
    /\ name \in Names /\ phase \in {"start","paired","read","concurrent","jobSaved","done"}
    /\ first \in {0,10,40}
    /\ \A db \in {full,cut,readFull,readCut}: DbOK(db)
    /\ TraceOK(report.f) /\ TraceOK(report.c)
    /\ report.fprev \in BOOLEAN /\ report.cprev \in BOOLEAN

Done == phase = "done"
JobCase == IsJob(Scenario)
PairCase == IsPair(Scenario)
CommonEntity == Done /\ ~JobCase /\ ~PairCase /\ name # "beforeEdgeDate"
Approved == CommonEntity /\ report.f.ok
BothSaved == Approved /\ report.c.ok
Request(kind) == Scenario.op.kind = kind
UnreachedAllowed == ~Approved
Allowed == ~Approved \/ report.c.ok
RejectedScenario == CommonEntity /\ ~report.f.ok
UnreachedRejected == ~RejectedScenario
Rejected == ~RejectedScenario \/ (~report.c.ok /\ cut = readCut)
UnreachedDateFloor == ~(Done /\ name \in {"edgeDate","beforeEdgeDate","pivotDate"})
DateFloor == UnreachedDateFloor \/ (report.c.status = "date") = (Scenario.op.day < Scenario.p - 2)
UnreachedEndBalance == ~BothSaved
EndBalance == UnreachedEndBalance \/ cut.s.bal = full.s.bal
Available(db) == db.s.bal - Scenario.hold - Scenario.lien
UnreachedAvailableBalance == ~(BothSaved /\ (Scenario.hold + Scenario.lien > 0 \/ Scenario.p > 0))
AvailableBalance == UnreachedAvailableBalance \/ Available(cut) = Available(full)
NewEffective(db, prior) == {t \in Rows(db.rows): Live(t) /\ t.id \notin Ids(prior.rows)}
UnreachedRunningBalance == ~(BothSaved /\ Scenario.op.kind \in {"dep","wd","post","calc"})
RunningBalance ==
    UnreachedRunningBalance \/
      (\A t \in Rows(full.rows): (t.id \in Ids(cut.rows) /\ Live(t) /\ Live(Find(cut.rows,t.id)))
                               => t.run = Find(cut.rows,t.id).run)
UnreachedTotals == ~BothSaved
Totals == UnreachedTotals \/ <<cut.s.dep,cut.s.wd,cut.s.ip,cut.s.oi,cut.s.tax,cut.s.fee,
                          cut.s.wf,cut.s.pen,cut.s.annual>>
                       = <<full.s.dep,full.s.wd,full.s.ip,full.s.oi,full.s.tax,full.s.fee,
                          full.s.wf,full.s.pen,full.s.annual>>
UnreachedCarryOrder == ~(Done /\ name = "carryIdOrder")
CarryOrder ==
    UnreachedCarryOrder \/ (report.c.ok /\ report.c.opening =
       LedgerSum(SelectSeq(readCut.rows,LAMBDA t: t.day < Scenario.p - 2)))
UnreachedHistoryCarry == ~(BothSaved /\ Scenario.p # 0)
HistoryCarry == UnreachedHistoryCarry \/ (cut.s.dep = Total(cut.rows,"dep")
    /\ cut.s.tax = Total(cut.rows,"tax") /\ cut.s.ip = Total(cut.rows,"int")
    /\ cut.s.oi = Total(cut.rows,"odint") /\ cut.s.wf = Total(cut.rows,"wfee")
    /\ cut.s.fee = Total(cut.rows,"fee") /\ cut.s.pen = Total(cut.rows,"penalty"))
UnreachedNoPivot == ~(BothSaved /\ name \in {"new","unposted","freshPost"})
NoPivot == UnreachedNoPivot \/ (cut.s = full.s /\ cut.rows = full.rows /\ cut.gl = full.gl)
UnreachedQuietEntity == ~(Done /\ name \in {"justNoWindows","stalePosted","justInterest","deadD"})
QuietEntity == UnreachedQuietEntity \/ (cut.s.earned = full.s.earned /\ cut.s.bal = full.s.bal)
UnreachedAccrued == ~(BothSaved /\ Scenario.rate)
Accrued == UnreachedAccrued \/ cut.s.earned = full.s.earned
UnreachedStablePost == ~(Done /\ name = "stablePost")
StablePost ==
    UnreachedStablePost \/ (report.c.ok /\ Live(Find(cut.rows,2)) /\ Live(Find(cut.rows,3))
        /\ Find(cut.rows,2).amt = Find(readCut.rows,2).amt
        /\ Find(cut.rows,3).amt = Find(readCut.rows,3).amt
        /\ <<2,TRUE,"int",Find(readCut.rows,2).amt>> \notin cut.gl
        /\ <<3,TRUE,"tax",Find(readCut.rows,3).amt>> \notin cut.gl)
UnreachedRepost == ~(Done /\ name \in {"unchangedPost","changedPost","waivePenalty","directPost"})
RetroPost ==
    UnreachedRepost \/ (report.c.ok /\ Total(cut.rows,"int") = Total(full.rows,"int")
        /\ Total(cut.rows,"tax") = Total(full.rows,"tax")
        /\ {<<t.id,t.revoked>> : t \in {u \in Rows(cut.rows) : u.id < 10 /\ u.kind \in {"int","tax","odint"}}}
          = {<<t.id,t.revoked>> : t \in {u \in Rows(full.rows) : u.id < 10 /\ u.kind \in {"int","tax","odint"}}})
UnreachedEntry == ~(BothSaved /\ Scenario.book)
Entry == UnreachedEntry \/ cut.gl = full.gl

FeeScenario == Done /\ name \in {"fixedFee","freeAllowance","spentAllowance","paymentMismatch"}
UnreachedFee == ~FeeScenario
WithdrawalFee ==
    UnreachedFee \/ LET q == Scenario
                        due == ExpectedFee(q,readCut.count,q.op)
                        fees == {t \in NewEffective(cut,readCut): t.kind = "wfee"}
                    IN /\ report.c.ok
                       /\ Total(cut.rows,"wfee") - Total(readCut.rows,"wfee") = due
                       /\ Cardinality(fees) = (IF due = 0 THEN 0 ELSE 1)
                       /\ \A t \in fees: t.link = 1 /\ <<t.id,FALSE,"wfee",due>> \in cut.gl
                       /\ cut.s.bal = readCut.s.bal - q.op.amt - due
                       /\ cut.s.wf = readCut.s.wf + due
UnreachedWaiver == ~(Done /\ name \in {"waiveFresh","waivePivot","waivePenalty"})
Waiver ==
    UnreachedWaiver \/ LET q == Scenario
                         rows == {t \in NewEffective(cut,readCut): t.kind = q.op.kind}
                     IN report.c.ok /\ cut.waived /\ Cardinality(rows) = 1
                        /\ \A t \in rows : t.link = 1 /\ t.day = Business /\ t.amt = q.op.amt
UnreachedExplicitReverse == ~(Done /\ Request("reverse"))
ExplicitReverse ==
    UnreachedExplicitReverse \/ LET op == Scenario.op
                                    target == Find(readCut.rows,op.amt)
                                IN report.c.ok /\ Find(cut.rows,target.id).revoked
                                   /\ \E v \in Rows(cut.rows): v.voucher /\ v.parent = target.id
                                   /\ <<target.id,TRUE,target.kind,target.amt>> \in cut.gl
                                   /\ cut.s.bal = readCut.s.bal - target.amt
UnreachedZeroReversal == ~(Done /\ name \in {"deadD","reverseDep","reverseBase","jobReverseFlag"})
ZeroReversal ==
    UnreachedZeroReversal \/
      (\A t \in Rows(cut.rows): (t.id \in Ids(readCut.rows) /\ Find(readCut.rows,t.id).voucher)
                                  => t.voucher /\ t.run = 0)
UnreachedReplacement == ~(Done /\ name = "replaceOD")
ReplacementLinks ==
    UnreachedReplacement \/ LET old == readCut.toRef
                                replacements == {t \in NewEffective(cut,readCut): t.parent = old /\ t.kind = "wd"}
                                linkedFee == {t \in NewEffective(cut,readCut): t.parent = 3 /\ t.kind = "fee"}
                            IN /\ report.c.ok /\ Cardinality(replacements) = 1 /\ Cardinality(linkedFee) = 1
                               /\ Find(cut.rows,old).revoked /\ Find(cut.rows,3).revoked
                               /\ \A t \in replacements: cut.toRef = t.id /\ cut.fromRef = t.id
                               /\ \A t \in linkedFee: t.link = Find(readCut.rows,3).link

FundingCases == {"freezeAt","freezeBelow","lienAt","lienBelow","overdraftAt","overdraftBelow","debitBlock"}
UnreachedFunding == ~(Done /\ name \in FundingCases)
FundingLimits ==
    UnreachedFunding \/ LET q == Scenario
                           projected == LedgerSum(readCut.rows) - q.op.amt
                           expected == ~q.block /\ projected >= q.minimum + q.hold + q.lien - q.limit
                       IN report.c.ok = expected /\ (IF expected THEN cut.s.bal = projected ELSE cut = readCut)
UnreachedPair == ~(Done /\ PairCase)
JointCommits ==
    UnreachedPair \/ LET q == Scenario
                        firstOp == IF first = 10 THEN q.op ELSE Other(q)
                        nextOp == IF first = 10 THEN Other(q) ELSE q.op
                        a == IF report.cprev THEN firstOp.amt ELSE 0
                        b == IF report.c.ok THEN nextOp.amt ELSE 0
                        initial == LedgerSum(readCut.rows)
                    IN /\ cut.s.bal = initial - a - b
                       /\ report.cprev = (firstOp.amt <= initial)
                       /\ report.c.ok = (nextOp.amt <= initial - a)
                       /\ (report.cprev => Find(cut.rows,firstOp.id).run = initial - a)
                       /\ (report.c.ok => Find(cut.rows,nextOp.id).run = initial - a - b)
                       /\ (<<firstOp.id,FALSE,"wd",firstOp.amt>> \in cut.gl) = report.cprev
                       /\ (<<nextOp.id,FALSE,"wd",nextOp.amt>> \in cut.gl) = report.c.ok
UnreachedJobOpen == ~(Done /\ JobCase /\ name # "jobEmptyAccount")
JobBalance ==
    UnreachedJobOpen \/ (cut.s.bal = full.s.bal /\ cut.s.earned = full.s.earned /\ cut.s.ip = full.s.ip)
UnreachedSilentJob == ~(Done /\ name \in {"jobNoRows","jobQuiet","jobQuietPeer","jobQuietPeerConflict",
                                          "jobOnlyInterest","jobNoInterest"})
SilentJob ==
    UnreachedSilentJob \/ (cut.s.bal = full.s.bal /\ cut.s.earned = full.s.earned /\
                              Total(cut.rows,"int") = Total(full.rows,"int"))
UnreachedJobTax == ~(Done /\ name = "jobCarryTax")
JobTaxOnce == UnreachedJobTax \/ (report.c.ok /\ cut.s.tax = Total(cut.rows,"tax")
                                   /\ cut.s.ip = Total(cut.rows,"int") /\ cut.s.oi = Total(cut.rows,"odint"))
UnreachedJobTaxDetails == ~(Done /\ name = "jobCarryTax")
JobTaxDetails ==
    UnreachedJobTaxDetails \/
      LET newlyAssessed == {t \in NewEffective(cut,readCut) : t.kind = "tax"}
      IN newlyAssessed # {} /\ (\A t \in newlyAssessed : t.taxParts = t.amt)
UnreachedJobGL == ~(Done /\ name = "jobMapPresent")
JobGL ==
    UnreachedJobGL \/ (report.c.ok /\ cut.gl = full.gl /\ Total(cut.rows,"int") = Total(full.rows,"int"))
UnreachedStale == ~(Done /\ name = "jobStale")
StaleCommit ==
    UnreachedStale \/ (cut.ver = readCut.ver + 1 /\ Find(cut.rows,40).amt = Scenario.concurrent
                          /\ cut.s.bal = readCut.s.bal + Scenario.concurrent
                          /\ Total(cut.rows,"int") = Total(readCut.rows,"int"))
UnreachedNoHistoryJob == ~(Done /\ name = "jobEmptyAccount")
NoHistoryJob == UnreachedNoHistoryJob \/ (cut = readCut /\ full = readFull)
UnreachedFeeFunding == ~(Done /\ name = "spentFeeEvadesLimit")
FeeFunding ==
    UnreachedFeeFunding \/ LET q == Scenario
                              afterFee == LedgerSum(readCut.rows) - q.op.amt - ExpectedFee(q,readCut.count,q.op)
                          IN report.c.ok = (afterFee >= 0) /\ (afterFee >= 0 \/ cut = readCut)
UnreachedJobFirst == ~(Done /\ name = "jobFirstThenDeposit")
JobFirst ==
    UnreachedJobFirst \/ LET added == Sum([i \in DOMAIN cut.rows |-> IF cut.rows[i].kind = "int"
                                                                    /\ Live(cut.rows[i])
                                                                    /\ cut.rows[i].id \notin Ids(readCut.rows)
                                                                 THEN cut.rows[i].amt ELSE 0])
                         IN /\ report.cprev /\ report.c.ok
                            /\ cut.s.bal = LedgerSum(readCut.rows) + added + Scenario.concurrent
                            /\ Find(cut.rows,40).run = cut.s.bal
UnreachedNegative == ~(Done /\ name \in {"overdraftPost","jobSplit"})
NegativeInterest == UnreachedNegative \/ (cut.s.oi = Total(cut.rows,"odint") /\ cut.s.oi = full.s.oi)
UnreachedFeeTier == ~(FeeScenario /\ name = "spentAllowance")
FeeTier ==
    UnreachedFeeTier \/ (report.c.ok /\ cut.s.bal = readCut.s.bal - Scenario.op.amt - 2
                           /\ cut.s.wf = readCut.s.wf + 2 /\ <<11,FALSE,"wfee",2>> \in cut.gl)
=========================================================================
