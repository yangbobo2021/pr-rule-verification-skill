------------------------------- MODULE Model -------------------------------
EXTENDS Naturals, FiniteSets

Loans == {1, 2}
Tables == {"single", "multi"}
MaxRequests == 2
Missing == 0
NoLoan == [status |-> "absent", principal |-> 0, external |-> ""]
LoanType == [status : {"pending", "approved", "absent"},
             principal : {0, 100, 150}, external : {"", "target-old", "target-new", "other"}]
RowType == [table : Tables, loan : Loans, id : 1..5, value : 1..5]
DefinitionType == [Tables -> {"restrict", "registered", "absent"}]
StoreType == [loans : [Loans -> LoanType], rows : SUBSET RowType,
              definitions : DefinitionType, notes : [Loans -> 0..3], projections : SUBSET Loans]
RequestType == [operation : {"none", "modify", "delete", "approve"},
                route : {"id", "external"}, key : {"1", "target-old", "target-new", "unknown"},
                field : {"none", "principal", "external"}, validity : {"ok", "pre", "post"},
                note : BOOLEAN]
ResponseType == [code : {"none", "ok", "missing", "status", "pre", "post", "fk"},
                 loan : 0..2]
NoRequest == [operation |-> "none", route |-> "id", key |-> "1", field |-> "none",
              validity |-> "ok", note |-> FALSE]
Response(code, loan) == [code |-> code, loan |-> loan]

VARIABLES store, staged, before, request, resolved, response, phase, count

vars == <<store, staged, before, request, resolved, response, phase, count>>
Row(table, loan, id, value) == [table |-> table, loan |-> loan, id |-> id, value |-> value]
TargetSingle == {Row("single", 1, 1, 1)}
TargetMulti == {Row("multi", 1, 2, 2), Row("multi", 1, 3, 3)}
OtherRows == {Row("single", 2, 4, 4), Row("multi", 2, 5, 5)}
Layouts == {{}, TargetSingle, TargetMulti, TargetSingle \cup TargetMulti}

Init ==
    /\ \E rows \in Layouts, status \in {"pending", "approved"},
           definitions \in [Tables -> {"restrict", "registered"}] :
        store = [loans |-> [id \in Loans |->
                    IF id = 1 THEN [status |-> status, principal |-> 100, external |-> "target-old"]
                              ELSE [status |-> "pending", principal |-> 100, external |-> "other"]],
                 rows |-> rows \cup OtherRows,
                 definitions |-> definitions,
                 notes |-> [id \in Loans |-> 1],
                 projections |-> IF status = "approved" THEN {1} ELSE {}]
    /\ staged = store
    /\ before = store
    /\ request = NoRequest
    /\ resolved = Missing
    /\ response = Response("none", Missing)
    /\ phase = "ready"
    /\ count = 0

TypeOK ==
    /\ store \in StoreType
    /\ staged \in StoreType
    /\ before \in StoreType
    /\ request \in RequestType
    /\ resolved \in 0..2
    /\ response \in ResponseType
    /\ phase \in {"ready", "validate", "assemble", "save",
                  "deleteNotes", "deleteProjection", "deleteLoan", "done"}
    /\ count \in 0..MaxRequests

RowsFor(s, loanId) == {r \in s.rows : r.loan = loanId}
TableRows(s, table, loanId) == {r \in s.rows : r.table = table /\ r.loan = loanId}

