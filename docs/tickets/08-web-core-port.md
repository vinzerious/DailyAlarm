# 08: Web core: port planning + holiday data logic to TypeScript

Model: opus
Effort: high

**Spec:** docs/specs/0002-web-version.md

**What to build:** A pure TypeScript core in the web app that plans Occurrences and decodes/merges holiday data exactly like DailyAlarmCore, plus the in-page ringer rules (`dueRings`: missed-ring grace, per-Alarm snooze and handled state). Proven by Vitest suites ported from the iOS tests.

**Blocked by:** None (can start immediately)

**Status:** done

- [x] Vite + TS (strict) + Preact + Vitest project scaffolded in `web/`; `npm test` runs with TZ pinned to Asia/Bangkok
- [x] Core exposes `LocalDate`, `Weekday`, `Alarm`, `Holiday`, `HolidayCalendar`, `PlannedRing`, `planRings`, `pinOneTime`, `decodeHolidayData`, `mergeHolidayData`, and the ringer (`dueRings`, `acknowledge`, `resetAlarm`, `forgetAlarm`)
- [x] iOS `PlanRingsTests` and `HolidayDataTests` cases ported; ringer cases added
- [x] Bundled iOS holiday file decodes; BOT/OIC cover 2026–2027, Thai Government 2026 (2027 unannounced = Uncovered)
