------------------------------- MODULE Model -------------------------------
EXTENDS Integers, Sequences, FiniteSets

VARIABLES scenario, partitionSize, chunkSize, isolation, historyDown,
          worker, claimed, debits, credits, summary, version, history,
          fetched, attempts, skips, replayed, firstConflict, replayConflict,
          rolled, overlap, fatalBefore
vars == <<scenario, partitionSize, chunkSize, isolation, historyDown,
          worker, claimed, debits, credits, summary, version, history,
          fetched, attempts, skips, replayed, firstConflict, replayConflict,
          rolled, overlap, fatalBefore>>
config == <<scenario, partitionSize, chunkSize, isolation, historyDown>>
ids == 1..6
accounts == 1..2
scenarios == {"rank", "rollback", "prepare", "read-down", "write-down", "start-down",
              "shared-sav", "shared-loan", "shared-mixed", "empty"}
Shared == scenario \in {"shared-sav", "shared-loan", "shared-mixed"}
N == CASE scenario \in {"rank", "prepare"} -> 6
       [] scenario \in {"rollback", "read-down", "shared-loan"} -> 3
       [] scenario \in {"shared-sav", "shared-mixed"} -> 2
       [] scenario = "empty" -> 0
       [] OTHER -> 4
Instructions == 1..N
Src(i) == IF Shared /\ i = N THEN 2 ELSE 1
Workers == IF Shared /\ partitionSize = 1 THEN accounts ELSE {1}
Owner(i) == IF partitionSize = 1 THEN Src(i) ELSE 1
Rank(i) == IF scenario = "rank" THEN
              CASE i = 1 -> 4 [] i = 4 -> 2 [] OTHER -> 1
           ELSE 1
After(i,j) == Rank(i) > Rank(j) \/ (Rank(i) = Rank(j) /\ i > j)
BusinessDate == 7
Active(i) == scenario # "empty"
ValidFrom(i) == 1
ValidTill(i) == IF scenario = "rank" /\ i = 6 THEN BusinessDate ELSE 0
Already == IF scenario = "rank" THEN {5} ELSE {}
Candidate(i, claims) == i \in Instructions /\ Active(i) /\ ValidFrom(i) <= BusinessDate
                         /\ (ValidTill(i) = 0 \/ BusinessDate < ValidTill(i)) /\ i \notin claims
OriginallyDue == {i \in Instructions : Candidate(i, Already)}
Payable(i) == ~(scenario = "rank" /\ i = 4) /\ ~(scenario = "prepare" /\ i = 5)
PreparationError(i) == scenario = "prepare" /\ i \in 1..4
DepositError(i) == scenario = "rollback" /\ i = 2
PartialAllowed(i) ==
    (scenario \in {"rank", "rollback"} /\ i = 3)
    \/ (scenario = "shared-sav" /\ i = 2)
Requested(i) ==
    CASE scenario = "rank" /\ i \in {2,3} -> 4
      [] scenario = "rollback" /\ i = 1 -> 2
      [] scenario = "rollback" /\ i = 3 -> 4
      [] Shared -> 2 + Src(i)
      [] OTHER -> 1
InitialSource(a) == CASE scenario = "rank" -> 7
                       [] scenario = "rollback" -> 5
                       [] scenario = "shared-sav" /\ a = 2 -> 2
                       [] OTHER -> 12
InitialTarget == 5
Prelock(i) == scenario # "shared-loan" /\ ~(scenario = "shared-mixed" /\ i = N)
TenantClock == 25
ServerClock == 20
ConcurrencyErrors == {"conflict", "lock-conflict"}
Reasons == {"prepare", "credit", "balance"} \cup ConcurrencyErrors
FatalReasons == {"read-down", "write-down", "start-down"}
Statuses == {"success", "partial", "failed"}
Rec(i, stat, amt, reason) ==
    [id |-> i, status |-> stat, amount |-> amt, time |-> TenantClock, error |-> reason]
SetOf(s) == {s[n] : n \in DOMAIN s}
RECURSIVE SumFun(_, _)
SumFun(f, n) == IF n = 0 THEN 0 ELSE f[n] + SumFun(f, n-1)
Revenue(f) == SumFun(f, 6)
Debited(a, f) == Revenue([i \in ids |-> IF Src(i) = a THEN f[i] ELSE 0])