ResolveExternal(s, key) ==
    LET matches == {i \in Loans : s.loans[i].status # "absent" /\ s.loans[i].external = key}
    IN IF matches = {} THEN Missing ELSE CHOOSE id \in matches : TRUE

ReadLoan(s, loanId) == s.loans[loanId]
ReadDefinition(s, table) == s.definitions[table]

ReadTable(s, table, loanId) ==
    IF s.definitions[table] # "absent" /\ s.loans[loanId].status # "absent"
    THEN [readable |-> TRUE, rows |-> TableRows(s, table, loanId)]
    ELSE [readable |-> FALSE, rows |-> {}]

Ready == phase \in {"ready", "done"} /\ count < MaxRequests
Keys(route) == IF route = "id" THEN {"1"} ELSE {"target-old", "target-new", "unknown"}

Start(r) ==
    /\ Ready
    /\ request' = r
    /\ resolved' = IF r.route = "id" THEN 1 ELSE ResolveExternal(store, r.key)
    /\ before' = store
    /\ staged' = store
    /\ response' = Response("none", Missing)
    /\ phase' = "validate"
    /\ count' = count + 1
    /\ UNCHANGED store

StartModify ==
    \E route \in {"id", "external"} :
      \E key \in Keys(route), field \in {"principal", "external"}, validity \in {"ok", "pre", "post"}, note \in BOOLEAN :
        /\ (validity = "post" => field = "principal")
        /\ Start([operation |-> "modify", route |-> route, key |-> key,
                   field |-> field, validity |-> validity, note |-> note])

StartDelete ==
    \E route \in {"id", "external"} :
      \E key \in Keys(route) :
        Start([NoRequest EXCEPT !.operation = "delete", !.route = route, !.key = key])

Approve ==
    /\ Ready
    /\ store.loans[1].status = "pending"
    /\ before' = store
    /\ store' = [store EXCEPT !.loans[1].status = "approved",
                    !.projections = @ \cup {1}]
    /\ staged' = store'
    /\ request' = [NoRequest EXCEPT !.operation = "approve"]
    /\ resolved' = 1
    /\ response' = Response("ok", 1)
    /\ phase' = "done"
    /\ count' = count + 1

Finish(code, committed) ==
    /\ store' = committed
    /\ staged' = committed
    /\ response' = Response(code, IF code = "ok" THEN resolved ELSE Missing)
    /\ phase' = "done"
    /\ UNCHANGED <<before, request, resolved, count>>

Stage(nextPhase, nextStore) ==
    /\ staged' = nextStore
    /\ phase' = nextPhase
    /\ UNCHANGED <<store, before, request, resolved, response, count>>

Validate ==
    /\ phase = "validate"
    /\ IF resolved = Missing THEN Finish("missing", store)
       ELSE IF store.loans[resolved].status = "absent" THEN Finish("missing", store)
       ELSE IF store.loans[resolved].status # "pending" THEN Finish("status", store)
       ELSE IF request.operation = "delete" THEN Stage("deleteNotes", staged)
       ELSE IF request.validity = "pre" THEN Finish("pre", store)
       ELSE Stage("assemble", staged)

Assemble ==
    /\ phase = "assemble"
    /\ Stage("save", IF request.field = "principal"
                       THEN [staged EXCEPT !.loans[resolved].principal = 150]
                       ELSE [staged EXCEPT !.loans[resolved].external = "target-new"])

Save ==
    /\ phase = "save"
    /\ IF request.validity = "post" THEN Finish("post", store)
       ELSE Finish("ok", IF request.note THEN [staged EXCEPT !.notes[resolved] = @ + 1] ELSE staged)

DeleteNotes ==
    /\ phase = "deleteNotes"
    /\ Stage("deleteProjection", [staged EXCEPT !.notes[resolved] = 0])

