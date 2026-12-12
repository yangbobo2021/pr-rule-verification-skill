------------------------------- MODULE Model -------------------------------
EXTENDS Integers, FiniteSets, Sequences, TLC

VARIABLES config, db, worker, job
vars == <<config, db, worker, job>>

Workers == 1..3
Ids == 1..13
Accounts == 1..6
A == 1
B == 2
C == 3
SharedSavings == 4
DeniedSavings == 5
SharedLoan == 6
Savings == 1..5
NoAmount == -1
NoCause == ""
Successes == {"success", "partial"}
Faults == {"manager", "page", "transaction", "prepare", "flush", "commit", "replay"}
ConflictCauses == {"optimistic", "serialization"}
Causes == {"query-timeout", "insufficient", "deposit-denied", "loan-closed"} \cup ConflictCauses
Phases == {"fetch", "prepare", "write", "claim", "load", "flush", "commit", "replay",
           "record", "done", "failed"}
Terminal == {"done", "failed"}
DaysIn(m) ==
    CASE m \in {4, 6, 9, 11} -> 30
      [] m = 2 -> 28
      [] OTHER -> 31
RECURSIVE PriorDays(_)
PriorDays(m) == IF m <= 1 THEN 0 ELSE DaysIn(m - 1) + PriorDays(m - 1)
Date(y, m, d) == 365 * y + PriorDays(m) + d
BusinessDate == Date(1, 4, 30)
UtcHour == Date(1, 4, 29) * 24 + 20
TenantOffset(c) == IF c.name = "dues-clock" THEN -4 ELSE 12
ExecutionStamp(c) == UtcHour + TenantOffset(c)
TenantDate(c) == ExecutionStamp(c) \div 24
ExpectedStamp(c) ==
    IF c.name = "dues-clock" THEN Date(1, 4, 29) * 24 + 16 ELSE Date(1, 4, 30) * 24 + 8
Min(a, b) == IF a < b THEN a ELSE b
Max(a, b) == IF a > b THEN a ELSE b
Elements(s) == {s[k] : k \in DOMAIN s}
Take(s, n) == SubSeq(s, 1, Min(n, Len(s)))
Prefix(a, b) == /\ Len(a) <= Len(b)
                /\ a = Take(b, Len(a))

Parameters(name, partitions, batch, isolation, fault, historyFailure) ==
    [name |-> name, partitions |-> partitions, batch |-> batch, isolation |-> isolation,
     fault |-> fault, historyFailure |-> historyFailure]

OrderConfigs ==
    {Parameters("order", pc[1], pc[2], "RC", "", FALSE) :
        pc \in {<<1,1>>, <<1,2>>, <<2,2>>, <<2,3>>, <<100,100>>}}
BatchConfigs ==
    {Parameters("batch", 1, n, "RC", "", FALSE) : n \in {1,2,3,100}}
ManyConfigs ==
    {Parameters("many", 1, n, "RC", "", FALSE) : n \in {1,3,100}}
ConcurrentConfigs ==
    {Parameters(n, 1, 1, iso, "", FALSE) :
        n \in {"loan-race", "savings-race", "chain"}, iso \in {"RC", "RR-LOCKING", "RR-MVCC"}}
OtherConfigs ==
    {Parameters("dues", 1, n, "RC", "", FALSE) : n \in {1,3,100}}
    \cup {Parameters("fee", 1, 2, "RC", "", FALSE),
          Parameters("dues-clock", 1, 3, "RC", "", FALSE),
          Parameters("ties", 1, 2, "RC", "", FALSE),
          Parameters("empty", 100, 100, "RC", "", FALSE),
          Parameters("batch", 1, 3, "RC", "", TRUE)}
    \cup {Parameters("overlap", 1, 1, iso, "", FALSE) : iso \in {"RC", "RR-MVCC"}}
FaultConfigs == {Parameters("fatal", 1, 2, "RC", f, FALSE) : f \in Faults}
Configs == OrderConfigs \cup BatchConfigs \cup ManyConfigs \cup ConcurrentConfigs
           \cup OtherConfigs \cup FaultConfigs

Mandate(source, destination, priority, amount) ==
    [source |-> source, destination |-> destination, priority |-> priority, amount |-> amount,
     partial |-> FALSE, active |-> TRUE, until |-> 0, interval |-> 1, frequency |-> "days",
     y |-> 1, m |-> 4, d |-> 1, day |-> 1, month |-> 4,
     amountKind |-> "fixed", recurrence |-> "periodic"]

OrderData ==
    <<Mandate(A, SharedSavings, 4, 2),
      [Mandate(A, SharedSavings, 1, 7) EXCEPT !.partial = TRUE, !.frequency = "months",
                                           !.day = 31, !.month = 1, !.m = 3],
      [Mandate(A, SharedSavings, 1, 7) EXCEPT !.frequency = "weeks", !.d = 2],
      [Mandate(A, SharedSavings, 2, 9) EXCEPT !.partial = TRUE],
      [Mandate(A, SharedSavings, 3, 4) EXCEPT !.frequency = "months", !.day = 28],
      Mandate(B, SharedSavings, 1, 3),
      [Mandate(B, SharedLoan, 2, 2) EXCEPT !.recurrence = "dues"],
      Mandate(B, SharedSavings, 4, 6),
      [Mandate(A, SharedSavings, 1, 1) EXCEPT !.until = BusinessDate],
      Mandate(B, SharedSavings, 1, 1),
      [Mandate(A, SharedSavings, 1, 1) EXCEPT !.active = FALSE],
      [Mandate(A, SharedSavings, 1, 1) EXCEPT !.m = 5]>>
BatchData ==
    <<Mandate(A, SharedSavings, 1, 4), Mandate(A, DeniedSavings, 1, 3),
      [Mandate(A, SharedSavings, 1, 30) EXCEPT !.partial = TRUE],
      [Mandate(A, SharedSavings, 1, 2) EXCEPT !.partial = TRUE]>>
ManyData == [i \in Ids |-> Mandate(A, SharedSavings, 1, IF i = 13 THEN 1 ELSE 9)]
DuesData ==
    <<[Mandate(A, SharedLoan, 1, 2) EXCEPT !.recurrence = "dues"],
      [Mandate(A, SharedLoan, 1, 0) EXCEPT !.amountKind = "dues",
                                         !.frequency = "years", !.y = 0, !.day = 30],
      [Mandate(A, SharedLoan, 1, 0) EXCEPT !.amountKind = "dues", !.recurrence = "dues"],
      [Mandate(A, SharedLoan, 1, 3) EXCEPT !.recurrence = "dues"]>>
