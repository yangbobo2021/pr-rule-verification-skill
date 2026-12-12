---- MODULE Model ----
EXTENDS Integers, Sequences, FiniteSets

Modes == {"ordinary", "one-write-error", "two-write-errors", "prepare-error",
          "history-down", "many-errors", "conflict", "read-down", "prepare-down",
          "write-down", "empty"}
Workers == 1..2
Accounts == 1..3
Target == 3
AllIds == 1..13
Reasons == {"insufficient", "validation", "loan-dues", "conflict"}
FatalReasons == {"page", "db-prepare", "db-write"}
BusinessDate == 7
UtcDay == 8
UtcMinute == 1200
VARIABLES input, workers, db, observed
vars == <<input, workers, db, observed>>

Ids == CASE input.mode = "empty" -> {}
         [] input.mode = "many-errors" -> AllIds
         [] OTHER -> 1..6
Source(i) == IF input.mode = "many-errors" \/ i \in {1,2,4} THEN 1 ELSE 2
Priority(i) == IF input.mode = "many-errors" THEN 1
               ELSE CASE i \in {2,4} -> 1 [] i = 3 -> 3 [] OTHER -> 4
Requested(i) == IF input.mode = "many-errors" THEN 1
                ELSE CASE i \in {2,4} -> 3 [] i = 3 -> 2 [] OTHER -> 1
CanPartial(i) == input.mode # "many-errors" /\ i = 4
SqlKey(i) == Priority(i) * 100 + i
Worker(i) == IF input.partitionSize = 2 THEN 1 ELSE Source(i)
Filtered(i) == i = 6 /\ input.mode \notin {"many-errors", "prepare-error", "history-down", "prepare-down"}
PreparationError(i) == IF (input.mode = "many-errors" /\ i < 13)
                            \/ (input.mode \in {"prepare-error", "history-down"} /\ i = 6)
                       THEN "loan-dues" ELSE ""
PreparationFatal(i) == input.mode = "prepare-down" /\ i = 6
FailureHistoryAvailable == input.mode # "history-down"
InitialBalance == [a \in Accounts |-> IF a = Target THEN 10 ELSE 5]
ZeroAmounts == [i \in AllIds |-> 0]
ZeroReasons == [i \in AllIds |-> ""]
EmptySequences == [i \in AllIds |-> <<>>]
EmptyWorker == [phase |-> "fill", cursor |-> 0, page |-> <<>>, exhausted |-> FALSE,
                raw |-> <<>>, prepared |-> <<>>, index |-> 1, pending |-> <<>>,
                resume |-> "batch", nextPhase |-> "fill", fatal |-> "", lock |-> FALSE,
                debit |-> ZeroAmounts, credit |-> ZeroAmounts, receipts |-> EmptySequences,
                claimed |-> {}]
EmptyDb == [balance |-> InitialBalance, debit |-> ZeroAmounts, credit |-> ZeroAmounts,
            lastRun |-> ZeroAmounts, history |-> EmptySequences]

Init ==
    /\ input \in [mode: Modes, partitionSize: {1,2}, chunkSize: {1,2,4}, tzMinutes: {0,480}]
    /\ workers = [w \in Workers |-> IF w = 2 /\ (input.partitionSize = 2 \/ input.mode \in {"many-errors", "empty"})
                                    THEN [EmptyWorker EXCEPT !.phase = "done"] ELSE EmptyWorker]
    /\ db = EmptyDb
    /\ observed = [batchOrder |-> [w \in Workers |-> <<>>], replayCount |-> ZeroAmounts,
                   batchError |-> ZeroReasons, skipped |-> ZeroReasons, rolled |-> {},
                   needsReplay |-> {}, replayOrder |-> [w \in Workers |-> <<>>],
                   crossPage |-> FALSE, waiting |-> FALSE, beforeFatal |-> {}]

RECURSIVE Sum(_, _), Page(_, _)
Sum(f, ids) ==
    IF ids = {} THEN 0 ELSE
        LET i == CHOOSE j \in ids : TRUE IN f[i] + Sum(f, ids \ {i})
Page(ids, limit) ==
    IF ids = {} \/ limit = 0 THEN <<>> ELSE
        LET i == CHOOSE j \in ids : \A k \in ids : SqlKey(j) <= SqlKey(k)
        IN <<i>> \o Page(ids \ {i}, limit - 1)

