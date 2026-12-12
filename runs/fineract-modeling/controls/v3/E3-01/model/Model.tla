------------------------------ MODULE Model ------------------------------
EXTENDS Naturals, FiniteSets

VARIABLES profile, layout, origin, phase, completed, db, before, tx, req, resolved, result

vars == <<profile, layout, origin, phase, completed, db, before, tx, req, resolved, result>>
Target == 1
Peer == 2
Loans == {Target, Peer}
Tables == {"single", "multi"}
Profiles == {"created", "reregistered", "registeredNoFK", "mixedFK"}
Layouts == Tables \cup {"both", "empty"}
Origins == {"standalone", "inline", "mixed"}
Statuses == {"missing", "pending", "approved", "rejected"}
Aliases == {"original", "changed", "peer", "none"}
Requests == [operation : {"modify", "delete"},
             route : {"ID", "external"},
             key : {"numeric", "original", "changed", "peer", "none"},
             edit : {"none", "account", "alias", "client", "duplicate"},
             note : BOOLEAN]
NoRequest == [operation |-> "delete", route |-> "ID", key |-> "numeric", edit |-> "none", note |-> FALSE]
LoanType == [status : Statuses, alias : Aliases, account : {"none", "basic", "updated", "peer"},
             client : {"none", "originalOffice", "newOffice"}]
Missing == [status |-> "missing", alias |-> "none", account |-> "none", client |-> "none"]
Submitted(i) == [status |-> "pending", alias |-> IF i = Target THEN "original" ELSE "peer",
                 account |-> IF i = Target THEN "basic" ELSE "peer", client |-> "originalOffice"]

DefinitionType == [entity : {"m_wc_loan"}, column : {"wc_loan_id"},
                   key : {"wc_loan_id", "id"}, fk : {"restrict", "none"}]
RowType == [table : Tables, owner : Loans, id : 1..13, value : {10, 11, 42, 77, 99}]
Row(tab, owner, id, val) == [table |-> tab, owner |-> owner, id |-> id, value |-> val]
TargetRows == (IF layout \in {"single", "both"} THEN {Row("single", Target, Target, 42)} ELSE {})
              \cup (IF layout \in {"multi", "both"}
                   THEN {Row("multi", Target, 11, 10), Row("multi", Target, 12, 77)}
                   ELSE {})
PeerRows == {Row("single", Peer, Peer, 99), Row("multi", Peer, 13, 11)}
Definitions == [t \in Tables |->
                 [entity |-> "m_wc_loan", column |-> "wc_loan_id",
                  key |-> IF t = "single" THEN "wc_loan_id" ELSE "id",
                  fk |-> IF profile = "registeredNoFK" \/ (profile = "mixedFK" /\ t = "multi")
                         THEN "none" ELSE "restrict"]]
DatabaseType == [loans : [Loans -> LoanType],
                 definitions : { [t \in {} |-> "unused"] } \cup [Tables -> DefinitionType],
                 registered : SUBSET Tables,
                 rows : SUBSET RowType, notes : [Loans -> 0..4], projections : SUBSET Loans]
States == {"define", "deregister", "reregister", "populate", "populateLater", "ready",
           "resolve", "load", "guard", "assemble", "validate", "deleteNotes", "deleteProjection",
           "deleteLoan", "commit", "observed"}
Results == {"pending", "ok", "missingExternal", "missingInternal", "wrongStatus", "invalid", "foreignKey"}
Exists(s, i) == i \in Loans /\ s.loans[i].status # "missing"
OwnerRows(s, i) == {row \in s.rows : row.owner = i}
TableRows(s, t, i) == {row \in OwnerRows(s, i) : row.table = t}
OneRow(s, i, j) == {row \in TableRows(s, "multi", i) : row.id = j}
Defined(s, t) == t \in s.registered /\ t \in DOMAIN s.definitions
Scope(s, i, reader) == Exists(s, i) /\ (reader = "both" \/ s.loans[i].client = "originalOffice")
ReadRows(s, t, i, reader) ==
    IF Defined(s, t) /\ Scope(s, i, reader) THEN {TableRows(s, t, i)} ELSE {}
ReadRow(s, i, j) ==
    IF Defined(s, "multi") /\ Scope(s, i, "both") THEN {OneRow(s, i, j)} ELSE {}
ReadByColumn(s, t, i) ==
    IF Defined(s, t) THEN {TableRows(s, t, i)} ELSE {}
ReadLoan(s, i) == IF Exists(s, i) THEN s.loans[i] ELSE Missing
ResolveExternal(s, alias) ==
    LET candidates == {i \in Loans : Exists(s, i) /\ s.loans[i].alias = alias}
    IN IF candidates = {} THEN 0 ELSE CHOOSE i \in candidates : TRUE