RECURSIVE SortedPage(_, _)
SortedPage(eligible, limit) ==
    IF eligible = {} \/ limit = 0 THEN <<>>
    ELSE LET first == CHOOSE i \in eligible : \A j \in eligible \ {i} : After(j,i)
         IN <<first>> \o SortedPage(eligible \ {first}, limit-1)
Page(p) ==
    LET cursor == worker[p].cursor
        eligible == {i \in Instructions : Candidate(i, claimed) /\ Owner(i) = p
                              /\ (cursor = 0 \/ After(i,cursor))}
    IN SortedPage(eligible, chunkSize)

NoStaged == [i \in ids |-> 0]
NoRecords == [i \in ids |-> <<>>]
NoSkips == [i \in ids |-> ""]
EmptyFatal == [cause |-> "", claims |-> {}, debit |-> NoStaged,
               credit |-> NoStaged, balance |-> InitialTarget, hist |-> NoRecords]
SaveFatal(cause) == [cause |-> cause, claims |-> claimed, debit |-> debits,
                     credit |-> credits, balance |-> summary, hist |-> history]
StartWorker == [phase |-> "between", cursor |-> 0, last |-> FALSE, raw |-> <<>>,
                batch |-> <<>>, queue |-> <<>>, todo |-> <<>>, pending |-> {},
                single |-> FALSE, withdrawn |-> NoStaged, staged |-> NoStaged,
                reserved |-> {}, stagedHist |-> NoRecords, dbSnapshot |-> InitialTarget,
                snapVersion |-> 0, snapped |-> FALSE, base |-> InitialTarget, rowVersion |-> 0,
                held |-> FALSE, amt |-> 0, target |-> InitialTarget]

Init ==
    /\ scenario \in scenarios
    /\ partitionSize \in (IF Shared THEN 1..2 ELSE {1})
    /\ chunkSize \in CASE scenario = "rollback" -> 1..3
                        [] scenario \in FatalReasons -> {2}
                        [] scenario = "empty" -> {1}
                        [] OTHER -> 1..2
    /\ isolation \in (IF Shared THEN {"RC", "RR"} ELSE {"RC"})
    /\ historyDown \in (IF scenario = "prepare" THEN {TRUE, FALSE} ELSE {FALSE})
    /\ worker = [p \in Workers |-> StartWorker]
    /\ claimed = Already
    /\ debits = NoStaged /\ credits = NoStaged
    /\ summary = InitialTarget /\ version = 0 /\ history = NoRecords
    /\ fetched = [p \in Workers |-> <<>>] /\ attempts = [p \in Workers |-> <<>>]
    /\ skips = NoSkips /\ replayed = {} /\ firstConflict = {} /\ replayConflict = {}
    /\ rolled = {} /\ overlap = FALSE
    /\ fatalBefore = EmptyFatal

StillWorking(p) == worker[p].phase \notin {"done","fatal"}
InTransaction(p) == worker[p].phase \in {"prepare","write","load","debit","credit","commit"}
Free(p) == ~\E q \in Workers \ {p}: worker[q].held
AfterTransaction(w) ==
    [w EXCEPT !.staged = NoStaged, !.withdrawn = NoStaged, !.reserved = {},
              !.stagedHist = NoRecords, !.held = FALSE, !.amt = 0,
              !.target = InitialTarget, !.base = InitialTarget, !.rowVersion = 0]
AfterChunk(w) ==
    [AfterTransaction(w) EXCEPT !.phase = IF w.pending = {} THEN "between" ELSE "history",
              !.batch = <<>>, !.queue = <<>>, !.todo = <<>>, !.single = FALSE]

ReadPage(p) ==
    LET w == worker[p]
        nextPage == Page(p)
    IN /\ w.phase = "between"
       /\ ~(scenario \in {"read-down","start-down"} /\ w.cursor = 2)
       /\ IF w.last \/ nextPage = <<>>
          THEN /\ worker' = [worker EXCEPT ![p].phase = "done"]
               /\ UNCHANGED <<fetched, overlap>>
          ELSE /\ worker' = [worker EXCEPT ![p] =
                       [w EXCEPT !.phase = "prepare", !.raw = nextPage,
                        !.cursor = nextPage[Len(nextPage)], !.last = Len(nextPage) < chunkSize,
                        !.dbSnapshot = InitialTarget + Revenue(credits), !.snapVersion = version,
                        !.snapped = TRUE]]
               /\ fetched' = [fetched EXCEPT ![p] = @ \o nextPage]
               /\ overlap' = (overlap \/ (\E q \in Workers \ {p}: InTransaction(q)))
       /\ UNCHANGED <<claimed,debits,credits,summary,version,history,attempts,skips,replayed,
                       firstConflict,replayConflict,rolled,fatalBefore>>
