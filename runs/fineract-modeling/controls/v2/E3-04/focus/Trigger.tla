------------------------------ MODULE Trigger ------------------------------
EXTENDS Model

TriggerAbsent ==
    ~( /\ MixedObservation
       /\ scenario = "closed"
       /\ state.attempted = <<"A","B">>
       /\ state.completed = {"A"}
       /\ state.errors["A"] = "none"
       /\ state.errors["B"] = "closed" )

=============================================================================
