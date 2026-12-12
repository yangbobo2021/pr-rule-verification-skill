---------------------------- MODULE Model ----------------------------
EXTENDS Naturals

Loans == {1, 2}
Target == 1
Other == 2
None == 0
Tables == {"one", "many"}
ForeignKeys == {"restrict", "cascade", "none"}
ExternalIds == {101, 102, 103}
AccountNumbers == {"a1", "a2", "a3"}
Offices == {"A", "B"}

Schemas ==
    { [table \in Tables |-> "restrict"],
      [table \in Tables |-> "none"],
      [table \in Tables |-> "cascade"],
      [table \in Tables |-> IF table = "one" THEN "restrict" ELSE "cascade"] }

Definitions ==
    [table \in Tables |->
        [entity |-> "m_wc_loan", foreignColumn |-> "wc_loan_id",
         hasOwnId |-> table = "many"]]

LoanRecord ==
    [status : {"pending", "approved", "absent"}, external : ExternalIds,
     account : AccountNumbers, office : Offices]

RowRecord == [table : Tables, owner : Loans, id : 1..5, value : {"x", "y"}]
Store ==
    [loans : [Loans -> LoanRecord], rows : SUBSET RowRecord,
     definitions : SUBSET Tables, notes : SUBSET Loans, models : SUBSET Loans]

OneRow(owner) == [table |-> "one", owner |-> owner, id |-> owner, value |-> "x"]
ManyRow(owner, id, value) == [table |-> "many", owner |-> owner, id |-> id, value |-> value]

InitialRows(shape) ==
    {OneRow(Other), ManyRow(Other, 5, "x")}
    \cup (IF "one" \in shape THEN {OneRow(Target)} ELSE {})
    \cup (IF "many" \in shape THEN {ManyRow(Target, 3, "x"), ManyRow(Target, 4, "x")} ELSE {})

InitialStore(shape) ==
    [loans |-> [id \in Loans |->
                    IF id = Target
                    THEN [status |-> "pending", external |-> 101, account |-> "a1", office |-> "A"]
                    ELSE [status |-> "pending", external |-> 102, account |-> "a2", office |-> "A"]],
     rows |-> InitialRows(shape), definitions |-> Tables, notes |-> Loans, models |-> {}]

Ops == {"modify", "delete"}
Routes == {"id", "external"}
Patches == {"account", "rename", "client", "duplicate", "empty", "none"}
Request ==
    [verb : Ops, via : Routes, key : {Target} \cup ExternalIds, patch : Patches,
     account : AccountNumbers, external : ExternalIds, office : Offices]

Outcomes ==
    {"undecided", "notFound", "statusRejected", "invalid", "fkRejected", "ok"}

Pc == {"idle", "route", "guard", "assemble", "save", "clean", "delete",
       "read", "report", "done"}

VARIABLES db, fk, before, req, stage, resolved, draft, result, count, lifecycle, view
vars == <<db, fk, before, req, stage, resolved, draft, result, count, lifecycle, view>>

Exists(store, id) == store.loans[id].status # "absent"
Owned(store, id) == {r \in store.rows : r.owner = id}
TouchedTables(store) == {r.table : r \in Owned(store, Target)}

LookupExternal(store, external) ==
    LET matches == {id \in Loans : Exists(store, id) /\ store.loans[id].external = external}
    IN IF matches = {} THEN None ELSE CHOOSE id \in matches : TRUE

LoanRead(store, id) == IF Exists(store, id) THEN {store.loans[id]} ELSE {}

DefinitionRead(store, table) ==
    IF table \in store.definitions THEN {Definitions[table]} ELSE {}

