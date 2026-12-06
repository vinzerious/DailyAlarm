# 05: One-time Alarm and Uncovered Date

Model: opus
Effort: medium

**Spec:** docs/specs/0001-daily-alarm-mvp.md

**What to build:** An Alarm with no Repeat Days rings once at its next Occurrence, ignoring Holidays (Day Off still applies). Occurrences on Uncovered Dates ring and are flagged; the app shows a warning naming the calendar and year.

**Blocked by:** 03

**Status:** ready-for-agent

- [ ] Tests: One-time Alarm on a Holiday rings; One-time Alarm after today's time rolls to tomorrow; Uncovered Date rings flagged
- [ ] Warning surfaces in list / upcoming view when any planned Occurrence is uncovered