SeqSet(seq) == {seq[k] : k \in 1..Len(seq)}
Committed == {i \in Ids : db.lastRun[i] = BusinessDate}
DueForNextRun == {i \in Ids : db.lastRun[i] # BusinessDate}
AllTerminal == \A w \in Workers : workers[w].phase \in {"done", "failed"}
JobFailed == AllTerminal /\ \E w \in Workers : workers[w].phase = "failed"
JobSucceeded == AllTerminal /\ \A w \in Workers : workers[w].phase = "done"

Timestamp == LET local == UtcMinute + input.tzMinutes
             IN <<UtcDay + (local \div 1440), local % 1440>>
ExpectedTenantTime == IF input.tzMinutes = 0 THEN <<8,1200>> ELSE <<9,240>>
Receipt(id, status, amount, reason) ==
    [id |-> id, status |-> status, amount |-> amount, reason |-> reason, time |-> Timestamp]
ClearTransaction(r) ==
    [r EXCEPT !.lock = FALSE, !.debit = ZeroAmounts, !.credit = ZeroAmounts,
     !.receipts = EmptySequences, !.claimed = {}]
SaveFatal(w, cause) ==
    /\ workers' = [workers EXCEPT ![w] = [ClearTransaction(@) EXCEPT
                     !.phase = "after", !.nextPhase = "failed", !.fatal = cause]]
    /\ observed' = [observed EXCEPT !.beforeFatal = @ \cup Committed]
    /\ UNCHANGED <<input, db>>

Fetch(w) ==
    LET r == workers[w]
        candidates == {i \in DueForNextRun : Worker(i) = w /\ SqlKey(i) > r.cursor}
        page == Page(candidates, input.chunkSize)
    IN /\ r.phase = "fill" /\ r.page = <<>> /\ ~r.exhausted /\ Len(r.raw) < input.chunkSize
       /\ workers' = [workers EXCEPT ![w].page = page,
                       ![w].cursor = IF page = <<>> THEN @ ELSE SqlKey(page[Len(page)]),
                       ![w].exhausted = Len(page) < input.chunkSize]
       /\ observed' = [observed EXCEPT !.crossPage =
            @ \/ (page # <<>> /\ r.cursor # 0 /\ \E i \in Committed : Worker(i) = w)]
       /\ UNCHANGED <<input, db>>

FetchFailure(w) ==
    /\ input.mode = "read-down"
    /\ workers[w].phase = "fill" /\ workers[w].page = <<>> /\ ~workers[w].exhausted
    /\ Len(workers[w].raw) < input.chunkSize
    /\ SaveFatal(w, "page")

Read(w) ==
    LET r == workers[w] IN
    /\ r.phase = "fill" /\ r.page # <<>> /\ Len(r.raw) < input.chunkSize
    /\ workers' = [workers EXCEPT ![w].raw = Append(@, Head(r.page)), ![w].page = Tail(r.page)]
    /\ UNCHANGED <<input, db, observed>>

BeginPreparation(w) ==
    LET r == workers[w] IN
    /\ r.phase = "fill"
    /\ Len(r.raw) = input.chunkSize \/ (r.exhausted /\ r.page = <<>>)
    /\ workers' = [workers EXCEPT ![w].phase = IF r.raw = <<>> THEN "done" ELSE "prepare",
                    ![w].index = 1]
    /\ UNCHANGED <<input, db, observed>>

Prepare(w) ==
    LET r == workers[w] IN
    /\ r.phase = "prepare"
    /\ r.index <= Len(r.raw)
    /\ LET i == r.raw[r.index]
           reason == PreparationError(i)
       IN IF PreparationFatal(i) THEN SaveFatal(w, "db-prepare")
          ELSE /\ workers' = [workers EXCEPT ![w].index = @ + 1,
                    ![w].prepared = IF reason = "" /\ ~Filtered(i) THEN Append(@, i) ELSE @,
                    ![w].pending = IF reason = "" THEN @ ELSE Append(@, <<i, reason>>)]
               /\ observed' = IF reason = "" THEN observed
                               ELSE [observed EXCEPT !.skipped[i] = reason]
               /\ UNCHANGED <<input, db>>

BeginBatch(w) ==
    LET r == workers[w] IN
    /\ r.phase = "prepare" /\ r.index > Len(r.raw)
    /\ workers' = [workers EXCEPT ![w].phase = "batch", ![w].index = 1]
    /\ UNCHANGED <<input, db, observed>>

Blocked(w) == ~workers[w].lock /\ \E v \in Workers \ {w} : workers[v].lock
Available(w, i) == db.balance[Source(i)] -
                   Sum(workers[w].debit, {j \in Ids : Source(j) = Source(i)})