Data(c) ==
    CASE c.name = "order" -> OrderData
      [] c.name = "batch" -> BatchData
      [] c.name = "ties" ->
           <<Mandate(A, SharedSavings, 4, 2), Mandate(A, SharedSavings, 1, 7),
             Mandate(A, SharedSavings, 1, 7), Mandate(A, SharedSavings, 2, 3)>>
      [] c.name = "many" -> ManyData
      [] c.name = "loan-race" ->
           <<Mandate(A, SharedLoan, 1, 3), [Mandate(B, SharedLoan, 1, 8) EXCEPT !.partial = TRUE],
             Mandate(C, SharedLoan, 1, 2)>>
      [] c.name = "savings-race" ->
           <<Mandate(A, SharedSavings, 1, 3), Mandate(B, SharedSavings, 1, 2)>>
      [] c.name = "chain" ->
           <<Mandate(A, B, 1, 3), [Mandate(B, SharedSavings, 1, 10) EXCEPT !.partial = TRUE]>>
      [] c.name \in {"dues", "dues-clock"} -> DuesData
      [] c.name = "fee" ->
           <<[Mandate(A, SharedSavings, 1, 16) EXCEPT !.partial = TRUE]>>
      [] c.name = "overlap" -> <<Mandate(A, SharedSavings, 1, 2)>>
      [] c.name = "fatal" ->
           <<Mandate(A, SharedSavings, 1, 2), Mandate(A, SharedSavings, 1, 2),
             [Mandate(A, SharedLoan, 1, 0) EXCEPT !.recurrence = "dues", !.amountKind = "dues"],
             Mandate(A, IF c.fault = "replay" THEN DeniedSavings ELSE SharedSavings, 1, 1)>>
      [] OTHER -> <<>>

Instruction(c, i) ==
    IF i \in DOMAIN Data(c) THEN Data(c)[i] ELSE Mandate(A, SharedSavings, 1, 0)
StartDate(m) == Date(m.y, m.m, m.d)
InitialBalance(c, a) ==
    CASE a = A -> CASE c.name = "order" -> 22
                     [] c.name = "batch" -> 20
                     [] c.name = "ties" -> 10
                     [] c.name = "many" -> 2
                     [] c.name = "fee" -> 16
                     [] OTHER -> 20
      [] a = B -> CASE c.name = "loan-race" -> 5
                     [] c.name = "chain" -> 4
                     [] OTHER -> 10
      [] a = C -> 10
      [] OTHER -> 0
Fee(c, a, amount) ==
    IF a = A /\ c.name = "fee" THEN amount \div 4
    ELSE IF (a = A /\ c.name \in {"order", "batch"}) \/ (a = B /\ c.name = "loan-race")
         THEN 1 ELSE 0
LoanDue(c) == IF c.name \in {"dues", "dues-clock", "fatal", "order"} THEN 6 ELSE 25
LoanCapacity(c) == LoanDue(c) + 40
Record(i, amount, status, cause, time, previous) ==
    [instruction |-> i, amount |-> amount, status |-> status,
     cause |-> cause, time |-> time, previous |-> previous]
OpeningHistory(c, i) ==
    CASE c.name = "order" /\ i = 2 ->
             <<Record(i, 7, "success", "", ExecutionStamp(c) - 30 * 24, TRUE)>>
      [] c.name = "order" /\ i = 10 ->
             <<Record(i, 1, "success", "", ExecutionStamp(c) - 1, TRUE)>>
      [] OTHER -> <<>>
OpeningMarks(c) == IF c.name = "order" THEN {10} ELSE {}
InitialDB(c) ==
    [balance |-> [a \in Accounts |-> InitialBalance(c, a)],
     version |-> [a \in Accounts |-> 0],
     marks |-> OpeningMarks(c),
     ledger |-> [i \in Ids |-> <<>>],
     history |-> [i \in Ids |-> OpeningHistory(c, i)]]

IsCandidate(c, marks, i) ==
    LET m == Instruction(c, i) IN
      /\ i \in DOMAIN Data(c)
      /\ m.active
      /\ StartDate(m) <= BusinessDate
      /\ m.until = 0 \/ BusinessDate < m.until
      /\ i \notin marks

Key(i) == Instruction(config, i).source
PortfolioKeys(c) ==
    {Instruction(c, i).source :
        i \in {j \in DOMAIN Data(c) : IsCandidate(c, OpeningMarks(c), j)}}
PartitionIndex(c, key) ==
    (Cardinality({k \in PortfolioKeys(c) : k < key}) \div c.partitions) + 1
PartitionKeys(c, w) == {k \in PortfolioKeys(c) : PartitionIndex(c, k) = w}

SortKey(i) == IF i = 0 THEN 0 ELSE 100 * Instruction(config, i).priority + i
RECURSIVE Sorted(_)
Sorted(s) ==
    IF s = {} THEN <<>>
    ELSE LET first == CHOOSE i \in s : \A j \in s : SortKey(i) <= SortKey(j)
         IN <<first>> \o Sorted(s \ {first})
InRange(w, key) ==
    IF config.name = "overlap" THEN w \in {1, 2}
    ELSE LET keys == PartitionKeys(config, w)
         IN /\ \E k \in keys : k <= key
            /\ \E k \in keys : k >= key
Duty(w) ==
    IF config.name = "overlap" THEN w \in {1, 2}
    ELSE IF PortfolioKeys(config) = {} THEN w = 1 ELSE PartitionKeys(config, w) /= {}
NewPage(w) ==
    Take(Sorted({i \in DOMAIN Data(config) :
        /\ IsCandidate(config, db.marks, i)
        /\ InRange(w, Key(i))
        /\ SortKey(i) > SortKey(worker[w].cursor)}), config.batch)

MonthIndex(y, m) == 12 * y + m
MonthDate(x, day) ==
    LET m == ((x - 1) % 12) + 1
        y == (x - 1) \div 12
    IN Date(y, m, Min(day, DaysIn(m)))
