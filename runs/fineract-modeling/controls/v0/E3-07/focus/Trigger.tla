------------------------------ MODULE Trigger ------------------------------
EXTENDS Model

TriggerAbsent ==
    ~( /\ event.kind = "cash"
       /\ event.result = "ok"
       /\ mode = Pivot
       /\ event.date = Cutoff
       /\ event.date < Today
       /\ event.delta < 0
       /\ \E i \in OldActive : before.a.rows[i].day = event.date )

=============================================================================