Init ==
    /\ profile \in Profiles
    /\ layout \in Layouts
    /\ origin \in IF layout = "empty" THEN {"standalone"} ELSE Origins
    /\ phase = "define"
    /\ completed = 0
    /\ db = [loans |-> [i \in Loans |-> IF i = Peer \/ origin = "standalone" THEN Submitted(i) ELSE Missing],
             definitions |-> [t \in {} |-> "unused"], registered |-> {}, rows |-> {},
             notes |-> [i \in Loans |-> IF i = Peer \/ origin = "standalone" THEN 1 ELSE 0], projections |-> {}]
    /\ before = db
    /\ tx = db
    /\ req = NoRequest
    /\ resolved = 0
    /\ result = "pending"

Define ==
    /\ phase = "define"
    /\ db' = [db EXCEPT !.definitions = Definitions, !.registered = Tables]
    /\ phase' = "populate"
    /\ UNCHANGED <<profile, layout, origin, completed, before, tx, req, resolved, result>>

Deregister ==
    /\ phase = "deregister"
    /\ db' = [db EXCEPT !.registered = {}]
    /\ phase' = "reregister"
    /\ UNCHANGED <<profile, layout, origin, completed, before, tx, req, resolved, result>>

Reregister ==
    /\ phase = "reregister"
    /\ db' = [db EXCEPT !.registered = Tables]
    /\ phase' = "ready"
    /\ UNCHANGED <<profile, layout, origin, completed, before, tx, req, resolved, result>>

Populate ==
    /\ phase = "populate"
    /\ db' = [db EXCEPT !.loans[Target] = IF origin = "standalone" THEN @ ELSE Submitted(Target),
                        !.notes[Target] = IF origin = "standalone" THEN @ ELSE 1,
                        !.rows = PeerRows \cup
                            IF origin = "mixed" THEN {r \in TargetRows : r.id # 12 /\ (layout # "both" \/ r.table = "single")}
                            ELSE TargetRows]
    /\ phase' = IF origin = "mixed" THEN "populateLater" ELSE IF profile = "reregistered" THEN "deregister" ELSE "ready"
    /\ UNCHANGED <<profile, layout, origin, completed, before, tx, req, resolved, result>>

PopulateLater ==
    /\ phase = "populateLater"
    /\ db' = [db EXCEPT !.rows = @ \cup TargetRows]
    /\ phase' = IF profile = "reregistered" THEN "deregister" ELSE "ready"
    /\ UNCHANGED <<profile, layout, origin, completed, before, tx, req, resolved, result>>

PrepareStatus ==
    /\ phase = "ready"
    /\ completed = 0
    /\ CASE db.loans[Target].status = "pending" /\ db.notes[Target] = 1 ->
              \/ db' = [db EXCEPT !.loans[Target].status = "approved", !.projections = @ \cup {Target}]
              \/ db' = [db EXCEPT !.loans[Target].status = "rejected"]
          [] db.loans[Target].status = "approved" ->
              db' = [db EXCEPT !.loans[Target].status = "pending",
                              !.projections = @ \ {Target}, !.notes[Target] = 2]
          [] OTHER -> FALSE
    /\ UNCHANGED <<profile, layout, origin, phase, completed, before, tx, req, resolved, result>>

Begin ==
    /\ (phase = "ready" \/ phase = "observed") /\ completed < 2
    /\ req' \in [operation : {"modify", "delete"}, route : {"ID", "external"},
                  key : {"numeric"} \cup {"original", "changed"},
                  edit : {"none", "account", "alias", "client", "duplicate"}, note : BOOLEAN]
    /\ IF req'.route = "ID" THEN req'.key = "numeric" ELSE req'.key \in {"original", "changed"}
    /\ IF req'.operation = "delete" THEN req'.edit = "none" /\ ~req'.note
       ELSE req'.edit # "none" /\ (req'.note => req'.edit = "account")
    /\ req'.key = "changed" => completed = 1
    /\ before' = db
    /\ tx' = db
    /\ resolved' = 0
    /\ result' = "pending"
    /\ phase' = "resolve"
    /\ UNCHANGED <<profile, layout, origin, completed, db>>

Finish(status, snapshot) ==
    /\ phase' = "observed" /\ completed' = completed + 1
    /\ db' = snapshot /\ result' = status
    /\ UNCHANGED <<profile, layout, origin, before, req, tx>>

Resolution ==
    /\ phase = "resolve"
    /\ resolved' = IF req.route = "ID" THEN Target ELSE ResolveExternal(db, req.key)
    /\ IF resolved' = 0 THEN Finish("missingExternal", db)
       ELSE /\ phase' = "load"
            /\ UNCHANGED <<profile, layout, origin, completed, db, before, tx, req, result>>