PeriodicDue(m) ==
    LET delta == BusinessDate - StartDate(m)
        years == m.frequency = "years"
        months == IF years THEN 12 ELSE 1
        first == MonthIndex(m.y, IF years THEN m.month ELSE m.m)
        anchor == IF MonthDate(first, m.day) < StartDate(m) THEN first + months ELSE first
        elapsed == MonthIndex(1, 4) - anchor
    IN CASE m.frequency = "days" -> (delta % m.interval) = 0
          [] m.frequency = "weeks" -> (delta % (7 * m.interval)) = 0
          [] OTHER -> /\ elapsed >= 0
                      /\ (elapsed % (m.interval * months)) = 0
                      /\ MonthDate(MonthIndex(1, 4), m.day) = BusinessDate
NeedsDues(m) ==
    /\ m.destination = SharedLoan
    /\ m.recurrence = "dues" \/ (m.amountKind = "dues" /\ PeriodicDue(m))
ConsistentBalance(t) == IF config.isolation = "RC" THEN db.balance ELSE t.snapshot.balance
PreparedAmount(w, i) ==
    LET m == Instruction(config, i)
        dues == IF NeedsDues(m)
                THEN Max(0, LoanDue(config) - ConsistentBalance(worker[w])[SharedLoan]) ELSE 0
        payable == IF m.recurrence = "dues" THEN dues > 0 /\ BusinessDate <= TenantDate(config)
                   ELSE PeriodicDue(m)
        amount == IF NeedsDues(m) /\ m.amountKind = "dues" THEN dues ELSE m.amount
    IN IF payable /\ amount > 0 THEN amount ELSE 0

Snapshot == [balance |-> db.balance, version |-> db.version, marks |-> db.marks]
NoBalanceChange == [a \in Accounts |-> NoAmount]
NoRead == [balance |-> NoAmount, version |-> NoAmount]
NoAttempt ==
    [id |-> 0, due |-> 0, moved |-> 0, source |-> NoRead, destination |-> NoRead,
     sourceAfterDebit |-> NoAmount, debit |-> 0, status |-> "success", lockConflict |-> FALSE]
Scratch(t) ==
    [t EXCEPT !.locks = {}, !.claims = {}, !.cash = NoBalanceChange,
              !.staged = <<>>, !.attempt = NoAttempt]
WorkerTemplate ==
    [phase |-> "done", mode |-> "chunk", cursor |-> 0, exhausted |-> FALSE,
     page |-> <<>>, prepared |-> <<>>, index |-> 1,
     snapshot |-> [balance |-> NoBalanceChange, version |-> NoBalanceChange, marks |-> {}],
     attempt |-> NoAttempt, locks |-> {}, claims |-> {}, cash |-> NoBalanceChange,
     staged |-> <<>>, failures |-> <<>>, resume |-> "fetch", seen |-> {},
     filtered |-> {}, first |-> <<>>, prepSkipped |-> {}, writeSkipped |-> {},
     recordMisses |-> {}, replayed |-> <<>>, conflict |-> {}, repeatConflict |-> {},
     cleanConflictReplay |-> {}, noop |-> {}, crossed |-> FALSE, aborted |-> "",
     rolledSiblings |-> {}, rollbackVisible |-> FALSE, denyDebit |-> {},
     fatalPrior |-> {}, fatalLeft |-> {}, overlappingRead |-> FALSE]

InitialWorker == [w \in Workers |-> WorkerTemplate]
StartWorker(w) ==
    [WorkerTemplate EXCEPT !.phase = IF Duty(w) THEN "fetch" ELSE "done", !.snapshot = Snapshot]

Update(w, t) == worker' = [worker EXCEPT ![w] = t]
KeepDBAndJob == UNCHANGED <<config, db, job>>
Committed(i) == Len(db.ledger[i]) > 0

Init ==
    /\ config \in Configs
    /\ db = InitialDB(config)
    /\ worker = InitialWorker
    /\ job = "manager"

Manager ==
    /\ job = "manager"
    /\ UNCHANGED <<config, db>>
    /\ IF config.fault = "manager"
       THEN /\ job' = "failed"
            /\ worker' = [worker EXCEPT ![1].aborted = "manager",
                            ![1].fatalLeft = DOMAIN Data(config)]
       ELSE /\ job' = "running"
            /\ worker' = [w \in Workers |-> StartWorker(w)]

IsFatalAt(w, point) ==
    /\ config.name = "fatal"
    /\ Committed(1)
    /\ CASE config.fault = "page" -> point = "fetch"
          [] config.fault = "transaction" -> point = "fetch"
          [] config.fault = "prepare" ->
                IF point = "prepare" /\ Len(worker[w].page) > 0
                THEN NeedsDues(Instruction(config, Head(worker[w].page))) ELSE FALSE
          [] config.fault = "flush" -> point = "flush"
          [] config.fault = "commit" -> point = "commit"
          [] config.fault = "replay" -> point = "replay"
          [] OTHER -> FALSE
Abort(w) ==
    /\ IsFatalAt(w, worker[w].phase)
    /\ LET clean == Scratch(worker[w])
       IN Update(w, [clean EXCEPT !.phase = "failed", !.aborted = config.fault,
                     !.failures = <<>>,
                     !.fatalPrior = {i \in DOMAIN Data(config) : Committed(i)},
                     !.fatalLeft = {i \in DOMAIN Data(config) : IsCandidate(config, db.marks, i)}])
    /\ KeepDBAndJob

Fetch(w) ==
    /\ worker[w].phase = "fetch"
    /\ ~IsFatalAt(w, "fetch")
    /\ LET t == worker[w]
           p == IF t.exhausted THEN <<>> ELSE NewPage(w)
           n == Len(p)
           boundary == ~t.exhausted /\ t.cursor /= 0 /\
                       (\E i \in t.seen : i \in db.marks \ OpeningMarks(config))
       IN IF n = 0
          THEN Update(w, [t EXCEPT !.phase = "done", !.crossed = @ \/ boundary])
          ELSE Update(w, [t EXCEPT !.phase = "prepare", !.snapshot = Snapshot,
                            !.page = p, !.cursor = p[n], !.exhausted = n < config.batch,
                            !.mode = "chunk", !.prepared = <<>>, !.index = 1,
                            !.crossed = @ \/ boundary])
    /\ KeepDBAndJob