DeleteProjection ==
    /\ phase = "deleteProjection"
    (* Clear this loan's rows in registered tables after projection cleanup, before parent deletion. *)
    /\ Stage("deleteLoan", [staged EXCEPT !.projections = @ \ {resolved},
        !.rows = {r \in @ : r.loan # resolved \/ staged.definitions[r.table] = "absent"}])

DeleteLoan ==
    /\ phase = "deleteLoan"
    /\ IF \E r \in staged.rows : r.loan = resolved /\ staged.definitions[r.table] = "restrict"
       THEN Finish("fk", store)
       ELSE Finish("ok", [staged EXCEPT !.loans[resolved] = NoLoan])

Terminal == phase = "done" /\ count = MaxRequests /\ UNCHANGED vars

Next ==
    \/ StartModify \/ StartDelete \/ Approve \/ Validate \/ Assemble \/ Save
    \/ DeleteNotes \/ DeleteProjection \/ DeleteLoan \/ Terminal

(* Expectations are derived from the request, its entry snapshot, and the rule. *)
AddressedTarget ==
    \/ request.route = "id" /\ request.key = "1"
    \/ request.route = "external" /\ request.key = before.loans[1].external

TargetHadRows == RowsFor(before, 1) # {}
OrdinaryCompletion(operation) ==
    /\ phase = "done"
    /\ request.operation = operation
    /\ AddressedTarget
    /\ TargetHadRows
    /\ before.loans[1].status = "pending"
    /\ request.validity = "ok"

ModifyTrigger(route) == OrdinaryCompletion("modify") /\ request.route = route
DeleteTrigger(route) == OrdinaryCompletion("delete") /\ request.route = route
AnyDelete == OrdinaryCompletion("delete")

OriginalDataReadable(loanId) ==
    \A table \in Tables :
        ReadTable(store, table, loanId) =
            [readable |-> TRUE, rows |-> TableRows(before, table, loanId)]

ModificationObserved ==
    LET old == before.loans[1]
        wanted == [status |-> old.status,
                   principal |-> IF request.field = "principal" THEN 150 ELSE old.principal,
                   external |-> IF request.field = "external" THEN "target-new" ELSE old.external]
    IN /\ response = Response("ok", 1)
       /\ ReadLoan(store, 1) = wanted
       /\ ResolveExternal(store, wanted.external) = 1
       /\ (old.external # wanted.external => ResolveExternal(store, old.external) = Missing)
       /\ OriginalDataReadable(1)

ModifyById == ModifyTrigger("id") => ModificationObserved
ModifyByExternal == ModifyTrigger("external") => ModificationObserved
ModifyByIdUnreached == ~ModifyTrigger("id")
ModifyByExternalUnreached == ~ModifyTrigger("external")

DeletionObserved ==
    /\ response = Response("ok", 1)
    /\ ReadLoan(store, 1).status = "absent"
    /\ ResolveExternal(store, before.loans[1].external) = Missing

DeleteById == DeleteTrigger("id") => DeletionObserved
DeleteByExternal == DeleteTrigger("external") => DeletionObserved
DeleteByIdUnreached == ~DeleteTrigger("id")
DeleteByExternalUnreached == ~DeleteTrigger("external")

SuccessfulDelete == AnyDelete /\ response.code = "ok"

DeleteRows == SuccessfulDelete => RowsFor(store, 1) = {}
DeleteRowsUnreached == ~SuccessfulDelete

DeleteIsolation ==
    SuccessfulDelete =>
        /\ ReadLoan(store, 2) = before.loans[2]
        /\ OriginalDataReadable(2)
        /\ \A table \in Tables : ReadDefinition(store, table) = before.definitions[table]
DeleteIsolationUnreached == ~SuccessfulDelete

StatusTrigger(operation) ==
    /\ phase = "done"
    /\ request.operation = operation
    /\ AddressedTarget
    /\ TargetHadRows
    /\ before.loans[1].status = "approved"

ModifyStatusGuard == StatusTrigger("modify") => response.code = "status" /\ store = before
DeleteStatusGuard == StatusTrigger("delete") => response.code = "status" /\ store = before
ModifyStatusUnreached == ~StatusTrigger("modify")
DeleteStatusUnreached == ~StatusTrigger("delete")

FkRollback == AnyDelete /\ response.code = "fk" => store = before
FkRollbackUnreached == ~(AnyDelete /\ response.code = "fk")

ModifyRollbackTrigger == phase = "done" /\ request.operation = "modify" /\ response.code \in {"pre", "post"}
ModifyRollback == ModifyRollbackTrigger => store = before
ModifyRollbackUnreached == ~ModifyRollbackTrigger

=============================================================================
