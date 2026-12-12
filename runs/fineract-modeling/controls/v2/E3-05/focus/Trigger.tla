---- MODULE Trigger ----
EXTENDS Model

TriggerAbsent ==
    LET q == Scenario
        w == OpenDto(readCut,TRUE)
    IN ~(/\ Done /\ IsJob(q)
         /\ q.rate /\ ~q.split /\ ~q.book /\ q.peer = "none"
         /\ readCut.p > 0 /\ readCut.p < Business
         /\ w.opening > 0 /\ Len(w.tx) = 0
         /\ (\E t \in Rows(readCut.rows) :
                 Live(t) /\ t.day = readCut.p /\ t.kind = "int" /\ t.run = w.opening)
         /\ (\A t \in Rows(readCut.rows) : t.day < readCut.p \/ t.kind \in PostingKinds))
====
