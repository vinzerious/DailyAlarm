# DailyAlarm

An alarm clock that stays silent on days off, as defined by a Thai holiday calendar the user chooses.

## Language

**Alarm**:
A wake-up time plus the weekdays it repeats on, bound to exactly one Holiday Calendar.
_Avoid_: Timer, reminder, schedule

**Repeat Days**:
The set of weekdays on which an Alarm is meant to ring.
_Avoid_: Recurrence, pattern

**Holiday Calendar**:
A named list of Holidays published by one authority: Thai Government, BOT, or OIC.
_Avoid_: Organization, holiday source, region

**Holiday**:
A single date in a Holiday Calendar on which Alarms bound to that calendar do not ring. Includes substitution days and special one-off days.
_Avoid_: Day off, public holiday, bank holiday

**Occurrence**:
One concrete date-and-time on which an Alarm would ring, before Holidays are applied.
_Avoid_: Instance, trigger

**Skip**:
An Occurrence that does not ring because its date is a Holiday in the Alarm's Holiday Calendar, or a Day Off for that Alarm.
_Avoid_: Disable, mute, snooze

**Override**:
A user's choice to make one specific Skipped Occurrence ring anyway.
_Avoid_: Exception, force-ring

**Day Off**:
A single date the user marks as no-ring for one Alarm, independent of any Holiday Calendar.
_Avoid_: Leave, skip-once, vacation

**One-time Alarm**:
An Alarm with no Repeat Days; it rings once at its next Occurrence and ignores Holidays.
_Avoid_: Single alarm, non-repeating alarm

**Snooze**:
Delaying a ringing Alarm so the same ring comes back 9 minutes later. It acts on a ring that is already sounding, never on a future Occurrence (that is a Skip or a Day Off).
_Avoid_: Delay, postpone

**Uncovered Date**:
A date for which the Alarm's Holiday Calendar has no published data; Alarms ring normally on it.
_Avoid_: Missing year, unknown date

## Holiday Calendars

**Thai Government**:
Public holidays set by the Thai Cabinet. Default calendar for new Alarms.

**BOT**:
Financial-institution holidays announced by the Bank of Thailand.
_Avoid_: Bank holidays (ambiguous with Government)

**OIC**:
Holidays announced by the Office of Insurance Commission for insurance companies.