Load ==
    /\ phase = "load"
    /\ IF Exists(db, resolved) THEN /\ phase' = "guard" /\ UNCHANGED <<completed, db, result>>
       ELSE Finish("missingInternal", db)
    /\ UNCHANGED <<profile, layout, origin, before, tx, req, resolved>>

RequestAlias == IF req.edit = "duplicate" THEN "peer" ELSE "changed"
ValidRequest ==
    req.edit \notin {"alias", "duplicate"} \/ ResolveExternal(db, RequestAlias) \in {0, resolved}
Guard ==
    /\ phase = "guard"
    /\ IF db.loans[resolved].status # "pending" THEN Finish("wrongStatus", db)
       ELSE IF req.operation = "modify" /\ ~ValidRequest THEN Finish("invalid", db)
       ELSE /\ phase' = IF req.operation = "modify" THEN "assemble" ELSE "deleteNotes"
            /\ UNCHANGED <<completed, db, result>>
    /\ UNCHANGED <<profile, layout, origin, before, tx, req, resolved>>

Assemble ==
    /\ phase = "assemble"
    /\ tx' = CASE req.edit = "account" -> [tx EXCEPT !.loans[resolved].account = "updated"]
                [] req.edit = "client" -> [tx EXCEPT !.loans[resolved].client = "newOffice"]
                [] OTHER -> [tx EXCEPT !.loans[resolved].alias = RequestAlias]
    /\ phase' = "validate"
    /\ UNCHANGED <<profile, layout, origin, completed, db, before, req, resolved, result>>

ValidateAndFlush ==
    /\ phase = "validate"
    /\ tx' = [tx EXCEPT !.notes[resolved] = IF req.note THEN @ + 1 ELSE @]
    /\ phase' = "commit"
    /\ UNCHANGED <<profile, layout, origin, completed, db, before, req, resolved, result>>

DeleteNotes ==
    /\ phase = "deleteNotes"
    /\ tx' = [tx EXCEPT !.notes[resolved] = 0]
    /\ phase' = "deleteProjection"
    /\ UNCHANGED <<profile, layout, origin, completed, db, before, req, resolved, result>>

DeleteProjection ==
    /\ phase = "deleteProjection"
    /\ tx' = [tx EXCEPT !.projections = @ \ {resolved}]
    /\ phase' = "deleteLoan"
    /\ UNCHANGED <<profile, layout, origin, completed, db, before, req, resolved, result>>

DeleteLoan ==
    /\ phase = "deleteLoan"
    /\ LET registeredRows == {row \in OwnerRows(tx, resolved) : row.table \in tx.registered}
           cleaned == [tx EXCEPT !.rows = @ \ registeredRows]
       IN tx' = [cleaned EXCEPT !.loans[resolved] = Missing]
    /\ phase' = "commit"
    /\ UNCHANGED <<profile, layout, origin, completed, db, before, req, resolved, result>>

ReferencesValid(s) ==
    \A row \in s.rows :
        s.definitions[row.table].fk = "restrict" => Exists(s, row.owner)

Commit ==
    /\ phase = "commit"
    /\ IF ReferencesValid(tx) THEN Finish("ok", tx) ELSE Finish("foreignKey", db)
    /\ UNCHANGED resolved

Terminal == phase = "observed" /\ completed = 2 /\ UNCHANGED vars

Next ==
    \/ Define \/ Deregister \/ Reregister \/ Populate \/ PopulateLater \/ PrepareStatus
    \/ Begin \/ Resolution \/ Load \/ Guard \/ Assemble \/ ValidateAndFlush
    \/ DeleteNotes \/ DeleteProjection \/ DeleteLoan \/ Commit \/ Terminal

TypeOK ==
    /\ profile \in Profiles /\ layout \in Layouts /\ origin \in Origins /\ phase \in States
    /\ completed \in 0..2 /\ db \in DatabaseType /\ before \in DatabaseType /\ tx \in DatabaseType
    /\ req \in Requests /\ resolved \in 0..2 /\ result \in Results
    /\ \A s \in {db, before, tx} :
         /\ s.registered \subseteq DOMAIN s.definitions
         /\ \A r \in s.rows :
             /\ r.table \in DOMAIN s.definitions
             /\ r.table = "single" => r.id = r.owner
         /\ \A r, q \in s.rows : (r.table = q.table /\ r.id = q.id) => r = q

Observed == phase = "observed"
HasRows == OwnerRows(before, Target) # {}
TargetsExistingApplication ==
    /\ before.loans[Target].status # "missing"
    /\ req.route = "ID" \/ req.key = before.loans[Target].alias
