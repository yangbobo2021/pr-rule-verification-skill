------------------------------ MODULE Trigger ------------------------------
EXTENDS Model

TriggerAbsent ==
 ~( /\ FirstOk
    /\ s.c = [receivable |-> TRUE, daily |-> TRUE, currentEnd |-> FALSE,
               calendar |-> "annual", year |-> 365, floor |-> 0]
    /\ s.cutoff = 35
    /\ s.h = <<800, 0, 800, 0>>
  )
=============================================================================
