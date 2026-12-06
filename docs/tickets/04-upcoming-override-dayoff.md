# 04: Upcoming Skips view, Override, Day Off

Model: opus
Effort: medium

**Spec:** docs/specs/0001-daily-alarm-mvp.md

**What to build:** Per Alarm, the user sees upcoming Occurrences in the window with Skip reasons (Holiday name), can Override a Skip to ring anyway, and mark/unmark a Day Off on an ordinary day.

**Blocked by:** 03

**Status:** ready-for-agent

- [ ] Precedence implemented: Day Off → skip; Holiday + Override → ring; Holiday → skip; else ring
- [ ] Tests: Override rings, Day Off skips, Day Off on Holiday skips, removing Override restores Skip
- [ ] Upcoming list screen with toggles; changes persist and trigger re-plan