ProblemInPrepare(i) == config.name = "order" /\ i = 7
SkipItem(i, cause) == [id |-> i, cause |-> cause]
Process(w) ==
    /\ worker[w].phase = "prepare"
    /\ ~IsFatalAt(w, "prepare")
    /\ LET t == worker[w]
           i == Head(t.page)
           skipped == ProblemInPrepare(i)
           amount == IF skipped THEN 0 ELSE PreparedAmount(w, i)
           rest == Tail(t.page)
           due == IF amount > 0 THEN Append(t.prepared, [id |-> i, amount |-> amount])
                  ELSE t.prepared
           phase == IF Len(rest) > 0 THEN "prepare"
                    ELSE IF Len(due) > 0 THEN "write" ELSE "commit"
       IN Update(w, [t EXCEPT !.phase = phase, !.page = rest, !.seen = @ \cup {i},
                      !.prepared = due,
                      !.filtered = IF ~skipped /\ amount = 0 THEN @ \cup {i} ELSE @,
                      !.failures = IF skipped THEN Append(@, SkipItem(i, "query-timeout")) ELSE @,
                      !.prepSkipped = IF skipped THEN @ \cup {i} ELSE @])
    /\ KeepDBAndJob

ReadAccount(t, a, lockCurrent) ==
    IF t.cash[a] /= NoAmount THEN [balance |-> t.cash[a], version |-> db.version[a]]
    ELSE LET source == IF lockCurrent \/ config.isolation = "RC" THEN Snapshot ELSE t.snapshot
         IN [balance |-> source.balance[a], version |-> source.version[a]]
ActualAmount(m, due, account) ==
    IF m.partial /\ m.source \in Savings
    THEN IF due + Fee(config, m.source, due) <= account.balance THEN due
         ELSE LET coverable == account.balance - Fee(config, m.source, account.balance)
              IN IF coverable > 0 /\ coverable < due THEN coverable ELSE due
    ELSE due
BeginWrite(w) ==
    /\ worker[w].phase = "write"
    /\ LET t == IF worker[w].mode = "replay"
                 THEN [worker[w] EXCEPT !.snapshot = Snapshot] ELSE worker[w]
           row == t.prepared[t.index]
           m == Instruction(config, row.id)
           source == IF m.partial /\ m.source \in Savings
                     THEN ReadAccount(t, m.source, FALSE) ELSE NoRead
           moved == ActualAmount(m, row.amount, source)
           attempt == [NoAttempt EXCEPT !.id = row.id, !.due = row.amount, !.source = source,
                         !.moved = moved, !.status = IF moved < row.amount THEN "partial" ELSE "success"]
       IN Update(w, [t EXCEPT !.phase = "claim", !.attempt = attempt,
                       !.first = IF row.id \in Elements(@) THEN @ ELSE Append(@, row.id),
                       !.replayed = IF t.mode = "replay" THEN Append(@, row.id) ELSE @])
    /\ KeepDBAndJob

NextItem(t) ==
    IF t.mode = "replay" \/ t.index = Len(t.prepared)
    THEN [t EXCEPT !.phase = "commit"]
    ELSE [t EXCEPT !.phase = "write", !.index = @ + 1]
Transfer(i, a, z, debit, credit, status) ==
    [instruction |-> i, source |-> a, destination |-> z, debit |-> debit,
     credit |-> credit, status |-> status]

ResolveFailure(t, i, reason) ==
    LET clean == Scratch(t)
        transformed ==
            [clean EXCEPT !.conflict = IF reason \in ConflictCauses /\ t.mode = "chunk"
                                        THEN @ \cup {i} ELSE @,
              !.repeatConflict = IF reason \in ConflictCauses /\ t.mode = "replay"
                                THEN @ \cup {i} ELSE @,
              !.denyDebit = IF reason = "deposit-denied" /\ t.attempt.sourceAfterDebit >= 0
                            THEN @ \cup {i} ELSE @]
        ids == {row.instruction : row \in Elements(t.staged)}
    IN IF t.mode = "chunk"
       THEN [transformed EXCEPT !.mode = "replay", !.index = 1,
                !.rolledSiblings = @ \cup ids,
                !.rollbackVisible = @ \/ (\E id \in ids : Committed(id)),
                !.phase = IF Len(t.failures) > 0 THEN "record" ELSE "replay", !.resume = "replay"]
       ELSE [transformed EXCEPT !.writeSkipped = @ \cup {i},
                 !.failures = <<SkipItem(i, reason)>>,
                 !.phase = "record", !.index = @ + 1,
                 !.resume = IF t.index < Len(t.prepared) THEN "replay" ELSE "fetch"]

Claim(w) ==
    /\ worker[w].phase = "claim"
    /\ LET t == worker[w]
           i == t.attempt.id
       IN /\ \A v \in Workers \ {w} : i \notin worker[v].claims
          /\ IF config.isolation = "RR-MVCC" /\ i \in db.marks \ t.snapshot.marks
             THEN Update(w, ResolveFailure(t, i, "serialization"))
             ELSE IF i \in db.marks \cup t.claims
                  THEN Update(w, NextItem([t EXCEPT !.noop = @ \cup {i}]))
                  ELSE Update(w, [t EXCEPT !.phase = "load", !.claims = @ \cup {i}])
    /\ KeepDBAndJob

UsesSavingsLock(m) == m.source \in Savings /\ m.destination \in Savings
Busy(w, accounts) == \E v \in Workers \ {w} : worker[v].locks \cap accounts /= {}
ReadVersionMismatch(t, a, observed) == a \notin t.locks /\ observed.version /= db.version[a]
SharesOpenTarget(w, target) ==
    \E v \in Workers \ {w} :
       /\ worker[v].phase = "flush"
       /\ Instruction(config, worker[v].attempt.id).destination = target

LoadAndDebit(w) ==
    /\ worker[w].phase = "load"
    /\ LET t == worker[w]
           x == t.attempt
           m == Instruction(config, x.id)
           locked == UsesSavingsLock(m)
           affected == {m.source, m.destination}
           source == IF x.source /= NoRead THEN x.source ELSE ReadAccount(t, m.source, locked)
           destination == ReadAccount(t, m.destination, locked)
           debit == x.moved + Fee(config, m.source, x.moved)
           snapshotLockConflict == locked /\ config.isolation = "RR-MVCC" /\
               (\E a \in affected \ t.locks : t.snapshot.version[a] /= db.version[a])
           staleBeforeLock == locked /\ ReadVersionMismatch(t, m.source, source)
           locks == IF locked /\ ~snapshotLockConflict /\ ~staleBeforeLock
                    THEN t.locks \cup affected ELSE t.locks
           afterDebit == IF source.balance >= debit THEN source.balance - debit ELSE NoAmount
           attempt == [x EXCEPT !.source = source, !.destination = destination,
                         !.debit = debit, !.sourceAfterDebit = afterDebit,
                         !.lockConflict = snapshotLockConflict]
       IN /\ ~locked \/ ~Busy(w, affected)
          /\ Update(w, [t EXCEPT !.phase = "flush", !.attempt = attempt, !.locks = locks,
                         !.overlappingRead = @ \/ SharesOpenTarget(w, m.destination)])
    /\ KeepDBAndJob