Prepare(p) ==
    LET w == worker[p]
        i == Head(w.raw)
    IN /\ w.phase = "prepare"
       /\ IF w.raw = <<>>
          THEN /\ worker' = [worker EXCEPT ![p].phase = "write", ![p].todo = w.batch]
               /\ UNCHANGED skips
          ELSE /\ worker' = [worker EXCEPT ![p].raw = Tail(w.raw),
                          ![p].batch = IF Payable(i) /\ ~PreparationError(i)
                                       THEN w.batch \o <<i>> ELSE w.batch,
                          ![p].pending = IF PreparationError(i) THEN w.pending \cup {i} ELSE w.pending]
               /\ skips' = IF PreparationError(i) THEN [skips EXCEPT ![i] = "prepare"] ELSE skips
       /\ UNCHANGED <<claimed,debits,credits,summary,version,history,fetched,attempts,replayed,
                       firstConflict,replayConflict,rolled,overlap,fatalBefore>>
ReplayStart(p) ==
    LET w == worker[p]
    IN /\ w.phase = "replay" /\ w.queue # <<>>
       /\ worker' = [worker EXCEPT ![p] =
                    [w EXCEPT !.phase = "write", !.single = TRUE, !.todo = <<Head(w.queue)>>,
                              !.snapped = FALSE]]
       /\ overlap' = (overlap \/ (\E q \in Workers \ {p}: InTransaction(q)))
       /\ UNCHANGED <<claimed,debits,credits,summary,version,history,fetched,attempts,skips,replayed,
                       firstConflict,replayConflict,rolled,fatalBefore>>
Funds(w,i) == InitialSource(Src(i)) - Debited(Src(i), debits) - Debited(Src(i), w.withdrawn)
DoAmount(w,i) ==
    LET avail == Funds(w,i)
    IN IF PartialAllowed(i) /\ 0 < avail /\ avail < Requested(i) THEN avail ELSE Requested(i)

Claim(p) ==
    LET w == worker[p]
        i == Head(w.todo)
    IN /\ w.phase = "write"
       /\ IF w.todo = <<>>
          THEN /\ worker' = [worker EXCEPT ![p].phase = "commit"]
               /\ UNCHANGED <<attempts,replayed>>
          ELSE /\ worker' = [worker EXCEPT ![p].amt = DoAmount(w,i),
                              ![p].phase = IF i \in claimed THEN "write" ELSE "load",
                              ![p].reserved = IF i \in claimed THEN @ ELSE @ \cup {i},
                              ![p].dbSnapshot = IF PartialAllowed(i) /\ ~w.snapped
                                                THEN InitialTarget + Revenue(credits) ELSE @,
                              ![p].snapVersion = IF PartialAllowed(i) /\ ~w.snapped THEN version ELSE @,
                              ![p].snapped = w.snapped \/ PartialAllowed(i),
                              ![p].todo = IF i \in claimed THEN Tail(w.todo) ELSE w.todo]
               /\ attempts' = IF w.single THEN attempts ELSE [attempts EXCEPT ![p] = @ \o <<i>>]
               /\ replayed' = IF w.single THEN replayed \cup {i} ELSE replayed
       /\ UNCHANGED <<claimed,debits,credits,summary,version,history,fetched,skips,
                       firstConflict,replayConflict,rolled,overlap,fatalBefore>>
Load(p) ==
    LET w == worker[p]
        i == Head(w.todo)
        base == IF isolation = "RR" /\ w.snapped THEN w.dbSnapshot ELSE InitialTarget + Revenue(credits)
        loadVersion == IF isolation = "RR" /\ w.snapped THEN w.snapVersion ELSE version
    IN /\ w.phase = "load" /\ (~Prelock(i) \/ Free(p))
       /\ worker' = [worker EXCEPT ![p].phase = "debit",
                      ![p].held = w.held \/ Prelock(i),
                      ![p].dbSnapshot = IF w.snapped THEN @ ELSE base,
                      ![p].snapVersion = IF w.snapped THEN @ ELSE loadVersion,
                      ![p].snapped = TRUE,
                      ![p].rowVersion = IF w.held \/ Prelock(i) \/ isolation = "RC"
                                        THEN version ELSE loadVersion,
                      ![p].base = IF w.held THEN w.target ELSE base]
       /\ UNCHANGED <<claimed,debits,credits,summary,version,history,fetched,attempts,skips,replayed,
                       firstConflict,replayConflict,rolled,overlap,fatalBefore>>

