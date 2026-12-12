------------------------------ MODULE Observer ------------------------------
EXTENDS Model

NoHistoricalMixedRollback ==
    ~( /\ ~SuccessfulAccountRetained
       /\ MixedObservation
       /\ scenario = "closed"
       /\ state.attempted = <<"A","B">>
       /\ state.completed = {"A"}
       /\ state.errors["A"] = "none"
       /\ state.errors["B"] = "closed"
       /\ state.outcome = "failed"
       /\ AccountUnchanged(state.before, db, "A")
       /\ AccountUnchanged(state.before, db, "B")
       /\ LedgerDelta(state.before, db) = ZeroLedger )

=============================================================================
