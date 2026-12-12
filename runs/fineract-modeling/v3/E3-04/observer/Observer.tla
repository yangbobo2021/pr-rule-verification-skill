----------------------------- MODULE Observer -----------------------------
EXTENDS Model

MixedClosureFailure ==
    /\ input.target = 2
    /\ input.fault = "closure"
    /\ ~input.poison
    /\ ~input.history
    /\ input.earned[1] > 0
    /\ input.earned[2] > 0
    /\ First
    /\ DueAccounts \subseteq s.attempted
    /\ s.failed = {input.target}
    /\ s.reported = "failed"

ClosedAccountErasesHealthyJournals == ~(MixedClosureFailure /\ ~AccountSuccessBooked)
=============================================================================