FailedWriteWorker(w, i) ==
    IF w.single THEN
       [AfterTransaction(w) EXCEPT !.phase = "history", !.queue = Tail(w.queue),
                                   !.pending = @ \cup {i}, !.todo = <<>>]
    ELSE [AfterTransaction(w) EXCEPT !.phase = "replay", !.queue = w.batch, !.todo = <<>>]
WriteFailure(p, reason) ==
    LET w == worker[p]
        i == Head(w.todo)
    IN /\ worker' = [worker EXCEPT ![p] = FailedWriteWorker(w,i)]
       /\ rolled' = IF w.single THEN rolled ELSE rolled \cup {j \in ids : w.staged[j] > 0}
       /\ skips' = IF w.single THEN [skips EXCEPT ![i] = reason] ELSE skips
       /\ firstConflict' = IF ~w.single /\ reason \in ConcurrencyErrors THEN firstConflict \cup {i}
                            ELSE firstConflict
       /\ replayConflict' = IF w.single /\ reason \in ConcurrencyErrors THEN replayConflict \cup {i}
                             ELSE replayConflict
       /\ UNCHANGED <<claimed,debits,credits,summary,version,history,fetched,attempts,replayed,
                       overlap,fatalBefore>>

LockConflict(p) ==
    LET w == worker[p]
    IN /\ w.phase = "load" /\ Prelock(Head(w.todo)) /\ ~Free(p)
       /\ WriteFailure(p,"lock-conflict")

Debit(p) ==
    LET w == worker[p]
        i == Head(w.todo)
        plainVersion == IF isolation = "RR" THEN w.snapVersion ELSE version
    IN /\ w.phase = "debit"
       /\ IF Prelock(i) /\ plainVersion # w.rowVersion THEN WriteFailure(p,"conflict")
          ELSE IF w.amt > Funds(w,i) THEN WriteFailure(p,"balance")
          ELSE /\ worker' = [worker EXCEPT ![p].phase = "credit", ![p].withdrawn[i] = w.amt]
               /\ UNCHANGED <<claimed,debits,credits,summary,version,history,fetched,attempts,skips,
                               replayed,firstConflict,replayConflict,rolled,overlap,fatalBefore>>

Credit(p) ==
    LET w == worker[p]
        i == Head(w.todo)
    IN /\ w.phase = "credit" /\ Free(p)
       /\ ~(scenario = "write-down" /\ i = 4)
       /\ IF DepositError(i) THEN WriteFailure(p,"credit")
          ELSE IF w.rowVersion # version THEN WriteFailure(p,"conflict")
          ELSE /\ worker' = [worker EXCEPT ![p].phase = "write", ![p].held = TRUE,
                              ![p].staged[i] = w.amt, ![p].todo = Tail(w.todo),
                              ![p].stagedHist[i] = <<Rec(i, IF w.amt < Requested(i) THEN "partial" ELSE "success",
                                                         w.amt, "")>>,
                              ![p].target = w.base + w.amt]
               /\ UNCHANGED <<claimed,debits,credits,summary,version,history,fetched,attempts,skips,
                               replayed,firstConflict,replayConflict,rolled,overlap,fatalBefore>>

Commit(p) ==
    LET w == worker[p]
        transfers == {i \in ids : w.staged[i] > 0}
        more == w.single /\ Len(w.queue) > 1
    IN /\ w.phase = "commit"
       /\ worker' = [worker EXCEPT ![p] =
              IF more
              THEN [AfterTransaction(w) EXCEPT !.phase = "replay", !.queue = Tail(w.queue),
                                               !.todo = <<>>]
              ELSE AfterChunk(w)]
       /\ claimed' = claimed \cup w.reserved
       /\ debits' = [i \in ids |-> debits[i] + w.withdrawn[i]]
       /\ credits' = [i \in ids |-> credits[i] + w.staged[i]]
       /\ summary' = IF transfers = {} THEN summary ELSE w.target
       /\ version' = IF transfers = {} THEN version ELSE version + 1
       /\ history' = [i \in ids |-> history[i] \o w.stagedHist[i]]
       /\ UNCHANGED <<fetched,attempts,skips,replayed,firstConflict,replayConflict,rolled,
                       overlap,fatalBefore>>

