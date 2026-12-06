# 01: Walking skeleton: one repeating Alarm rings and Skips a Holiday

Model: opus
Effort: high

**Spec:** docs/specs/0001-daily-alarm-mvp.md

**What to build:** A user can create a repeating Alarm (time, Repeat Days, optional label), toggle it on/off, edit and delete it, and the app schedules AlarmKit alarms for the next 30 days, Skipping Holidays from a minimal bundled Thai Government sample. Snooze is 9 minutes.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] XcodeGen `project.yml` generates an iOS 26 app target that depends on the local `DailyAlarmCore` package; builds with `DEVELOPER_DIR=/Applications/Xcode-beta.app`
- [ ] `DailyAlarmCore` exposes `Alarm`, `LocalDate`, `Weekday`, `Holiday`, `HolidayCalendar`, `HolidayCalendarID`, `PlannedRing`, `planRings(...)`
- [ ] `planRings` tests (Swift Testing): Repeat Days filtering, Skip on Holiday, disabled Alarm yields nothing, window is `[now, now+30d)`, today's Occurrence at/before `now` excluded
- [ ] SwiftData model persists Alarms; list + editor screens work
- [ ] AlarmKit adapter cancels app-owned alarms and schedules each ringing PlannedRing as a fixed-date alarm with label and 9-min snooze
- [ ] Re-plan runs on launch and on every Alarm edit
- [ ] `swift test` passes; app builds for simulator
