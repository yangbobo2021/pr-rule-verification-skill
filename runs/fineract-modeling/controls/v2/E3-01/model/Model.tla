------------------------------ MODULE Model ------------------------------
EXTENDS Naturals

A == 17
B == 18
LoanIds == {A, B}
Tables == {"S", "M"}
Origins == {"absent", "created", "rebound", "registeredRestrict",
            "registeredCascade", "registeredNone"}
Clients == {31, 32, 33, 34}
ExternalIds == {"a", "b", "a1", "missing"}
Accounts == {"A0", "A1", "B0"}
Keys == {"id", "external", "missingId", "missingExternal"}
Payloads == {"none", "account", "accountAndDatatable", "externalId",
             "client", "clientOutside", "datatableOnly", "duplicateAccount"}
ValidUpdates == Payloads \ {"none", "datatableOnly", "duplicateAccount"}
Requests == [operation : {"none", "modify", "delete"}, key : Keys, payload : Payloads]
Results == {"waiting", "success", "notFound", "stateRejected", "invalidParameters",
            "duplicateAccount", "constraintFailed"}
Phases == {"ready", "requested", "routed", "validated", "staged", "returned", "observed"}

LoanType == [id : LoanIds, account : Accounts, external : ExternalIds,
             client : Clients, status : {100, 200}]
TableType == [name : Tables, origin : Origins, parent : {"absent", "m_wc_loan"},
              primaryKey : {"wc_loan_id", "id"}, constraint : {"absent", "restrict", "cascade", "none"},
              columns : SUBSET {"wc_loan_id", "id", "Memo", "createdAt", "updatedAt"}]
RowType == [table : Tables, id : {A, B, 101, 102, 103},
            owner : LoanIds, memo : {"s", "sb", "m1", "m2", "mb"}]
DBType == [loans : SUBSET LoanType, tables : [Tables -> TableType], rows : SUBSET RowType,
           notes : SUBSET LoanIds, amortization : SUBSET LoanIds,
           ownedDetails : SUBSET LoanIds, originators : SUBSET LoanIds]

VARIABLES phase, db, before, req, internalId, draft, candidateId, result, returnedId
vars == <<phase, db, before, req, internalId, draft, candidateId, result, returnedId>>

TableDefinition(t, origin) ==
    [name |-> t, origin |-> origin,
     parent |-> IF origin = "absent" THEN "absent" ELSE "m_wc_loan",
     primaryKey |-> IF t = "S" THEN "wc_loan_id" ELSE "id",
     constraint |-> CASE origin = "absent" -> "absent"
                     [] origin = "registeredCascade" -> "cascade"
                     [] origin = "registeredNone" -> "none"
                     [] OTHER -> "restrict",
     columns |-> IF origin = "absent" THEN {}
                 ELSE {"wc_loan_id", "Memo", "createdAt", "updatedAt"}
                      \cup (IF t = "M" THEN {"id"} ELSE {})]

SingleA == [table |-> "S", id |-> A, owner |-> A, memo |-> "s"]
SingleB == [table |-> "S", id |-> B, owner |-> B, memo |-> "sb"]
ManyA1 == [table |-> "M", id |-> 101, owner |-> A, memo |-> "m1"]
ManyA2 == [table |-> "M", id |-> 102, owner |-> A, memo |-> "m2"]
ManyB == [table |-> "M", id |-> 103, owner |-> B, memo |-> "mb"]