FailedHistoryAvailable(i) == ~(historyDown /\ i = 4)
RecordFailure(p,i) ==
    LET w == worker[p]
    IN /\ w.phase = "history" /\ i \in w.pending
       /\ worker' = [worker EXCEPT ![p].pending = @ \ {i}]
       /\ history' = IF FailedHistoryAvailable(i)
                     THEN [history EXCEPT ![i] = @ \o <<Rec(i,"failed",0,skips[i])>>] ELSE history
       /\ UNCHANGED <<claimed,debits,credits,summary,version,fetched,attempts,skips,replayed,
                       firstConflict,replayConflict,rolled,overlap,fatalBefore>>
AfterHistory(p) ==
    LET w == worker[p]
    IN /\ w.phase = "history" /\ w.pending = {}
       /\ worker' = [worker EXCEPT ![p] = IF w.queue # <<>>
                                      THEN [w EXCEPT !.phase = "replay", !.single = TRUE]
                                      ELSE AfterChunk(w)]
       /\ UNCHANGED <<claimed,debits,credits,summary,version,history,fetched,attempts,skips,replayed,
                       firstConflict,replayConflict,rolled,overlap,fatalBefore>>

Fatal(p) ==
    LET w == worker[p]
    IN /\ CASE scenario \in {"read-down","start-down"} -> w.phase = "between" /\ w.cursor = 2
            [] scenario = "write-down" -> w.phase = "credit" /\ Head(w.todo) = 4
            [] OTHER -> FALSE
       /\ worker' = [worker EXCEPT ![p] = [AfterTransaction(w) EXCEPT !.phase = "fatal"]]
       /\ fatalBefore' = SaveFatal(scenario)
       /\ UNCHANGED <<claimed,debits,credits,summary,version,history,fetched,attempts,skips,replayed,
                       firstConflict,replayConflict,rolled,overlap>>

Terminal == \A p \in Workers: ~StillWorking(p)
Job == IF ~Terminal THEN "running"
       ELSE IF \E p \in Workers: worker[p].phase = "fatal" THEN "failed" ELSE "completed"
Next == /\ UNCHANGED config
        /\ \/ \E p \in Workers:
                \/ ReadPage(p) \/ Prepare(p) \/ ReplayStart(p) \/ Claim(p) \/ Load(p)
                \/ LockConflict(p) \/ Debit(p) \/ Credit(p) \/ Commit(p) \/ AfterHistory(p) \/ Fatal(p)
                \/ \E i \in ids: RecordFailure(p,i)
           \/ Terminal /\ UNCHANGED vars

BoundedSeq(s, elems, bound) == Len(s) \in 0..bound /\ \A i \in DOMAIN s: s[i] \in elems
HistRow == [id: ids, status: Statuses, amount: 0..40, time: {TenantClock,ServerClock},
            error: Reasons \cup {""}]
Phases == {"between","prepare","write","load","debit","credit","commit","replay","history","done","fatal"}
TypeOK ==
    /\ scenario \in scenarios /\ partitionSize \in 1..2 /\ chunkSize \in 1..3
    /\ isolation \in {"RC","RR"} /\ historyDown \in BOOLEAN
    /\ DOMAIN worker = Workers /\ claimed \subseteq ids
    /\ debits \in [ids -> 0..40] /\ credits \in [ids -> 0..40]
    /\ summary \in 0..40 /\ version \in 0..6
    /\ DOMAIN history = ids /\ \A i \in ids: BoundedSeq(history[i],HistRow,2)
    /\ DOMAIN fetched = Workers /\ DOMAIN attempts = Workers
    /\ \A p \in Workers:
       LET w == worker[p]
       IN /\ w.phase \in Phases /\ w.cursor \in 0..6 /\ w.last \in BOOLEAN
          /\ w.single \in BOOLEAN /\ w.held \in BOOLEAN /\ w.snapped \in BOOLEAN /\ w.pending \subseteq ids
          /\ w.staged \in [ids -> 0..40] /\ w.withdrawn \in [ids -> 0..40] /\ w.amt \in 0..40
          /\ w.reserved \subseteq ids /\ DOMAIN w.stagedHist = ids
          /\ \A i \in ids: BoundedSeq(w.stagedHist[i], HistRow, 1)
          /\ w.base \in 0..40 /\ w.target \in 0..40 /\ w.dbSnapshot \in 0..40
          /\ w.rowVersion \in 0..6 /\ w.snapVersion \in 0..6
          /\ \A s \in {w.raw,w.batch,w.queue,w.todo,fetched[p],attempts[p]}: BoundedSeq(s,ids,6)
    /\ skips \in [ids -> Reasons \cup {""}]
    /\ replayed \cup firstConflict \cup replayConflict \cup rolled \subseteq ids
    /\ overlap \in BOOLEAN /\ fatalBefore.cause \in FatalReasons \cup {""}

