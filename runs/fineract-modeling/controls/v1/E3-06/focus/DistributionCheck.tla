------------------------ MODULE DistributionCheck ------------------------
EXTENDS Trigger

SelectedAsRegular(groups,entry) ==
    \E i \in DOMAIN groups :
         /\ groups[i].tag = "regular"
         /\ \E j \in DOMAIN groups[i].rows :
              LET tx == groups[i].rows[j].tx
              IN /\ tx.day = entry[1]
                 /\ tx.kind = "deposit"
                 /\ tx.amount = entry[2]
                 /\ tx.running > 0

CrossMonthDepositSelected ==
    ~TriggerAbsent =>
      LET input == Snapshot(s.oldLedger,InitialTill)
          rows == Running(input.loaded,Order(input.loaded),input.base,TRUE)
          spans == Spans(rows,s.cut)
      IN \A i \in DOMAIN DueQuarters :
           LET p == DueQuarters[i]
               groups == Distribution(spans,p)
           IN \A j \in DOMAIN s.history :
                LET entry == s.history[j]
                IN CrossMonthPositiveDeposit(p,entry) => SelectedAsRegular(groups,entry)

FocusedQuarterDates == TriggerAbsent \/ QuarterDates
=============================================================================