InitialDB(s, m, singleCount, multiCount, linked) ==
    [loans |-> {[id |-> A, account |-> "A0", external |-> "a", client |-> 31, status |-> 100],
                 [id |-> B, account |-> "B0", external |-> "b", client |-> 34, status |-> 100]},
     tables |-> [t \in Tables |-> TableDefinition(t, IF t = "S" THEN s ELSE m)],
     rows |-> (IF s # "absent" THEN {SingleB} ELSE {})
              \cup (IF m # "absent" THEN {ManyB} ELSE {})
              \cup (IF singleCount = 1 THEN {SingleA} ELSE {})
              \cup (IF multiCount = 1 THEN {ManyA1}
                     ELSE IF multiCount = 2 THEN {ManyA1, ManyA2} ELSE {}),
     notes |-> {A, B}, amortization |-> {}, ownedDetails |-> {A, B},
     originators |-> IF linked THEN {A} ELSE {}]

Init ==
    /\ \E s, m \in Origins, sc \in 0..1, mc \in 0..2, linked \in BOOLEAN :
        /\ (s = "absent" => sc = 0) /\ (m = "absent" => mc = 0)
        /\ db = InitialDB(s, m, sc, mc, linked)
    /\ phase = "ready"
    /\ before = db /\ draft = db
    /\ req = [operation |-> "none", key |-> "id", payload |-> "none"]
    /\ internalId = 0 /\ candidateId = 0 /\ returnedId = 0
    /\ result = "waiting"

IdsById(state, id) == {loan \in state.loans : loan.id = id}
IdsByExternal(state, ext) == {loan.id : loan \in {l \in state.loans : l.external = ext}}
Loan(state, id) == CHOOSE l \in IdsById(state, id) : TRUE

Approve ==
    /\ phase = "ready"
    /\ Loan(db, A).status = 100
    /\ db' = [db EXCEPT !.loans = (db.loans \ IdsById(db, A))
                       \cup {[Loan(db, A) EXCEPT !.status = 200]},
                       !.amortization = @ \cup {A}]
    /\ UNCHANGED <<phase, before, req, internalId, draft, candidateId, result, returnedId>>

BeginRequest ==
    /\ phase = "ready"
    /\ \E key \in Keys :
         \/ req' = [operation |-> "delete", key |-> key, payload |-> "none"]
         \/ \E p \in Payloads \ {"none"} :
              req' = [operation |-> "modify", key |-> key, payload |-> p]
    /\ phase' = "requested"
    /\ before' = db
    /\ UNCHANGED <<db, internalId, draft, candidateId, result, returnedId>>

ResolveId ==
    /\ phase = "requested"
    /\ internalId' =
        CASE req.key = "id" -> A
          [] req.key = "missingId" -> 19
          [] OTHER ->
               LET matches == IdsByExternal(db, IF req.key = "external" THEN "a" ELSE "missing")
               IN IF matches = {} THEN 0 ELSE CHOOSE id \in matches : TRUE
    /\ phase' = IF internalId' = 0 THEN "returned" ELSE "routed"
    /\ result' = IF internalId' = 0 THEN "notFound" ELSE result
    /\ UNCHANGED <<db, before, req, draft, candidateId, returnedId>>

Validate ==
    /\ phase = "routed"
    /\ result' =
         IF IdsById(db, internalId) = {} THEN "notFound"
         ELSE IF Loan(db, internalId).status # 100 THEN "stateRejected"
         ELSE IF req.operation = "modify" /\ req.payload = "datatableOnly" THEN "invalidParameters"
         ELSE IF req.operation = "modify" /\ req.payload = "duplicateAccount"
              /\ \E other \in db.loans : other.id # internalId /\ other.account = "B0"
              THEN "duplicateAccount"
         ELSE "waiting"
    /\ phase' = IF result' = "waiting" THEN "validated" ELSE "returned"
    /\ UNCHANGED <<db, before, req, internalId, draft, candidateId, returnedId>>

UpdateFields(loan, payload) ==
    [loan EXCEPT !.account = CASE payload \in {"account", "accountAndDatatable"} -> "A1"
                                [] payload = "duplicateAccount" -> "B0"
                                [] OTHER -> @,
                 !.external = IF payload = "externalId" THEN "a1" ELSE @,
                 !.client = CASE payload = "client" -> 32
                               [] payload = "clientOutside" -> 33
                               [] OTHER -> @]

Stage ==
    /\ phase = "validated"
    /\ LET sameLoan == Loan(db, internalId)
           otherLoans == db.loans \ {sameLoan}
       IN draft' =
          IF req.operation = "modify"
          THEN [db EXCEPT !.loans = otherLoans \cup {UpdateFields(sameLoan, req.payload)}]
          ELSE [db EXCEPT !.notes = @ \ {internalId},
                          !.amortization = @ \ {internalId},
                          !.ownedDetails = @ \ {internalId},
                          !.rows = {r \in @ :
                              r.owner # internalId \/ db.tables[r.table].parent # "m_wc_loan"},
                          !.loans = otherLoans]
    /\ phase' = "staged"
    /\ candidateId' = internalId
    /\ UNCHANGED <<db, before, req, internalId, result, returnedId>>

HasRestrict(state, id) ==
    \/ id \in state.originators
    \/ \E r \in state.rows : r.owner = id /\ state.tables[r.table].constraint = "restrict"

Commit ==
    /\ phase = "staged"
    /\ IF req.operation = "delete"
       THEN IF HasRestrict(draft, internalId)
            THEN /\ db' = db /\ result' = "constraintFailed" /\ returnedId' = 0
            ELSE /\ db' = [draft EXCEPT !.rows = {r \in @ :
                                r.owner # internalId \/ db.tables[r.table].constraint # "cascade"}]
                 /\ result' = "success" /\ returnedId' = candidateId
       ELSE /\ db' = draft /\ result' = "success" /\ returnedId' = candidateId
    /\ phase' = "returned"
    /\ UNCHANGED <<before, req, internalId, draft, candidateId>>

Observe ==
    /\ phase = "returned"
    /\ phase' = "observed"
    /\ UNCHANGED <<db, before, req, internalId, draft, candidateId, result, returnedId>>

Next ==
    \/ Approve \/ BeginRequest \/ ResolveId \/ Validate \/ Stage \/ Commit \/ Observe
    \/ /\ phase = "observed" /\ UNCHANGED vars

TypeOK ==
    /\ phase \in Phases
    /\ db \in DBType /\ before \in DBType /\ draft \in DBType
    /\ req \in Requests
    /\ internalId \in {0, A, B, 19}
    /\ candidateId \in {0, A, B} /\ returnedId \in {0, A, B}
    /\ result \in Results
    /\ \A state \in {db, before, draft} :
         \A id \in LoanIds : \A x, y \in IdsById(state, id) : x = y

\* Read models. The scoped reader covers the original customer office.
OwnerExists(state, owner, reader) ==
    /\ IdsById(state, owner) # {}
    /\ (reader = "allOffices" \/ Loan(state, owner).client # 33)

ReadRows(rows) == [found |-> TRUE, rows |-> rows]
MissingRows == [found |-> FALSE, rows |-> {}]

OwnerRows(state, t, owner, child, reader) ==
    IF state.tables[t].parent = "absent" \/ ~OwnerExists(state, owner, reader)
    THEN MissingRows
    ELSE ReadRows({r \in state.rows : r.table = t /\ r.owner = owner
                     /\ (child = 0 \/ state.tables[t].primaryKey # "id" \/ r.id = child)})

PhysicalRows(state, t, owner) ==
    IF state.tables[t].parent = "absent" \/ "wc_loan_id" \notin state.tables[t].columns
    THEN MissingRows
    ELSE ReadRows({r \in state.rows : r.table = t /\ r.owner = owner})

ReadDefinitions(state) ==
    {state.tables[t] : t \in {name \in Tables : state.tables[name].parent # "absent"}}

\* Expectations use original rows and the request, independent of resolved IDs and writes.
OriginalRows(t, owner) == {r \in before.rows : r.table = t /\ r.owner = owner}
AHasRows == \E r \in before.rows : r.owner = A
ExistingRequest ==
    phase = "observed" /\ req.key \in {"id", "external"} /\ AHasRows
EligibleRequest == ExistingRequest /\ Loan(before, A).status = 100
EligibleModify == EligibleRequest /\ req.operation = "modify" /\ req.payload \in ValidUpdates
EligibleDelete == EligibleRequest /\ req.operation = "delete" /\ A \notin before.originators

ModifySucceeds == EligibleModify => result = "success"
ModifyUnreached == ~EligibleModify

ModificationCommitted == EligibleModify /\ result = "success"
ModifyEffectsUnreached == ~ModificationCommitted
ModifyReadback ==
    ModificationCommitted =>
       /\ returnedId = A /\ IdsById(db, A) # {}
       /\ IF req.payload = "externalId"
          THEN /\ IdsByExternal(db, "a") = {} /\ IdsByExternal(db, "a1") = {A}
               /\ Loan(db, A).account = Loan(before, A).account
          ELSE /\ IdsByExternal(db, "a") = {A}
               /\ Loan(db, A).account =
                      (IF req.payload \in {"account", "accountAndDatatable"} THEN "A1"
                       ELSE Loan(before, A).account)
       /\ Loan(db, A).client = CASE req.payload = "client" -> 32
                                    [] req.payload = "clientOutside" -> 33
                                    [] OTHER -> Loan(before, A).client
       /\ \A t \in Tables :
            before.tables[t].parent # "absent" =>
                OwnerRows(db, t, A, 0, "allOffices") = ReadRows(OriginalRows(t, A))
       /\ \A row \in OriginalRows("M", A) :
            OwnerRows(db, "M", A, row.id, "allOffices") = ReadRows({row})

DeleteSucceeds == EligibleDelete => result = "success"
DeleteUnreached == ~EligibleDelete

DeletionCommitted == EligibleDelete /\ result = "success"
DeleteEffectsUnreached == ~DeletionCommitted
DeleteEffects ==
    DeletionCommitted =>
      /\ returnedId = A /\ IdsById(db, A) = {} /\ IdsByExternal(db, "a") = {}
      /\ \A t \in Tables :
           before.tables[t].parent # "absent" =>
             /\ OwnerRows(db, t, A, 0, "allOffices") = MissingRows
             /\ PhysicalRows(db, t, A) = ReadRows({})

OtherObjects ==
    /\ IdsById(db, B) = IdsById(before, B) /\ IdsByExternal(db, "b") = {B}
    /\ ReadDefinitions(db) =
         {before.tables[t] : t \in {name \in Tables : before.tables[name].parent # "absent"}}
    /\ \A t \in Tables :
         before.tables[t].parent # "absent" =>
            OwnerRows(db, t, B, 0, "allOffices") = ReadRows(OriginalRows(t, B))

OtherObjectsOnDelete == EligibleDelete => OtherObjects
OtherObjectsOnCommittedDelete == DeletionCommitted => OtherObjects

NonPending(op) == ExistingRequest /\ req.operation = op /\ Loan(before, A).status # 100
NonPendingModifyUnreached == ~NonPending("modify")
NonPendingDeleteUnreached == ~NonPending("delete")
NonPendingModifyRejected ==
    NonPending("modify") => (result = "stateRejected" /\ returnedId = 0 /\ db = before)
NonPendingDeleteRejected ==
    NonPending("delete") => (result = "stateRejected" /\ returnedId = 0 /\ db = before)

\* Implementation controls for local trace and scenario reachability checks.
NoTargetRows == phase = "observed" /\ req.operation = "delete" /\ req.key \in {"id", "external"}
                /\ ~AHasRows /\ Loan(before, A).status = 100 /\ A \notin before.originators
NoTargetRowsDelete == NoTargetRows => (result = "success" /\ OtherObjects)
MissingKey == phase = "observed" /\ req.key \in {"missingId", "missingExternal"}
MissingKeyRejected == MissingKey => (result = "notFound" /\ returnedId = 0 /\ db = before)
InvalidModify == EligibleRequest /\ req.operation = "modify"
                  /\ req.payload \in {"datatableOnly", "duplicateAccount"}
InvalidModifyRejected ==
    InvalidModify =>
       /\ result = (IF req.payload = "datatableOnly" THEN "invalidParameters" ELSE "duplicateAccount")
       /\ db = before
BlockedDelete ==
    phase = "observed" /\ req.operation = "delete" /\ result = "constraintFailed"
BlockedDeleteRollsBack == BlockedDelete => (returnedId = 0 /\ candidateId = A /\ db = before)
ScopedClientChange == EligibleModify /\ req.payload = "clientOutside"
ScopeChanged ==
    ScopedClientChange =>
      \A t \in Tables :
          before.tables[t].parent # "absent" => OwnerRows(db, t, A, 0, "originalOffice") = MissingRows
=============================================================================