Successful(i) == {history[i][n] : n \in {k \in DOMAIN history[i] : history[i][k].status # "failed"}}
CorrectTransfer(i) ==
    /\ IF credits[i] = 0
       THEN /\ debits[i] = 0 /\ i \notin claimed \ Already /\ Successful(i) = {}
       ELSE /\ debits[i] = credits[i] /\ i \in claimed
            /\ Len(history[i]) = 1
            /\ Successful(i) = {Rec(i, IF credits[i] < Requested(i) THEN "partial" ELSE "success",
                                     credits[i], "")}
Unmoved(i) == debits[i] = 0 /\ credits[i] = 0 /\ Candidate(i,claimed)
ExpectedFirstWrites ==
    {i \in OriginallyDue : Payable(i) /\ ~PreparationError(i)}
Later(a,b) == Rank(a) > Rank(b) \/ (Rank(a) = Rank(b) /\ a > b)
PriorityOrder ==
    /\ \A p \in Workers:
       \A j,k \in DOMAIN attempts[p]:
         (j < k /\ Src(attempts[p][j]) = Src(attempts[p][k])) =>
             Later(attempts[p][k], attempts[p][j])
    /\ (scenario = "rank" /\ Terminal) =>
       /\ credits[2] = 4 /\ credits[3] = 3 /\ credits[1] = 0
       /\ Len(attempts[1]) = 3
PriorityUnreached == ~(scenario = "rank" /\ Terminal /\ Cardinality(ExpectedFirstWrites) > 2)
AllFetched == UNION {SetOf(fetched[p]) : p \in Workers}
PageCoverage ==
    (Job = "completed") =>
    /\ AllFetched = OriginallyDue
    /\ (UNION {SetOf(attempts[p]): p \in Workers}) \cup replayed = ExpectedFirstWrites
PageUnreached ==
    ~(scenario = "rank" /\ Terminal /\ Cardinality(OriginallyDue) > chunkSize
      /\ Len(fetched[1]) >= chunkSize /\ claimed \ Already # {})
ChunkReplay ==
    /\ \A i \in ids: CorrectTransfer(i)
    /\ (scenario = "rollback" /\ Terminal /\ rolled # {}) =>
       /\ replayed = (IF chunkSize = 3 THEN {1,2,3} ELSE {1,2})
       /\ credits[1] = 2 /\ credits[2] = 0 /\ credits[3] = 3
ChunkUnreached == ~(scenario = "rollback" /\ Terminal /\ rolled # {})

FailureRecorded(i) ==
    /\ Unmoved(i)
    /\ history[i] = <<Rec(i,"failed",0,skips[i])>>
PrepareFailure ==
    Terminal => (\A i \in ids: (skips[i] = "prepare" /\ FailedHistoryAvailable(i)) => FailureRecorded(i))
PrepareUnreached ==
    ~(Terminal /\ \E i \in ids: skips[i] = "prepare" /\ FailedHistoryAvailable(i))
ReplayFailure ==
    Terminal => (\A i \in ids: (skips[i] \in {"credit","balance"} /\ i \in replayed) =>
                                  FailureRecorded(i))
ReplayUnreached == ~(Terminal /\ \E i \in replayed: skips[i] = "credit")
HistoryUnavailable ==
    (Terminal /\ historyDown /\ skips[4] = "prepare") =>
      Unmoved(4) /\ history[4] = <<>> /\ Job = "completed" /\ debits[6] > 0
HistoryUnavailableUnreached == ~(Terminal /\ historyDown /\ skips[4] = "prepare")
TenantTimestamp == \A i \in ids: \A n \in DOMAIN history[i]: history[i][n].time = TenantClock
TenantUnreached ==
    ~(Terminal /\ \E i,j \in ids:
           Len(history[i]) > 0 /\ Len(history[j]) > 0
           /\ history[i][1].status = "failed" /\ history[j][1].status # "failed")
Readback(row) == [id |-> row.id, day |-> row.time \div 24, status |-> row.status,
                  amount |-> IF row.amount = 0 THEN "null" ELSE row.amount, error |-> row.error]
HistoryReadback ==
    \A i \in ids: \A n \in DOMAIN history[i]:
       LET row == history[i][n]
           response == Readback(row)
       IN /\ response.id = i /\ response.day = 1 /\ response.status = row.status
          /\ IF row.status = "failed" THEN response.amount = "null" /\ response.error # ""
             ELSE response.amount = credits[i] /\ response.error = ""
ReadbackUnreached == TenantUnreached

ContinueAfterSkips ==
    (Terminal /\ scenario = "prepare" /\ skips[1] = "prepare") =>
         /\ Job = "completed" /\ 6 \in SetOf(fetched[1]) /\ credits[6] = 1
         /\ \A i \in 1..4: skips[i] = "prepare"
ContinueUnreached == ~(Terminal /\ scenario = "prepare" /\ skips[1] = "prepare")
BothSourceSuccess ==
    \A a \in accounts: \E i \in Instructions: Src(i) = a /\ debits[i] > 0
SharedTrigger == Terminal /\ Workers = accounts /\ overlap /\ BothSourceSuccess
SharedCreditRC == (SharedTrigger /\ scenario = "shared-sav" /\ isolation = "RC") =>
    summary = InitialTarget + Revenue(credits)
SharedRCUnreached == ~(SharedTrigger /\ scenario = "shared-sav" /\ isolation = "RC")
SharedCreditRR == (SharedTrigger /\ scenario = "shared-sav" /\ isolation = "RR") =>
    summary = InitialTarget + Revenue(credits)
SharedRRUnreached == ~(SharedTrigger /\ scenario = "shared-sav" /\ isolation = "RR")
SharedCreditOptimistic == (SharedTrigger /\ scenario = "shared-loan") =>
    summary = InitialTarget + Revenue(credits)
SharedOptimisticUnreached == ~(SharedTrigger /\ scenario = "shared-loan")
SharedCreditMixed == (SharedTrigger /\ scenario = "shared-mixed") =>
    summary = InitialTarget + Revenue(credits)
SharedMixedUnreached == ~(SharedTrigger /\ scenario = "shared-mixed")

ConflictReplay == Terminal => firstConflict \subseteq replayed
ConflictReplayUnreached == ~(Terminal /\ scenario = "shared-loan" /\ firstConflict # {})
ConflictLockReplay == (Terminal /\ scenario = "shared-sav") => firstConflict \subseteq replayed
ConflictLockUnreached == ~(Terminal /\ scenario = "shared-sav" /\ firstConflict # {})
ConflictSkip ==
    Terminal => \A i \in replayConflict: FailureRecorded(i) /\ skips[i] \in ConcurrencyErrors /\ Job = "completed"
ConflictSkipUnreached == ~(Terminal /\ replayConflict # {})

Retained ==
    /\ Job = "failed" /\ fatalBefore.claims = {1,2}
    /\ \A i \in 1..2: CorrectTransfer(i) /\ credits[i] = 1
    /\ claimed = fatalBefore.claims /\ debits = fatalBefore.debit
    /\ credits = fatalBefore.credit /\ summary = fatalBefore.balance /\ history = fatalBefore.hist
    /\ \A i \in OriginallyDue \ fatalBefore.claims: Unmoved(i)
FatalRead == fatalBefore.cause = "read-down" => Retained
FatalReadUnreached == fatalBefore.cause # "read-down"
FatalInfrastructure == fatalBefore.cause = "write-down" => Retained
FatalInfrastructureUnreached == fatalBefore.cause # "write-down"
FatalConnection == fatalBefore.cause = "start-down" => Retained
FatalConnectionUnreached == fatalBefore.cause # "start-down"
=============================================================================
