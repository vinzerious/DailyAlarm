# 09: Web walking skeleton: create an Alarm and it rings in the browser

Model: opus
Effort: high

**Spec:** docs/specs/0002-web-version.md

**What to build:** User creates/edits/deletes/toggles Alarms (time, Repeat Days, label, Holiday Calendar) saved in localStorage; while the page is open a due Alarm rings with full-screen view, looping tone and notification; Stop and 9-min Snooze; missed rings within 10 min ring on return.

**Blocked by:** 08

**Status:** done

- [x] List shows each Alarm with next ring; editor defaults Mon–Fri + Thai Government
- [x] One-time Alarm pins its date on save
- [x] Ring overlay + Web Audio tone + Notification (when permitted); Stop / Snooze 9 min
- [x] "Rings only while open" banner; notification permission button
- [x] Verified in a browser: Alarm due in ~1 min rings, Snooze re-rings, Stop silences
