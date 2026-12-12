--------------------------- MODULE Diagnostic ---------------------------
EXTENDS Trigger

QuarterlyCalendarInterest == TriggerAbsent \/ CalendarInterest
QuarterlyCalendarOwnership == TriggerAbsent \/ CalendarOwnership
OtherCalendarInterest == ~TriggerAbsent \/ CalendarInterest
OtherCalendarOwnership == ~TriggerAbsent \/ CalendarOwnership

=============================================================================
