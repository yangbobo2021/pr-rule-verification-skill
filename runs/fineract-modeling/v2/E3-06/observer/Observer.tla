---------------------------- MODULE Observer ----------------------------
EXTENDS Model

QuarterlyPositiveOmission ==
    ~(Observed /\ scenario = "quarter" /\ pass = 1
      /\ ExpectedP > 0 /\ ExpectedN = 0 /\ Len(ObservedP) = 0
      /\ ~CalendarInterest /\ ~CalendarOwnership)

=============================================================================