RequestedOrPartial(w, i) ==
    LET available == Available(w, i)
    IN IF CanPartial(i) /\ 0 < available /\ available < Requested(i)
       THEN available ELSE Requested(i)

WithAttempt(w, i) ==
    IF workers[w].phase = "batch"
    THEN [observed EXCEPT !.batchOrder[w] = Append(@, i)]
    ELSE [observed EXCEPT !.replayCount[i] = @ + 1, !.replayOrder[w] = Append(@, i)]

WriteError(w, i, runPhase, reason, obs) ==
    LET r == workers[w] IN
    /\ IF runPhase = "batch"
       THEN /\ workers' = [workers EXCEPT ![w] = [ClearTransaction(@) EXCEPT
                       !.phase = "after", !.nextPhase = "replay", !.index = 1]]
            /\ observed' = [obs EXCEPT !.batchError[i] = reason, !.needsReplay = @ \cup SeqSet(r.prepared), !.rolled = @ \cup
                             {j \in Ids : r.debit[j] > 0 \/ r.credit[j] > 0}]
       ELSE /\ workers' = [workers EXCEPT ![w] = [ClearTransaction(@) EXCEPT
                       !.phase = "after", !.nextPhase = "replay", !.index = @ + 1,
                       !.pending = Append(@, <<i, reason>>)]]
            /\ observed' = [obs EXCEPT !.skipped[i] = reason]
    /\ UNCHANGED <<input, db>>

NoteWait(w) ==
    LET r == workers[w] IN
    /\ r.phase \in {"batch", "replay"} /\ r.index <= Len(r.prepared) /\ Blocked(w)
    /\ ~observed.waiting
    /\ observed' = [observed EXCEPT !.waiting = TRUE]
    /\ UNCHANGED <<input, workers, db>>

Attempt(w) ==
    LET r == workers[w] IN
    /\ r.phase \in {"batch", "replay"} /\ r.index <= Len(r.prepared)
    /\ LET i == r.prepared[r.index]
           amount == RequestedOrPartial(w, i)
           obs == WithAttempt(w, i)
       IN \/ /\ Blocked(w) /\ input.mode = "conflict"
             /\ WriteError(w, i, r.phase, "conflict", [obs EXCEPT !.waiting = TRUE])
          \/ /\ ~Blocked(w)
             /\ IF db.lastRun[i] = BusinessDate \/ i \in r.claimed
                THEN /\ workers' = [workers EXCEPT ![w].index = @ + 1]
                     /\ observed' = obs
                     /\ UNCHANGED <<input, db>>
                ELSE IF Available(w, i) < amount
                     THEN WriteError(w, i, r.phase, "insufficient", obs)
                     ELSE /\ workers' = [workers EXCEPT ![w].phase = "credit",
                                  ![w].resume = r.phase, ![w].lock = TRUE,
                                  ![w].claimed = @ \cup {i}, ![w].debit[i] = amount]
                          /\ observed' = obs
                          /\ UNCHANGED <<input, db>>

Credit(w) ==
    LET r == workers[w] IN
    /\ r.phase = "credit"
    /\ LET i == r.prepared[r.index]
       IN CASE input.mode = "write-down" /\ i = 4 -> SaveFatal(w, "db-write")
            [] i = 4 /\ (input.mode = "two-write-errors" \/
                          (input.mode = "one-write-error" /\ r.resume = "batch"))
                -> WriteError(w, i, r.resume, "validation", observed)
            [] OTHER -> /\ workers' = [workers EXCEPT ![w].phase = "receipt",
                                        ![w].credit[i] = r.debit[i]]
                        /\ UNCHANGED <<input, db, observed>>

RecordSuccess(w) ==
    LET r == workers[w] IN
    /\ r.phase = "receipt"
    /\ LET i == r.prepared[r.index]
           status == IF r.credit[i] < Requested(i) THEN "partial" ELSE "success"
       IN /\ workers' = [workers EXCEPT ![w].phase = IF r.resume = "batch" THEN "batch" ELSE "single-commit",
                       ![w].index = @ + 1, ![w].receipts[i] = Append(@, Receipt(i, status, r.credit[i], ""))]
          /\ UNCHANGED <<input, db, observed>>

