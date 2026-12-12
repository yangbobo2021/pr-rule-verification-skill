------------------------------ MODULE Trigger ------------------------------
EXTENDS Model

TriggerAbsent == SharedRRUnreached
TriggerOrBalance == TriggerAbsent \/ SharedCreditRR

=============================================================================