Flush(w) ==
    /\ worker[w].phase = "flush"
    /\ ~IsFatalAt(w, "flush")
    /\ LET t == worker[w]
           x == t.attempt
           m == Instruction(config, x.id)
           affected == {m.source, m.destination}
           stale == ReadVersionMismatch(t, m.source, x.source)
                    \/ ReadVersionMismatch(t, m.destination, x.destination)
           reason == CASE x.lockConflict \/ (stale /\ config.isolation = "RR-MVCC") -> "serialization"
                        [] stale -> "optimistic"
                        [] x.sourceAfterDebit = NoAmount -> "insufficient"
                        [] m.destination = DeniedSavings -> "deposit-denied"
                        [] m.destination = SharedLoan /\ x.destination.balance >= LoanCapacity(config) -> "loan-closed"
                        [] OTHER -> ""
           moved == Transfer(x.id, m.source, m.destination, x.debit, x.moved, x.status)
       IN /\ ~Busy(w, affected)
          /\ IF reason /= ""
             THEN Update(w, ResolveFailure(t, x.id, reason))
             ELSE Update(w, NextItem([t EXCEPT !.staged = Append(@, moved),
                         !.cash[m.source] = x.sourceAfterDebit,
                         !.cash[m.destination] = x.destination.balance + x.moved,
                         !.locks = @ \cup affected,
                         !.cleanConflictReplay = IF t.mode = "replay" /\ x.id \in t.conflict
                                                  THEN @ \cup {x.id} ELSE @]))
    /\ KeepDBAndJob

Commit(w) ==
    /\ worker[w].phase = "commit"
    /\ ~IsFatalAt(w, "commit")
    /\ LET t == worker[w]
           clean == Scratch(t)
           resume == IF t.mode = "replay" /\ t.index < Len(t.prepared) THEN "replay" ELSE "fetch"
           entries == Elements(t.staged)
       IN /\ db' =
             [db EXCEPT
               !.balance = [a \in Accounts |-> IF t.cash[a] /= NoAmount THEN t.cash[a] ELSE db.balance[a]],
               !.version = [a \in Accounts |-> db.version[a] +
                         Cardinality({e \in entries : a \in {e.source, e.destination}})],
               !.ledger = [i \in Ids |-> db.ledger[i] \o SelectSeq(t.staged, LAMBDA row: row.instruction = i)],
               !.marks = @ \cup t.claims,
               !.history = [i \in Ids |-> db.history[i] \o
                            [k \in DOMAIN SelectSeq(t.staged, LAMBDA row: row.instruction = i) |->
                                LET row == SelectSeq(t.staged, LAMBDA r: r.instruction = i)[k]
                                IN Record(i, row.credit, row.status, "", ExecutionStamp(config), FALSE)]]]
          /\ Update(w, [clean EXCEPT !.phase = IF Len(t.failures) > 0 THEN "record" ELSE resume,
                                      !.resume = resume,
                                      !.index = IF t.mode = "replay" THEN @ + 1 ELSE @])
    /\ UNCHANGED <<config, job>>

Replay(w) ==
    /\ worker[w].phase = "replay"
    /\ ~IsFatalAt(w, "replay")
    /\ Update(w, [worker[w] EXCEPT !.phase = "write"])
    /\ KeepDBAndJob

FailureHistory(w) ==
    /\ worker[w].phase = "record"
    /\ LET t == worker[w]
           f == Head(t.failures)
           rest == Tail(t.failures)
           unavailable == config.historyFailure /\ f.id = 2
       IN /\ IF unavailable THEN UNCHANGED db
             ELSE db' = [db EXCEPT !.history[f.id] =
                           Append(@, Record(f.id, 0, "failed", f.cause, ExecutionStamp(config), FALSE))]
          /\ Update(w, [t EXCEPT !.phase = IF Len(rest) > 0 THEN "record" ELSE t.resume,
                       !.failures = rest,
                       !.recordMisses = IF unavailable THEN @ \cup {f.id} ELSE @])
    /\ UNCHANGED <<config, job>>

Work(w) ==
    \/ Abort(w)
    \/ Fetch(w)
    \/ Process(w)
    \/ BeginWrite(w)
    \/ Claim(w)
    \/ LoadAndDebit(w)
    \/ Flush(w)
    \/ Commit(w)
    \/ Replay(w)
    \/ FailureHistory(w)

Finish ==
    /\ \A w \in Workers : worker[w].phase \in Terminal
    /\ job' = IF \E w \in Workers : worker[w].phase = "failed" THEN "failed" ELSE "completed"
    /\ UNCHANGED <<config, db, worker>>

Next ==
    \/ Manager
    \/ /\ job = "running"
       /\ (Finish \/ \E w \in Workers : Work(w))
    \/ /\ job \in {"completed", "failed"}
       /\ UNCHANGED vars

Money == 0..100
MaybeMoney == Money \cup {NoAmount}
BalanceView == [balance : MaybeMoney, version : MaybeMoney]
HistoryRow ==
    [instruction : Ids, amount : Money, status : Successes \cup {"failed"},
     cause : Causes \cup {""}, time : {ExecutionStamp(config), ExecutionStamp(config) - 30 * 24, ExecutionStamp(config) - 1},
     previous : BOOLEAN]
TransferRow ==
    [instruction : Ids, source : Accounts, destination : Accounts, debit : Money,
     credit : Money, status : Successes]
DueRow == [id : Ids, amount : Money]
SkipRow == [id : Ids, cause : Causes]
AttemptRow ==
    [id : Ids \cup {0}, due : Money, moved : Money, source : BalanceView,
     destination : BalanceView, sourceAfterDebit : MaybeMoney, debit : Money, status : Successes,
     lockConflict : BOOLEAN]