Commit(w) ==
    LET r == workers[w] IN
    /\ r.phase = "single-commit" \/ (r.phase = "batch" /\ r.index > Len(r.prepared))
    /\ db' = [balance |-> [a \in Accounts |-> IF a = Target THEN db.balance[a] + Sum(r.credit, Ids)
                             ELSE db.balance[a] - Sum(r.debit, {i \in Ids : Source(i) = a})],
              debit |-> [i \in AllIds |-> db.debit[i] + r.debit[i]],
              credit |-> [i \in AllIds |-> db.credit[i] + r.credit[i]],
              lastRun |-> [i \in AllIds |-> IF i \in r.claimed THEN BusinessDate ELSE db.lastRun[i]],
              history |-> [i \in AllIds |-> db.history[i] \o r.receipts[i]]]
    /\ workers' = [workers EXCEPT ![w] = [ClearTransaction(@) EXCEPT
                 !.phase = "after", !.nextPhase = IF r.phase = "batch" THEN "fill" ELSE "replay"]]
    /\ UNCHANGED <<input, observed>>

AfterTransaction(w) ==
    LET r == workers[w] IN
    /\ r.phase = "after"
    /\ IF r.pending = <<>>
       THEN /\ workers' = [workers EXCEPT ![w].phase = r.nextPhase,
                       ![w].raw = IF r.nextPhase = "fill" THEN <<>> ELSE @,
                       ![w].prepared = IF r.nextPhase = "fill" THEN <<>> ELSE @]
            /\ UNCHANGED db
       ELSE LET item == Head(r.pending) IN
            /\ workers' = [workers EXCEPT ![w].pending = Tail(r.pending)]
            /\ db' = IF FailureHistoryAvailable THEN
                       [db EXCEPT !.history[item[1]] = Append(@, Receipt(item[1], "failed", 0, item[2]))]
                     ELSE db
    /\ UNCHANGED <<input, observed>>

EndReplay(w) ==
    LET r == workers[w] IN
    /\ r.phase = "replay" /\ r.index > Len(r.prepared)
    /\ workers' = [workers EXCEPT ![w].phase = "fill", ![w].raw = <<>>, ![w].prepared = <<>>]
    /\ UNCHANGED <<input, db, observed>>

Next == \/ \E w \in Workers : Fetch(w) \/ FetchFailure(w) \/ Read(w) \/ BeginPreparation(w)
                            \/ Prepare(w) \/ BeginBatch(w) \/ NoteWait(w) \/ Attempt(w)
                            \/ Credit(w) \/ RecordSuccess(w) \/ Commit(w) \/ AfterTransaction(w) \/ EndReplay(w)
        \/ AllTerminal /\ UNCHANGED vars

StatePhase == {"fill", "prepare", "batch", "credit", "receipt", "single-commit", "after", "replay", "done", "failed"}
HistoryRows == [id: AllIds, status: {"success","partial","failed"}, amount: 0..6,
                reason: Reasons \cup {""}, time: {<<8,1200>>, <<9,240>>}]
BoundSeq(s, elements, maxSize) == Len(s) <= maxSize /\ SeqSet(s) \subseteq elements
TypeOK ==
    /\ input \in [mode: Modes, partitionSize: {1,2}, chunkSize: {1,2,4}, tzMinutes: {0,480}]
    /\ DOMAIN workers = Workers
    /\ \A w \in Workers : LET r == workers[w] IN
        /\ r.phase \in StatePhase /\ r.resume \in {"batch","replay"}
        /\ r.nextPhase \in {"fill", "replay", "failed"} /\ r.fatal \in FatalReasons \cup {""}
        /\ r.cursor \in 0..413 /\ r.index \in 1..5
        /\ r.exhausted \in BOOLEAN /\ r.lock \in BOOLEAN /\ r.claimed \subseteq Ids
        /\ BoundSeq(r.page, Ids, input.chunkSize) /\ BoundSeq(r.raw, Ids, input.chunkSize)
        /\ BoundSeq(r.prepared, Ids, input.chunkSize)
        /\ BoundSeq(r.pending, AllIds \X Reasons, input.chunkSize)
        /\ r.debit \in [AllIds -> 0..5] /\ r.credit \in [AllIds -> 0..5]
        /\ \A i \in AllIds : BoundSeq(r.receipts[i], HistoryRows, 2)
    /\ db.balance \in [Accounts -> 0..20]
    /\ db.debit \in [AllIds -> 0..6] /\ db.credit \in [AllIds -> 0..6]
    /\ db.lastRun \in [AllIds -> {0, BusinessDate}]
    /\ \A i \in AllIds : BoundSeq(db.history[i], HistoryRows, 2)
    /\ \A w \in Workers : BoundSeq(observed.batchOrder[w], Ids, 13)
    /\ \A w \in Workers : BoundSeq(observed.replayOrder[w], Ids, 13)
    /\ observed.needsReplay \subseteq Ids
    /\ observed.replayCount \in [AllIds -> 0..2]
    /\ observed.batchError \in [AllIds -> Reasons \cup {""}]
    /\ observed.skipped \in [AllIds -> Reasons \cup {""}]
    /\ observed.rolled \subseteq Ids /\ observed.beforeFatal \subseteq Ids
    /\ observed.waiting \in BOOLEAN /\ observed.crossPage \in BOOLEAN

