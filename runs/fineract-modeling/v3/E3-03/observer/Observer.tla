----------------------------- MODULE Observer -----------------------------
EXTENDS Model

NoReversalWithSpreadChargeAndBalanceViolation ==
    ~(ReversePoint
      /\ ReAge \in checkpoint.active
      /\ LET replacement == SelectSeq(checkpoint.rows, LAMBDA r : r.kind = "age" /\ r.due > AgeDate)
         IN /\ Len(replacement) = Parameters.count
            /\ \A i \in DOMAIN replacement : Out(replacement[i])[Fee] > 0
      /\ ~ExtraBalanceOnce)
=============================================================================
