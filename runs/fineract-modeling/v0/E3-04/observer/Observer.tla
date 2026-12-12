----------------------------- MODULE Observer -----------------------------
EXTENDS Model

KeepSuccessfulAccrualAndGLAfterCreditFailure ==
    ~(/\ fault.account = 2
      /\ fault.point = "credit"
      /\ Len(history) = 1
      /\ history[1].attempted = Accounts
      /\ history[1].errors = {2}
      /\ history[1].report = "failed"
      /\ ~KeepSuccessfulAccrualAndGL)

=============================================================================