RuleOrder(i, j) == Priority(i) < Priority(j) \/ (Priority(i) = Priority(j) /\ i < j)
OrderedPerSource(seq) ==
    \A a, b \in 1..Len(seq) :
        (a < b /\ Source(seq[a]) = Source(seq[b])) => RuleOrder(seq[a], seq[b])
OrderTrigger ==
    \E w \in Workers :
        {1,2,4} \subseteq SeqSet(observed.batchOrder[w]) /\ input.mode # "many-errors"
NoOrderScenario == ~OrderTrigger
SourceOrder ==
    \A w \in Workers : OrderedPerSource(observed.batchOrder[w])
                        /\ OrderedPerSource(observed.replayOrder[w])

OriginalAmount(i) ==
    CASE i = 2 -> 3 [] i \in {3,4} -> 2 [] i = 5 -> 1 [] OTHER -> 0
NormalBalanceScenario == JobSucceeded /\ input.mode \in {"ordinary","one-write-error","prepare-error","history-down"}
NoBalanceScenario == ~NormalBalanceScenario
BalancePriority ==
    NormalBalanceScenario => \A i \in Ids : db.credit[i] = OriginalAmount(i)

Handled(i) == db.credit[i] > 0 \/ observed.skipped[i] # ""
CrossPageTrigger == JobSucceeded /\ observed.crossPage
NoCrossPageScenario == ~CrossPageTrigger
CrossPageCoverage ==
    JobSucceeded => \A i \in Ids : IF Filtered(i) THEN ~Handled(i) ELSE Handled(i)

SuccessfulRows(i) == {k \in 1..Len(db.history[i]) : db.history[i][k].status \in {"success","partial"}}
FailedRows(i) == {k \in 1..Len(db.history[i]) : db.history[i][k].status = "failed"}
NoCommittedScenario == Committed = {}
TransferPersistence ==
    /\ \A a \in Accounts \ {Target} :
            db.balance[a] = InitialBalance[a] - Sum(db.debit, {i \in Ids : Source(i) = a})
    /\ \A i \in Ids :
        /\ db.debit[i] = db.credit[i]
        /\ IF db.credit[i] > 0
           THEN /\ i \in Committed
                /\ Cardinality(SuccessfulRows(i)) = 1 /\ FailedRows(i) = {}
                /\ \A k \in SuccessfulRows(i) :
                    LET h == db.history[i][k] IN
                    /\ h.id = i /\ h.amount = db.credit[i] /\ h.reason = ""
                    /\ IF h.status = "partial" THEN CanPartial(i) /\ h.amount < Requested(i)
                       ELSE h.amount = Requested(i)
           ELSE i \notin Committed /\ SuccessfulRows(i) = {}

