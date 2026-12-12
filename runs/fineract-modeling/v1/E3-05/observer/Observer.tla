--------------------------- MODULE Observer ---------------------------
EXTENDS Model

NoSilentBatchCandidate ==
    LET window == Window(J.read, J.mode, Opt(scenario))
    IN ~(/\ ~BatchCumulative
         /\ J.task.kind = "batch" /\ J.mode = "dto"
         /\ J.read.pivot > 0 /\ J.read.pivot < J.task.today
         /\ window.raw # <<>> /\ window.hasDtoAnchor /\ window.opening > 0
         /\ InterestRows(window.rows) = <<>>
         /\ ~\E r \in Rows(J.read.rows) : r.day > J.read.pivot
         /\ \E r \in Rows(J.full.rows) :
               /\ r.id \notin IDs(J.prior.rows)
               /\ Active(r) /\ r.kind = "int" /\ r.amount > 0
               /\ J.read.pivot < r.day /\ r.day <= J.task.today)

=============================================================================
