---- MODULE Diagnostic ----
EXTENDS Trigger

QuietInterestPosted ==
    TriggerAbsent \/
    (/\ report.c.ok
     /\ (\E t \in NewEffective(cut,readCut) :
             t.kind = "int" /\ readCut.p < t.day /\ t.day <= Business /\ t.amt > 0))
====
