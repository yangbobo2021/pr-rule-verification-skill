---- MODULE Observer ----
EXTENDS Model

HistoricalSilentPosting ==
    ~(~SilentJob /\ ~JobBalance
      /\ Scenario.rate /\ ~Scenario.split /\ ~Scenario.book /\ Scenario.peer = "none"
      /\ readCut.p > 0 /\ report.c.interestOpen > 0
      /\ (\E t \in Rows(readCut.rows) :
              Live(t) /\ t.day = readCut.p /\ t.kind = "int" /\ t.run = report.c.interestOpen)
      /\ report.c.selected = 0 /\ report.c.periods = <<>>
      /\ report.c.status = "noNew"
      /\ (\A t \in Rows(readCut.rows) : t.day < readCut.p \/ t.kind \in PostingKinds)
      /\ report.f.ok
      /\ (\E t \in NewEffective(full, readFull) :
              t.kind = "int" /\ t.day > readCut.p /\ t.amt > 0)
      /\ Total(cut.rows, "int") = Total(readCut.rows, "int"))

====