Database ==
    [balance : [Accounts -> Money], version : [Accounts -> Money], marks : SUBSET Ids,
     ledger : [Ids -> Seq(TransferRow)], history : [Ids -> Seq(HistoryRow)]]
Worker ==
    [phase : Phases, mode : {"chunk", "replay"}, cursor : Ids \cup {0}, exhausted : BOOLEAN,
     page : Seq(Ids), prepared : Seq(DueRow), index : 1..14,
     snapshot : [balance : [Accounts -> MaybeMoney], version : [Accounts -> MaybeMoney],
                 marks : SUBSET Ids],
     attempt : AttemptRow, locks : SUBSET Accounts, claims : SUBSET Ids,
     cash : [Accounts -> MaybeMoney], staged : Seq(TransferRow), failures : Seq(SkipRow),
     resume : {"fetch", "replay"}, seen : SUBSET Ids, filtered : SUBSET Ids, first : Seq(Ids),
     prepSkipped : SUBSET Ids, writeSkipped : SUBSET Ids, recordMisses : SUBSET Ids,
     replayed : Seq(Ids), conflict : SUBSET Ids, repeatConflict : SUBSET Ids,
     cleanConflictReplay : SUBSET Ids, noop : SUBSET Ids, crossed : BOOLEAN,
     aborted : Faults \cup {""}, rolledSiblings : SUBSET Ids, rollbackVisible : BOOLEAN,
     denyDebit : SUBSET Ids, fatalPrior : SUBSET Ids, fatalLeft : SUBSET Ids,
     overlappingRead : BOOLEAN]
TypeOK ==
    /\ config \in Configs
    /\ db \in Database
    /\ worker \in [Workers -> Worker]
    /\ job \in {"manager", "running", "completed", "failed"}
    /\ \A w \in Workers :
          /\ Len(worker[w].page) <= Cardinality(Ids)
          /\ Len(worker[w].prepared) <= Cardinality(Ids)
          /\ Len(worker[w].staged) <= Cardinality(Ids)
          /\ Len(worker[w].first) <= Cardinality(Ids)
          /\ Len(worker[w].replayed) <= Cardinality(Ids)
          /\ Len(worker[w].failures) <= Cardinality(Ids)
    /\ \A i \in Ids : Len(db.ledger[i]) <= 2 /\ Len(db.history[i]) <= 3

Finished == job \in {"completed", "failed"}
ProjectSource(s, a) == SelectSeq(s, LAMBDA i: Instruction(config, i).source = a)
Seen == UNION {worker[w].seen : w \in Workers}
First == UNION {Elements(worker[w].first) : w \in Workers}
Filtered == UNION {worker[w].filtered : w \in Workers}
PrepSkipped == UNION {worker[w].prepSkipped : w \in Workers}
WriteSkipped == UNION {worker[w].writeSkipped : w \in Workers}
Misses == UNION {worker[w].recordMisses : w \in Workers}
Conflicts == UNION {worker[w].conflict : w \in Workers}
Repeated == UNION {worker[w].repeatConflict : w \in Workers}
Noop == UNION {worker[w].noop : w \in Workers}
ObservedFault == (UNION {{worker[w].aborted} : w \in Workers}) \ {""}
CurrentHistory(i) == SelectSeq(db.history[i], LAMBDA h: ~h.previous)
CurrentFailed(i) == SelectSeq(CurrentHistory(i), LAMBDA h: h.status = "failed")
CurrentSuccess(i) == SelectSeq(CurrentHistory(i), LAMBDA h: h.status \in Successes)
FinanciallyUntouched(i) == /\ ~Committed(i)
                           /\ i \notin db.marks \ OpeningMarks(config)
FailedRowIs(i, cause) ==
    /\ Len(CurrentFailed(i)) = 1
    /\ LET h == CurrentFailed(i)[1]
       IN /\ h.instruction = i
          /\ h.amount = 0
          /\ IF cause = "" THEN h.cause \in Causes ELSE h.cause = cause
ConflictFailureRow(i) == \E cause \in ConflictCauses : FailedRowIs(i, cause)
EntryIs(i, source, destination, debit, credit, status) ==
    db.ledger[i] = <<Transfer(i, source, destination, debit, credit, status)>>
RECURSIVE Sum(_)
Sum(values) == IF Len(values) = 0 THEN 0 ELSE Head(values) + Sum(Tail(values))
RECURSIVE AllEntries(_)
AllEntries(i) == IF i = 0 THEN <<>> ELSE AllEntries(i - 1) \o db.ledger[i]
Inflow(a) == Sum([k \in DOMAIN AllEntries(13) |->
                        LET t == AllEntries(13)[k] IN IF t.destination = a THEN t.credit ELSE 0])
Outflow(a) == Sum([k \in DOMAIN AllEntries(13) |->
                        LET t == AllEntries(13)[k] IN IF t.source = a THEN t.debit ELSE 0])

InReferenceOrder(attempted, expected) ==
    attempted = SelectSeq(expected, LAMBDA id: id \in Elements(attempted))

PriorityNotObserved ==
    ~(config.name = "order" /\ Finished)
PriorityBySource ==
    config.name \in {"order", "ties"} =>
        \A w \in Workers :
            /\ Prefix(ProjectSource(worker[w].first, A), <<2, 3, 4, 1>>)
            /\ Prefix(ProjectSource(worker[w].first, B), <<6, 8>>)
            /\ InReferenceOrder(ProjectSource(worker[w].replayed, A), <<2, 3, 4, 1>>)
            /\ InReferenceOrder(ProjectSource(worker[w].replayed, B), <<6, 8>>)

TieFundsNotObserved == ~(config.name = "ties" /\ Finished)
PriorityTieDecidesFunding ==
    config.name = "ties" /\ Finished =>
        /\ job = "completed"
        /\ EntryIs(2, A, SharedSavings, 7, 7, "success")
        /\ FinanciallyUntouched(3)
        /\ FailedRowIs(3, "insufficient")
        /\ EntryIs(4, A, SharedSavings, 3, 3, "success")
        /\ FinanciallyUntouched(1)
        /\ db.balance[A] = 0

ShrinkPageNotObserved ==
    ~(config.name = "order" /\ Finished /\ (\E w \in Workers : worker[w].crossed))
