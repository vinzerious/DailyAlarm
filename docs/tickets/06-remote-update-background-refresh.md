# 06: Remote data update, background refresh, last-day reminder

Model: opus
Effort: high

**Spec:** docs/specs/0001-daily-alarm-mvp.md

**What to build:** The app fetches the remote holiday JSON, validates it, merges it over stored data per calendar-year, caches it, and re-plans: on launch/foreground and via background refresh. The final scheduled ring in the window prompts the user to open the app.

**Blocked by:** 03

**Status:** done (remote URL unset until a GitHub remote exists)

- [ ] `merge(stored:incoming:)` with tests: incoming replaces per (calendar, year), untouched years kept
- [ ] Invalid remote file is ignored; last good data kept
- [ ] `BGAppRefreshTask` registered; fetch + re-plan in handler
- [ ] Re-plan on foreground
- [ ] Last ring in window carries the open-the-app prompt
