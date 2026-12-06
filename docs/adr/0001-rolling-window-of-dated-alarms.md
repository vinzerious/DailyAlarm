# Schedule a rolling window of dated alarms, not weekly repeats

AlarmKit's weekly repeating schedule cannot exclude specific dates, so it cannot Skip Holidays. Instead the app computes each Occurrence itself and schedules the next 30 days as individual fixed-date alarms, refilling the window on app launch and background refresh. The last scheduled day carries a reminder to open the app, because if neither refill ever runs, alarms stop after 30 days.

## Considered Options

- **Weekly repeat + cancel on Holidays**: AlarmKit cannot cancel a single occurrence of a repeating alarm.
- **Local notifications**: no ring through silent mode / Focus, not a real alarm.
