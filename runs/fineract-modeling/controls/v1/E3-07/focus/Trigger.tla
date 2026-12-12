---- MODULE Trigger ----
EXTENDS Model

TriggerAbsent ==
    ~( /\ Limited
       /\ last.kind = "success"
       /\ last.amount > 0
       /\ last.day >= Cutoff
       /\ \E r \in last.before.accrual :
              /\ r.account = 1
              /\ r.day >= last.day
              /\ Key(r) \notin last.before.reversed
              /\ Origin(last.before.flows, r.day) # Origin(db.flows, r.day) )

====
