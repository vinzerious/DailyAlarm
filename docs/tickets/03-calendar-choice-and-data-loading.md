# 03: Holiday Calendar choice and strict data loading

Model: opus
Effort: high

**Spec:** docs/specs/0001-daily-alarm-mvp.md

**What to build:** The user picks a Holiday Calendar per Alarm (default Thai Government). The app loads the full bundled data through a strict decoder. A BOT Alarm rings on a Government-only Holiday while a Government Alarm Skips it.

**Blocked by:** 01, 02

**Status:** ready-for-agent

- [ ] `decodeHolidayData` enforces every validation rule in the spec; any failure rejects the whole file
- [ ] Tests: valid file; one test per validation failure; bundled JSON decodes and covers 2026–2027 for all three calendars
- [ ] `planRings` test: same date, Government Alarm Skips, BOT Alarm rings
- [ ] Editor has a calendar picker; replaces the skeleton's sample data with the bundled file