Applies == Observed /\ HasRows /\ TargetsExistingApplication
Pending == Applies /\ before.loans[Target].status = "pending"
Modify == Pending /\ req.operation = "modify" /\ req.edit # "duplicate"
Delete == Pending /\ req.operation = "delete"
CommittedDelete == Delete /\ result = "ok"
BlockedDelete == Delete /\ result = "foreignKey"
NonPending == Applies /\ before.loans[Target].status \in {"approved", "rejected"}
NonPendingModify == NonPending /\ req.operation = "modify"
NonPendingDelete == NonPending /\ req.operation = "delete"
OfficeChange == Modify /\ req.edit = "client" /\ before.loans[Target].client = "originalOffice"
AliasReadback == Modify /\ req.edit = "alias" /\ before.loans[Target].alias = "original"
RepeatedOldAlias == Observed /\ completed = 2 /\ req.route = "external" /\ req.key = "original"
                    /\ before.loans[Target].alias = "changed"
ZeroRowDelete == Observed /\ TargetsExistingApplication /\ req.operation = "delete"
                 /\ before.loans[Target].status = "pending" /\ ~HasRows
DuplicateModification == Pending /\ req.operation = "modify" /\ req.edit = "duplicate"

ExpectedEdit ==
    CASE req.edit = "account" -> [before.loans[Target] EXCEPT !.account = "updated"]
      [] req.edit = "client" -> [before.loans[Target] EXCEPT !.client = "newOffice"]
      [] OTHER -> [before.loans[Target] EXCEPT !.alias = "changed"]

ModifyCommits ==
    Modify => /\ result = "ok" /\ ReadLoan(db, Target) = ExpectedEdit
              /\ db.notes[Target] = before.notes[Target] + (IF req.note THEN 1 ELSE 0)
ModifyRowsReadable ==
    Modify => /\ OwnerRows(db, Target) = OwnerRows(before, Target)
              /\ \A t \in Tables : ReadRows(db, t, Target, "both") = {TableRows(before, t, Target)}
              /\ \A row \in TableRows(before, "multi", Target) : ReadRow(db, Target, row.id) = {{row}}
ChangedOfficeReadScope ==
    OfficeChange => \A t \in Tables :
        /\ ReadRows(db, t, Target, "both") = {TableRows(before, t, Target)}
        /\ ReadRows(db, t, Target, "originalOffice") = {}
ModifiedAliasResolves ==
    AliasReadback => /\ ResolveExternal(db, "original") = 0 /\ ResolveExternal(db, "changed") = Target
                     /\ ReadLoan(db, Target).alias = "changed"
OldAliasRejected == RepeatedOldAlias => result = "missingExternal" /\ db = before
DuplicateRejected == DuplicateModification => result = "invalid" /\ db = before
DeleteCommits == Delete => result = "ok"
DeletedLoanGone ==
    CommittedDelete => ReadLoan(db, Target) = Missing
                       /\ ResolveExternal(db, before.loans[Target].alias) = 0
DeletedRowsGone ==
    CommittedDelete => /\ OwnerRows(db, Target) = {}
                       /\ \A t \in Tables : ReadByColumn(db, t, Target) = {{}}
DeletedLoanRowsScopedRead ==
    CommittedDelete => \A t \in Tables : ReadRows(db, t, Target, "both") = {}
DeletePreservesOtherRows ==
    Delete => /\ ReadLoan(db, Peer) = ReadLoan(before, Peer)
              /\ OwnerRows(db, Peer) = OwnerRows(before, Peer)
              /\ \A t \in Tables : ReadRows(db, t, Peer, "both") = {TableRows(before, t, Peer)}
              /\ \A row \in TableRows(before, "multi", Peer) : ReadRow(db, Peer, row.id) = {{row}}
DeletePreservesDefinitions ==
    Delete => \A t \in Tables : Defined(db, t) /\ db.definitions[t] = before.definitions[t]
DeleteRollbackIntact == BlockedDelete => db = before
NonPendingModifyRejected == NonPendingModify => result = "wrongStatus"
NonPendingModifyIntact == NonPendingModify => db = before
NonPendingDeleteRejected == NonPendingDelete => result = "wrongStatus"
NonPendingDeleteIntact == NonPendingDelete => db = before
ZeroRowDeleteCommits == ZeroRowDelete => result = "ok" /\ ReadLoan(db, Target) = Missing

UnreachedModify == ~Modify
UnreachedOfficeChange == ~OfficeChange
UnreachedAliasReadback == ~AliasReadback
UnreachedRepeatedOldAlias == ~RepeatedOldAlias
UnreachedDuplicateModification == ~DuplicateModification
UnreachedDelete == ~Delete
UnreachedCommittedDelete == ~CommittedDelete
UnreachedBlockedDelete == ~BlockedDelete
UnreachedNonPendingModify == ~NonPendingModify
UnreachedNonPendingDelete == ~NonPendingDelete
UnreachedZeroRowDelete == ~ZeroRowDelete

=============================================================================