CoverageAfterShrink ==
    config.name = "order" /\ Finished /\ (\E w \in Workers : worker[w].crossed) =>
        /\ job = "completed"
        /\ Seen = 1..8
        /\ First = {1, 2, 3, 4, 6, 8}

OrderFundsNotObserved == ~(config.name = "order" /\ Finished)
OrderFunds ==
    config.name = "order" /\ Finished =>
        /\ job = "completed"
        /\ First = {1, 2, 3, 4, 6, 8}
        /\ EntryIs(2, A, SharedSavings, 8, 7, "success")
        /\ EntryIs(3, A, SharedSavings, 8, 7, "success")
        /\ EntryIs(4, A, SharedSavings, 6, 5, "partial")
        /\ FinanciallyUntouched(1)
        /\ EntryIs(6, B, SharedSavings, 3, 3, "success")
        /\ EntryIs(8, B, SharedSavings, 6, 6, "success")
        /\ db.balance[A] = 0
        /\ db.balance[B] = 1
        /\ db.balance[SharedSavings] = 28

FiltersNotObserved == ~(config.name = "order" /\ Finished)
CandidateFilters ==
    config.name = "order" /\ Finished =>
        /\ Seen = 1..8
        /\ Filtered = {5}
        /\ \A i \in {5, 9, 10, 11, 12} :
                /\ FinanciallyUntouched(i)
                /\ CurrentHistory(i) = <<>>
        /\ db.history[10] = OpeningHistory(config, 10)
        /\ 10 \in db.marks

BatchRollbackOccurred == \E w \in Workers : worker[w].rolledSiblings /= {}
BatchRollbackNotObserved == ~(config.name = "batch" /\ BatchRollbackOccurred)
RollbackDiscardsSiblingWrites ==
    ~(\E w \in Workers : worker[w].rollbackVisible)

SuccessfulReplayNotObserved ==
    ~(config.name = "batch" /\ Finished /\ BatchRollbackOccurred)
ReplayKeepsSuccessfulSiblings ==
    config.name = "batch" /\ Finished /\ BatchRollbackOccurred =>
        /\ job = "completed"
        /\ EntryIs(1, A, SharedSavings, 5, 4, "success")
        /\ EntryIs(3, A, SharedSavings, 15, 14, "partial")
        /\ db.balance[A] = 0
        /\ db.balance[SharedSavings] = 18
        /\ db.balance[DeniedSavings] = 0
        /\ 1 \in Elements(worker[1].replayed)
        /\ 3 \in Elements(worker[1].replayed)

TransferNotObserved ==
    ~(\E i \in Ids : Committed(i))
CommittedTransferEffects ==
    /\ \A a \in Accounts : db.balance[a] = InitialBalance(config, a) + Inflow(a) - Outflow(a)
    /\ db.marks = OpeningMarks(config) \cup {i \in Ids : Committed(i)}
    /\ \A i \in Ids :
           /\ Len(db.ledger[i]) <= 1
           /\ Len(db.ledger[i]) = Len(CurrentSuccess(i))
           /\ \A k \in DOMAIN db.ledger[i] :
                LET t == db.ledger[i][k]
                    h == CurrentSuccess(i)[k]
                    m == Instruction(config, i)
                IN /\ t.instruction = i
                   /\ t.source = m.source
                   /\ t.destination = m.destination
                   /\ t.credit > 0
                   /\ t.debit = t.credit + Fee(config, t.source, t.credit)
                   /\ h.instruction = i
                   /\ h.status = t.status
                   /\ h.amount = t.credit
                   /\ h.cause = ""

PreparationSkipNotObserved == ~(config.name = "order" /\ Finished)
PreparationFailure ==
    config.name = "order" /\ Finished =>
        /\ 7 \in PrepSkipped
        /\ 7 \notin First
        /\ FinanciallyUntouched(7)
        /\ FailedRowIs(7, "query-timeout")

WriteSkipNotObserved ==
    ~(config.name = "batch" /\ Finished /\ ~config.historyFailure)
ReplayWriteFailure ==
    config.name = "batch" /\ Finished /\ ~config.historyFailure =>
        /\ job = "completed"
        /\ {2, 4} \subseteq WriteSkipped
        /\ 2 \in worker[1].denyDebit
        /\ FinanciallyUntouched(2)
        /\ FinanciallyUntouched(4)
        /\ FailedRowIs(2, "deposit-denied")
        /\ FailedRowIs(4, "insufficient")
        /\ db.balance[DeniedSavings] = 0

HistoryUnavailableNotObserved == ~(config.historyFailure /\ Finished)
FailureRecordingIsolated ==
    config.historyFailure /\ Finished =>
        /\ job = "completed"
        /\ {2, 4} \subseteq WriteSkipped
        /\ Misses = {2}
        /\ FinanciallyUntouched(2)
        /\ CurrentHistory(2) = <<>>
        /\ FailedRowIs(4, "insufficient")
        /\ EntryIs(3, A, SharedSavings, 15, 14, "partial")

HistoryNotObserved ==
    ~(job = "completed" /\ config.name = "order")
TenantExecutionTime ==
    \A i \in Ids :
        \A h \in Elements(CurrentHistory(i)) : h.time = ExpectedStamp(config)

ManySkipsNotObserved == ~(config.name = "many" /\ Finished)
ContinuesAfterManyFailures ==
    config.name = "many" /\ Finished =>
        /\ job = "completed"
        /\ WriteSkipped = 1..12
        /\ \A i \in 1..12 : FinanciallyUntouched(i) /\ FailedRowIs(i, "insufficient")
        /\ EntryIs(13, A, SharedSavings, 1, 1, "success")

SharedSavingsNotObserved ==
    ~(config.name = "savings-race" /\ Finished)
SavingsSerializationNotObserved ==
    ~(config.name = "savings-race" /\ config.isolation = "RR-MVCC" /\ Finished /\ Conflicts /= {})
SharedLoanNotObserved ==
    ~(config.name = "loan-race" /\ Finished /\ (\E w \in Workers : worker[w].overlappingRead))