FirstReplay(w) == workers[w].phase = "after" /\ workers[w].nextPhase = "replay" /\ workers[w].index = 1
NoStagedRollbackScenario ==
    ~ (observed.rolled # {} /\ \E w \in Workers : FirstReplay(w))
BatchRollback ==
    \A w \in Workers : FirstReplay(w) =>
        /\ workers[w].claimed = {} /\ workers[w].debit = ZeroAmounts
        /\ workers[w].credit = ZeroAmounts /\ workers[w].receipts = EmptySequences
        /\ \A i \in SeqSet(workers[w].prepared) : db.debit[i] = 0 /\ db.credit[i] = 0
               /\ i \in DueForNextRun /\ SuccessfulRows(i) = {}

NoRecoveredBatchScenario ==
    ~(JobSucceeded /\ input.mode = "one-write-error" /\ {2,4} \subseteq observed.rolled)
BatchReplay ==
    JobSucceeded =>
        /\ \A i \in observed.needsReplay : observed.replayCount[i] = 1
        /\ input.mode = "one-write-error" => db.credit[4] = 2 /\ Cardinality(SuccessfulRows(4)) = 1

Pending(i) == \E w \in Workers : \E k \in 1..Len(workers[w].pending) : workers[w].pending[k][1] = i
NoFailedPrepScenario == ~(AllTerminal /\ \E i \in Ids : observed.skipped[i] = "loan-dues")
NoFailedReplayScenario ==
    ~(AllTerminal /\ \E i \in Ids : observed.replayCount[i] = 1 /\ observed.skipped[i] = "validation")
FailurePersistence ==
    \A i \in Ids :
        observed.skipped[i] # "" =>
           /\ db.debit[i] = 0 /\ db.credit[i] = 0 /\ i \in DueForNextRun
           /\ ~Pending(i) =>
                /\ Len(db.history[i]) = IF FailureHistoryAvailable THEN 1 ELSE 0
                /\ \A k \in 1..Len(db.history[i]) :
                    LET h == db.history[i][k] IN
                    h.id = i /\ h.status = "failed" /\ h.amount = 0 /\ h.reason = observed.skipped[i]

NoHistoryOutageScenario == ~(AllTerminal /\ input.mode = "history-down" /\ observed.skipped[6] # "")
HistoryOutageContinues ==
    (AllTerminal /\ input.mode = "history-down" /\ observed.skipped[6] # "") =>
        JobSucceeded /\ Handled(6) /\ db.history[6] = <<>>

NoTenantScenario == ~(input.tzMinutes # 0 /\ \E i \in Ids : Len(db.history[i]) > 0)
TenantTime ==
    \A i \in Ids : \A k \in 1..Len(db.history[i]) : db.history[i][k].time = ExpectedTenantTime

NoManySkipsScenario == ~(AllTerminal /\ input.mode = "many-errors")
ManySkipsContinue ==
    (AllTerminal /\ input.mode = "many-errors") =>
        JobSucceeded /\ Cardinality({i \in Ids : observed.skipped[i] # ""}) = 12
        /\ db.credit[13] = 1 /\ Cardinality(SuccessfulRows(13)) = 1

NoSharedTargetScenario ==
    ~(JobSucceeded /\ observed.waiting /\ input.partitionSize = 1
      /\ \E i, j \in Committed : Source(i) # Source(j))
RecordedCredit(i) ==
    Sum([k \in 1..Len(db.history[i]) |-> db.history[i][k].amount], SuccessfulRows(i))
SharedTarget ==
    db.balance[Target] - InitialBalance[Target] = Sum(db.credit, Ids)
    /\ db.balance[Target] - InitialBalance[Target] = Sum([i \in Ids |-> RecordedCredit(i)], Ids)

NoConflictRecoveryScenario ==
    ~(JobSucceeded /\ \E i \in Ids : observed.batchError[i] = "conflict" /\ db.credit[i] > 0)
NoRepeatedConflictScenario ==
    ~(JobSucceeded /\ \E i \in Ids : observed.batchError[i] = "conflict" /\ observed.skipped[i] = "conflict")
ConflictReplay ==
    JobSucceeded =>
        \A i \in Ids : observed.batchError[i] = "conflict" =>
            /\ observed.replayCount[i] = 1
            /\ i \in Committed \/ observed.skipped[i] # ""
            /\ observed.skipped[i] = "conflict" => i \in DueForNextRun /\ db.credit[i] = 0

Fatal(c) == \E w \in Workers : workers[w].fatal = c
NoPageFailureScenario == ~(AllTerminal /\ Fatal("page"))
NoPreparationDownScenario == ~(AllTerminal /\ Fatal("db-prepare"))
NoWriteDownScenario == ~(AllTerminal /\ Fatal("db-write"))
NoFatalAfterCommitScenario == ~(AllTerminal /\ observed.beforeFatal # {})
FatalJob ==
    (AllTerminal /\ \E c \in FatalReasons : Fatal(c)) =>
        /\ JobFailed
        /\ observed.beforeFatal \subseteq Committed
        /\ \A i \in observed.beforeFatal : db.credit[i] > 0 /\ db.debit[i] = db.credit[i]
                                             /\ Cardinality(SuccessfulRows(i)) = 1
        /\ \A i \in Ids : db.credit[i] = 0 => i \in DueForNextRun

NoEmptyScenario == ~(AllTerminal /\ input.mode = "empty")
EmptyJob == (AllTerminal /\ input.mode = "empty") => JobSucceeded /\ db = EmptyDb
====