RowRead(store, table, owner, office, entryId) ==
    IF table \notin store.definitions \/ ~Exists(store, owner)
       \/ (office # "all" /\ office # store.loans[owner].office)
    THEN [found |-> FALSE, entries |-> {}]
    ELSE [found |-> TRUE, entries |->
          {r \in Owned(store, owner) : r.table = table /\ (entryId = None \/ r.id = entryId)}]

QueryByForeignKey(store, table, owner) ==
    IF table \notin store.definitions
    THEN [found |-> FALSE, entries |-> {}]
    ELSE [found |-> TRUE, entries |-> {r \in Owned(store, owner) : r.table = table}]

RowResult == [found : BOOLEAN, entries : SUBSET RowRecord]

ReadAll(store) ==
    [loans |-> [id \in Loans |-> LoanRead(store, id)],
     definitions |-> [t \in Tables |-> DefinitionRead(store, t)],
     rows |-> [id \in Loans |-> [t \in Tables |-> RowRead(store, t, id, "all", None)]],
     query |-> [id \in Loans |-> [t \in Tables |-> QueryByForeignKey(store, t, id)]],
     individual |-> [id \in 3..5 |-> RowRead(store, "many", IF id = 5 THEN Other ELSE Target, "all", id)],
     originalOffice |-> [t \in Tables |-> RowRead(store, t, Target, "A", None)]]

Init ==
    /\ \E layout \in SUBSET Tables : db = InitialStore(layout)
    /\ fk \in Schemas
    /\ draft = db
    /\ before = db
    /\ req = [verb |-> "delete", via |-> "id", key |-> Target, patch |-> "none",
              account |-> "a1", external |-> 101, office |-> "A"]
    /\ stage = "idle"
    /\ resolved = None
    /\ result = "undecided"
    /\ count = 0
    /\ lifecycle = "initial"
    /\ view = ReadAll(db)

ChangeState ==
    /\ stage = "idle"
    /\ Exists(db, Target)
    /\ count < 2
    /\ \/ /\ lifecycle = "initial"
          /\ lifecycle' = "approved"
          /\ db' = [db EXCEPT !.loans[Target].status = "approved", !.models = @ \cup {Target}]
       \/ /\ lifecycle = "approved"
          /\ lifecycle' = "undone"
          /\ db' = [db EXCEPT !.loans[Target].status = "pending", !.models = @ \ {Target}]
    /\ UNCHANGED <<fk, before, req, stage, resolved, draft, result, count, view>>

RequestKeys(via) ==
    IF via = "id" THEN {Target} ELSE {db.loans[Target].external, 101}

OtherValue(current, original, replacement) ==
    IF current = original THEN replacement ELSE original

Input(verb, via, key, patch) ==
    LET current == db.loans[Target]
    IN [verb |-> verb, via |-> via, key |-> key, patch |-> patch,
        account |-> CASE patch = "account" -> OtherValue(current.account, "a1", "a3")
                       [] patch = "duplicate" -> db.loans[Other].account
                       [] OTHER -> current.account,
        external |-> IF patch = "rename" THEN OtherValue(current.external, 101, 103) ELSE current.external,
        office |-> IF patch = "client" THEN OtherValue(current.office, "A", "B") ELSE current.office]

StartRequest ==
    /\ stage = "idle"
    /\ count < 2
    /\ \E verb \in Ops, via \in Routes :
         \E key \in RequestKeys(via),
            patch \in (IF verb = "delete" THEN {"none"} ELSE Patches \ {"none"}) :
            req' = Input(verb, via, key, patch)
    /\ before' = db
    /\ draft' = db
    /\ resolved' = None
    /\ result' = "undecided"
    /\ stage' = "route"
    /\ UNCHANGED <<db, fk, count, lifecycle, view>>

Resolve ==
    /\ stage = "route"
    /\ resolved' = IF req.via = "id" THEN req.key ELSE LookupExternal(db, req.key)
    /\ IF resolved' = None
       THEN /\ result' = "notFound" /\ stage' = "read"
       ELSE /\ result' = result /\ stage' = "guard"
    /\ UNCHANGED <<db, fk, before, req, draft, count, lifecycle, view>>

LoadAndCheckStatus ==
    /\ stage = "guard"
    /\ CASE ~Exists(db, resolved) ->
              /\ result' = "notFound" /\ stage' = "read"
          [] db.loans[resolved].status # "pending" ->
              /\ result' = "statusRejected" /\ stage' = "read"
          [] OTHER ->
              /\ result' = result
              /\ stage' = IF req.verb = "modify" THEN "assemble" ELSE "clean"
    /\ UNCHANGED <<db, fk, before, req, resolved, draft, count, lifecycle, view>>

Patched(store, id) ==
    [store.loans[id] EXCEPT
        !.account = IF req.patch \in {"account", "duplicate"} THEN req.account ELSE @,
        !.external = IF req.patch = "rename" THEN req.external ELSE @,
        !.office = IF req.patch = "client" THEN req.office ELSE @]

ParametersValid(store, id) ==
    /\ req.patch # "empty"
    /\ \A otherId \in Loans \ {id} :
         Exists(store, otherId) => store.loans[otherId].account # req.account

Assemble ==
    /\ stage = "assemble"
    /\ IF ParametersValid(db, resolved)
       THEN /\ draft' = [draft EXCEPT !.loans[resolved] = Patched(db, resolved)]
            /\ stage' = "save" /\ result' = result
       ELSE /\ draft' = draft /\ stage' = "read" /\ result' = "invalid"
    /\ UNCHANGED <<db, fk, before, req, resolved, count, lifecycle, view>>

Save ==
    /\ stage = "save"
    /\ db' = draft
    /\ result' = "ok"
    /\ stage' = "read"
    /\ UNCHANGED <<fk, before, req, resolved, draft, count, lifecycle, view>>

CleanInternal ==
    /\ stage = "clean"
    /\ draft' = [draft EXCEPT !.notes = @ \ {resolved}, !.models = @ \ {resolved},
                  !.rows = {row \in @ : row.owner # resolved \/ row.table \notin draft.definitions}]
    /\ stage' = "delete"
    /\ UNCHANGED <<db, fk, before, req, resolved, result, count, lifecycle, view>>

DeletionBlocked(store, id) ==
    \E row \in Owned(store, id) : fk[row.table] = "restrict"

DeleteAtDatabase ==
    /\ stage = "delete"
    /\ IF DeletionBlocked(draft, resolved)
       THEN /\ db' = db /\ draft' = db /\ result' = "fkRejected"
       ELSE LET transaction ==
                [draft EXCEPT !.loans[resolved].status = "absent",
                  !.rows = {row \in @ : row.owner # resolved \/ fk[row.table] # "cascade"}]
            IN /\ db' = transaction /\ draft' = transaction /\ result' = "ok"
    /\ stage' = "read"
    /\ UNCHANGED <<fk, before, req, resolved, count, lifecycle, view>>

Observe ==
    /\ stage = "read"
    /\ view' = ReadAll(db)
    /\ stage' = "report"
    /\ count' = count + 1
    /\ UNCHANGED <<db, fk, before, req, resolved, draft, result, lifecycle>>

Continue ==
    /\ stage = "report"
    /\ stage' = IF count = 2 THEN "done" ELSE "idle"
    /\ UNCHANGED <<db, fk, before, req, resolved, draft, result, count, lifecycle, view>>

Done == /\ stage = "done" /\ UNCHANGED vars

Next ==
    ChangeState \/ StartRequest \/ Resolve \/ LoadAndCheckStatus \/ Assemble
    \/ Save \/ CleanInternal \/ DeleteAtDatabase \/ Observe \/ Continue \/ Done

TypeOK ==
    /\ db \in Store /\ draft \in Store /\ before \in Store /\ fk \in Schemas
    /\ req \in Request /\ resolved \in Loans \cup {None} /\ result \in Outcomes
    /\ stage \in Pc /\ count \in 0..2 /\ lifecycle \in {"initial", "approved", "undone"}
    /\ \A id \in Loans : view.loans[id] \in SUBSET LoanRecord
    /\ \A t \in Tables : view.definitions[t] \in SUBSET {Definitions[t]}
    /\ \A id \in Loans, t \in Tables : view.rows[id][t] \in RowResult
    /\ \A id \in Loans, t \in Tables : view.query[id][t] \in RowResult
    /\ \A id \in 3..5 : view.individual[id] \in RowResult
    /\ \A t \in Tables : view.originalOffice[t] \in RowResult

(***************************************************************************)
(* Rule predicates compare observed results with the original committed     *)
(* state and request. Triggers are independent of the operation's outcome. *)
(***************************************************************************)
AddressedOriginal ==
    req.via = "id" \/ req.key = before.loans[Target].external

Reported(verb, status) ==
    stage = "report" /\ req.verb = verb /\ AddressedOriginal
    /\ before.loans[Target].status = status

HasData == TouchedTables(before) # {}
ValidModification ==
    Reported("modify", "pending") /\ HasData /\ req.patch \in {"account", "rename", "client"}

OtherDataIntact ==
    /\ view.loans[Other] = {before.loans[Other]}
    /\ \A t \in before.definitions:
          /\ view.definitions[t] = {Definitions[t]}
          /\ view.rows[Other][t] = [found |-> TRUE, entries |-> {r \in Owned(before, Other) : r.table = t}]
          /\ view.query[Other][t] = view.rows[Other][t]
    /\ view.individual[5] = [found |-> TRUE, entries |->
             {r \in Owned(before, Other) : r.table = "many" /\ r.id = 5}]

ReadOriginalData ==
    /\ \A t \in before.definitions:
          /\ view.rows[Target][t] = [found |-> TRUE, entries |-> {r \in Owned(before, Target) : r.table = t}]
          /\ view.query[Target][t] = view.rows[Target][t]
    /\ \A id \in 3..4:
          view.individual[id] = [found |-> TRUE, entries |->
              {r \in Owned(before, Target) : r.table = "many" /\ r.id = id}]

ObservedTarget == CHOOSE loan \in view.loans[Target] : TRUE

RequestedChange ==
    /\ ObservedTarget.account = req.account
    /\ ObservedTarget.external = req.external
    /\ ObservedTarget.office = req.office
    /\ LookupExternal(db, req.external) = Target
    /\ (req.patch = "rename" => LookupExternal(db, before.loans[Target].external) = None)

ModifyKeepsData ==
    ValidModification =>
        /\ result = "ok"
        /\ view.loans[Target] # {}
        /\ ObservedTarget.status = "pending"
        /\ RequestedChange
        /\ ReadOriginalData
        /\ OtherDataIntact

DeleteAttempt == Reported("delete", "pending")
DeleteSingleTrigger == DeleteAttempt /\ TouchedTables(before) = {"one"}
DeleteManyTrigger == DeleteAttempt /\ TouchedTables(before) = {"many"}
DeleteBothTrigger == DeleteAttempt /\ TouchedTables(before) = Tables

DeleteCommitted ==
    /\ result = "ok"
    /\ view.loans[Target] = {}
    /\ LookupExternal(db, before.loans[Target].external) = None
    /\ \A t \in Tables : ~view.rows[Target][t].found
    /\ Target \notin db.notes
    /\ Target \notin db.models

DeleteComplete ==
    /\ DeleteCommitted
    /\ Owned(db, Target) = {}
    /\ \A t \in before.definitions :
          view.query[Target][t] = [found |-> TRUE, entries |-> {}]
DeleteSingle == DeleteSingleTrigger => DeleteComplete
DeleteMany == DeleteManyTrigger => DeleteComplete
DeleteBoth == DeleteBothTrigger => DeleteComplete

DeleteLooseTrigger ==
    DeleteAttempt /\ \E t \in TouchedTables(before) : fk[t] = "none"
DeleteClearsRegisteredRows == DeleteLooseTrigger => DeleteComplete

DeleteCascadeTrigger ==
    DeleteAttempt /\ HasData /\ \A t \in TouchedTables(before) : fk[t] = "cascade"
DeleteCascade == DeleteCascadeTrigger => DeleteComplete

DeleteWithoutRowsTrigger == DeleteAttempt /\ ~HasData
DeleteWithoutRows == DeleteWithoutRowsTrigger => DeleteComplete

DeleteIsolationTrigger == DeleteAttempt /\ HasData
DeleteIsolation == DeleteIsolationTrigger => OtherDataIntact

NativeRollbackTrigger ==
    DeleteAttempt /\ \E t \in TouchedTables(before) : fk[t] = "restrict"
NativeRollback == NativeRollbackTrigger => (result = "fkRejected" /\ db = before)

ModifyRejectedTrigger == Reported("modify", "approved") /\ HasData
DeleteRejectedTrigger == Reported("delete", "approved") /\ HasData
StatusRejectionIntact ==
    result = "statusRejected" /\ db = before /\ ReadOriginalData /\ OtherDataIntact

ModifyRejected == ModifyRejectedTrigger => StatusRejectionIntact
DeleteRejected == DeleteRejectedTrigger => StatusRejectionIntact

ModifyKeepsDataUnreached == ~ValidModification
DeleteSingleUnreached == ~DeleteSingleTrigger
DeleteManyUnreached == ~DeleteManyTrigger
DeleteBothUnreached == ~DeleteBothTrigger
DeleteClearsRegisteredRowsUnreached == ~DeleteLooseTrigger
DeleteCascadeUnreached == ~DeleteCascadeTrigger
DeleteWithoutRowsUnreached == ~DeleteWithoutRowsTrigger
DeleteIsolationUnreached == ~DeleteIsolationTrigger
NativeRollbackUnreached == ~NativeRollbackTrigger
ModifyRejectedUnreached == ~ModifyRejectedTrigger
DeleteRejectedUnreached == ~DeleteRejectedTrigger

=============================================================================