SharedDestinationEffects ==
    config.name \in {"loan-race", "savings-race"} /\ Finished =>
        LET target == IF config.name = "loan-race" THEN SharedLoan ELSE SharedSavings
            instructions == DOMAIN Data(config)
            payers == {Instruction(config, i).source : i \in {j \in instructions : Committed(j)}}
            actual == Sum([i \in instructions |-> IF Committed(i) THEN db.ledger[i][1].credit ELSE 0])
            history == Sum([i \in instructions |-> IF Len(CurrentSuccess(i)) = 1
                                          THEN CurrentSuccess(i)[1].amount ELSE 0])
        IN /\ job = "completed"
           /\ Cardinality(payers) >= 2
           /\ db.balance[target] - InitialBalance(config, target) = actual
           /\ actual = history
           /\ \A i \in instructions :
                IF Committed(i) THEN i \in db.marks
                ELSE /\ FinanciallyUntouched(i)
                     /\ ConflictFailureRow(i)

FirstConflictNotObserved == ~(Finished /\ Conflicts /= {})
ConflictGetsOneReplay ==
    Finished /\ job = "completed" =>
        \A w \in Workers :
            \A i \in worker[w].conflict :
                Len(SelectSeq(worker[w].replayed, LAMBDA id: id = i)) = 1

RepeatConflictNotObserved == ~(Finished /\ (Repeated \cap Conflicts) /= {})
ReplayConflictIsIsolated ==
    Finished /\ job = "completed" =>
        \A i \in Repeated : FinanciallyUntouched(i) /\ ConflictFailureRow(i)

FreshReplayNotObserved ==
    ~(Finished /\ (\E w \in Workers : worker[w].cleanConflictReplay /= {}))
ConflictReplayKeepsWrites ==
    Finished /\ job = "completed" =>
        \A w \in Workers :
            \A i \in worker[w].cleanConflictReplay :
                /\ Committed(i)
                /\ Len(CurrentSuccess(i)) = 1
                /\ CurrentFailed(i) = <<>>

ChainNotObserved == ~(config.name = "chain" /\ Finished)
ChainBalances ==
    config.name = "chain" /\ Finished =>
        /\ job = "completed"
        /\ EntryIs(1, A, B, 3, 3, "success")
        /\ (EntryIs(2, B, SharedSavings, 4, 4, "partial")
            \/ EntryIs(2, B, SharedSavings, 7, 7, "partial"))
        /\ db.balance[B] \in {0, 3}

DuesNotObserved == ~(config.name = "dues" /\ Finished)
DuesPreparation ==
    config.name = "dues" /\ Finished =>
        /\ job = "completed"
        /\ EntryIs(1, A, SharedLoan, 2, 2, "success")
        /\ IF config.batch = 1
           THEN /\ EntryIs(2, A, SharedLoan, 4, 4, "success")
                /\ Filtered = {3, 4}
                /\ db.balance[SharedLoan] = 6
           ELSE /\ EntryIs(2, A, SharedLoan, 6, 6, "success")
                /\ EntryIs(3, A, SharedLoan, 6, 6, "success")
                /\ IF config.batch = 3 THEN /\ Filtered = {4}
                                             /\ db.balance[SharedLoan] = 14
                   ELSE /\ EntryIs(4, A, SharedLoan, 3, 3, "success")
                        /\ db.balance[SharedLoan] = 17

DuesClockNotObserved == ~(config.name = "dues-clock" /\ Finished)
DuesUseBusinessAndTenantDates ==
    config.name = "dues-clock" /\ Finished =>
        /\ job = "completed"
        /\ Filtered = {1, 3, 4}
        /\ EntryIs(2, A, SharedLoan, 6, 6, "success")
        /\ db.balance[SharedLoan] = 6
        /\ CurrentSuccess(2)[1].time = Date(1, 4, 29) * 24 + 16

PercentFeeNotObserved == ~(config.name = "fee" /\ Finished)
PercentFeeLeavesRoom ==
    config.name = "fee" /\ Finished =>
        /\ job = "completed"
        /\ EntryIs(1, A, SharedSavings, 15, 12, "partial")
        /\ db.balance[A] = 1
        /\ db.balance[SharedSavings] = 12

DuplicateClaimNotObserved ==
    ~(config.name = "overlap" /\ Finished /\ \A w \in {1, 2} : 1 \in worker[w].seen)
ClaimsAreExclusive ==
    config.name = "overlap" /\ Finished =>
        /\ job = "completed"
        /\ EntryIs(1, A, SharedSavings, 2, 2, "success")
        /\ Len(CurrentSuccess(1)) = 1
        /\ IF \A w \in {1, 2} : 1 \in worker[w].seen THEN Noop = {1} ELSE TRUE

EmptyInputNotObserved == ~(config.name = "empty" /\ Finished)
EmptyInputCompletes ==
    config.name = "empty" /\ Finished =>
        /\ job = "completed"
        /\ First = {}
        /\ db = InitialDB(config)

ManagerFailureNotObserved == ~(Finished /\ "manager" \in ObservedFault)
ReadFailureNotObserved == ~(Finished /\ "page" \in ObservedFault)
TransactionFailureNotObserved == ~(Finished /\ "transaction" \in ObservedFault)
PrepareOutageNotObserved == ~(Finished /\ "prepare" \in ObservedFault)
FlushOutageNotObserved == ~(Finished /\ "flush" \in ObservedFault)
CommitOutageNotObserved == ~(Finished /\ "commit" \in ObservedFault)
ReplayOutageNotObserved == ~(Finished /\ "replay" \in ObservedFault)
PreservedCommittedPrefix ==
    /\ EntryIs(1, A, SharedSavings, 2, 2, "success")
    /\ EntryIs(2, A, SharedSavings, 2, 2, "success")
    /\ \A i \in {1, 2} : /\ i \in db.marks
                         /\ Len(CurrentSuccess(i)) = 1
    /\ db.balance[A] = 16
    /\ db.balance[SharedSavings] = 4
    /\ db.balance[SharedLoan] = 0
FatalOutcome ==
    config.name = "fatal" /\ Finished =>
        /\ job = "failed"
        /\ ObservedFault = {config.fault}
        /\ IF config.fault = "manager"
           THEN /\ db = InitialDB(config)
                /\ \A i \in 1..4 : IsCandidate(config, db.marks, i)
           ELSE /\ PreservedCommittedPrefix
                /\ worker[1].fatalPrior = {1, 2}
                /\ worker[1].fatalLeft = {3, 4}
                /\ \A i \in {3, 4} :
                        /\ IsCandidate(config, db.marks, i)
                        /\ FinanciallyUntouched(i)
                        /\ CurrentHistory(i) = <<>>

=============================================================================
