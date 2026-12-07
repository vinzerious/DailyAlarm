# Spec 0002: DailyAlarm Web (PWA)

**Status:** ready-for-agent

Grilling decisions Q1–Q9 (2026-12-07) were taken at their recommended answers; any may be revisited.

## Problem Statement

DailyAlarm exists only on iOS 26+. People on Android, older iPhones, or a desktop at work cannot use an alarm that stays silent on Thai holidays from the calendar they choose (Thai Government, BOT, OIC). They still have to switch alarms off the night before each Holiday and remember to switch them back on.

## Solution

A web version of DailyAlarm, installable as a Progressive Web App and usable in any modern browser. It has the same Alarms, Holiday Calendars, Skips, Overrides and Days Off as the iOS app, and plans with the same rules. While the page is open (tab or installed app), a due Alarm rings: a full-screen ring view, a looping tone and a system notification. The user can Stop or Snooze for 9 minutes. The app works offline after the first visit and picks up holiday data updates from the same published file the iOS app uses.

Browsers cannot wake a closed page, so the web version rings only while the page is open. The app says this up front and offers a "Keep screen awake" toggle so a device left on overnight keeps ringing reliably.

## User Stories

1. As a worker, I want to create an Alarm with a time and Repeat Days in my browser, so that I get DailyAlarm without an iPhone.
2. As a worker, I want to bind an Alarm to a Holiday Calendar, so that it follows the holidays my employer observes.
3. As a new user, I want new Alarms to default to the Thai Government calendar and to Mon–Fri, so that the common case needs no setup.
4. As a bank employee, I want to choose the BOT calendar, so that my Alarm Skips bank holidays and rings on Government-only holidays.
5. As an insurance employee, I want to choose the OIC calendar, so that my Alarm follows insurance-industry holidays.
6. As a user, I want my Alarm to Skip Holidays automatically, so that I never have to switch it off and on.
7. As a user, I want substitution days and special one-off days to count as Holidays, so that the Alarm Skips them too.
8. As a user, I want an optional label on an Alarm, so that I can tell my Alarms apart and see the label when it rings.
9. As a user, I want to switch an Alarm on or off without deleting it, so that I can pause it.
10. As a user, I want to edit and delete Alarms, so that I can keep my list current.
11. As a user, I want a One-time Alarm (no Repeat Days) that rings once at its next Occurrence, so that I can set an alarm for tomorrow only.
12. As a user, I want the list to show each Alarm's next ring, so that I know when it will ring next.
13. As a user, I want to see each Alarm's upcoming Occurrences for the next 30 days, with Skipped ones and the Holiday name, so that I trust what the app will do.
14. As a user, I want to Override a Skipped Occurrence, so that the Alarm rings on a Holiday I must work.
15. As a user, I want to mark a Day Off for one Alarm, so that it stays silent on my personal leave.
16. As a user, I want to undo an Override or Day Off, so that I can fix mistakes.
17. As a user, I want Occurrences on Uncovered Dates to ring and be marked as such, so that I'm never left without an alarm because data is missing.
18. As a user, I want a full-screen ring view with the time and label when an Alarm is due, so that I notice it.
19. As a user, I want a looping sound when an Alarm rings, so that it wakes me.
20. As a user, I want a system notification when an Alarm rings and the tab is in the background, so that I notice it while using other tabs or apps.
21. As a user, I want Stop and Snooze (9 minutes), so that I control the alarm like on iOS.
22. As a user, I want an Alarm missed by less than 10 minutes (sleeping laptop, reloaded tab) to ring as soon as the page is back, so that a short gap does not cost me my wake-up.
23. As a user, I want older missed rings dropped quietly, so that I don't get a stack of stale alarms after opening the page in the afternoon.
24. As a user, I want a clear banner explaining that alarms ring only while the page is open, so that I am not caught out.
25. As a user, I want a "Keep screen awake" toggle, so that my device does not sleep and stop the alarm overnight.
26. As a user, I want to grant notification permission from a clear button, so that the browser does not ask me unexpectedly.
27. As a user, I want my Alarms, Overrides and Days Off saved in this browser, so that they survive reloads and restarts.
28. As a user, I want the app to install to my home screen or desktop, so that it opens like an app.
29. As a user, I want the app to work offline after the first visit, so that alarms still work with no network.
30. As a user, I want holiday data to update from the published file when online, so that special Cabinet holidays are respected without an app update.
31. As a user, I want a broken or invalid update to be ignored without harm, so that bad data never removes good holidays.
32. As a Thai speaker, I want the UI and Holiday names in Thai when my browser is Thai, and in English otherwise, so that I read it in my language.
33. As a user in a Buddhist-calendar locale, I want dates planned against the Gregorian calendar, so that holidays still match.
34. As a keyboard or screen-reader user, I want all controls labelled and reachable, so that I can use the app.

## Implementation Decisions

- **Where:** a self-contained web app at the repo root next to the iOS app. Static output, no backend.
- **Stack:** Vite + TypeScript (strict) + Preact for UI + Vitest for tests. No other runtime dependencies. The service worker and manifest are written by hand (no PWA plugin).
- **Holiday data:** the iOS bundled holiday file is the single source of truth. The web build imports it directly, so both apps always ship the same data.
- **Core module** (pure TS, no DOM): a port of DailyAlarmCore with the same glossary names and rules.
  - Types: `LocalDate` (a `yyyy-MM-dd` string, built only by `localDate`/`parseLocalDate`), `Weekday` (Sunday = 1 … Saturday = 7, as iOS), `HolidayCalendarID` (`thaiGovernment` | `bot` | `oic`), `Holiday`, `HolidayYear`, `HolidayCalendar`, `Alarm` (id, hour, minute, repeatDays, label?, calendarID, isEnabled, overrides, daysOff, oneTimeDate?), `PlannedRing` (alarmID, localDate, date, decision).
  - `planRings(alarms, calendars, now, windowDays = 30)`: every Occurrence in `(now, now + windowDays days)` for enabled Alarms, sorted by time. Same order of checks as iOS: Day Off → skip; One-time → ring; Uncovered Date → ring (uncovered); Holiday with Override → ring (override); Holiday → skip; else ring. Uses the browser's local time zone with Gregorian dates (JS `Date` is always Gregorian).
  - `pinOneTime(alarm, now)`: sets `oneTimeDate` for a One-time Alarm to today if its time is still ahead, else tomorrow; clears it for repeating Alarms.
  - `decodeHolidayData(json)`: strict schema version 1. Any invalid entry rejects the whole file with the same error cases as iOS (malformed, unsupported version, unknown calendar, duplicate calendar/year/date, insecure source, invalid date, date outside year, empty name).
  - `mergeHolidayData(stored, incoming)`: incoming replaces stored per (calendar, year).
  - Ringer (`core/ringer.ts`), per Alarm: `RingState` holds `handledUntil[alarmID]` and `snoozes[alarmID]`. `dueRings(alarms, calendars, now, state)` returns each enabled Alarm whose latest ringing Occurrence or snooze lies in `[now − 10 min, now]` and after its `handledUntil` (earliest first; older ones are dropped: the "missed ring" rule). `acknowledge(state, ring, now, "stop" | "snooze")` marks it handled (Snooze sets that Alarm's snooze to now + 9 min; Stop clears it). `resetAlarm` (after save or on/off) marks now handled and cancels the snooze; `forgetAlarm` after delete.
- **Storage:** `localStorage`, versioned JSON keys, read and written only by one small store module. It holds: Alarms (sets stored as arrays; dates as `yyyy-MM-dd`), cached remote holiday data, the `RingState` (per-Alarm handled time and snooze, so a snooze survives a reload), keep-awake preference. Corrupt stored data is ignored (start empty) instead of crashing.
- **Ringer:** a one-second clock on the page; what rings is derived from `dueRings` (one ring view at a time, earliest first). A ring keeps ringing, also across a reload within the grace period, until Stop or Snooze acknowledges it. Tone: Web Audio oscillator, looping beeps while the ring view shows. Notification: shown when permission is granted, through the service worker registration if there is one, tagged per ring (Alarm + time) so a reload does not duplicate it. Stop on a One-time Alarm switches it off.
- **Wake Lock:** optional toggle using the Screen Wake Lock API. The lock is re-acquired when the page becomes visible again. The toggle is hidden when the browser does not support it.
- **Holiday updates:** on start and when the page becomes visible (at most every 6 hours), fetch the same GitHub raw URL as iOS with `cache: no-store`. Decode strictly, merge over the bundled data, cache the result. Failures are silent: the app keeps the bundled and cached data.
- **Holidays screen (settings):** a calendar button in the list header opens it. Pick a Holiday Calendar and a year (published years plus this year and next) to see every Holiday with its date, name and official source; past ones are dimmed. A year not yet published says so (its dates are Uncovered and ring normally). "Check for updates" fetches the shared file now and reports updated / up to date / couldn't check.
- **PWA:** web manifest (name, icons, `display: standalone`, theme colours) and a service worker. The worker pre-caches the built app shell (bypassing the HTTP cache), serves assets cache-first and pages network-first with the cached shell as offline fallback, so a new build shows at once. The cache name hashes the build, so a new build replaces the old cache. The holiday file is fetched by the page, never cached by the worker.
- **Localization:** the first of the browser's preferred languages (`navigator.languages`) that the app supports, Thai or English; English when neither is listed. One strings table per language. Holiday names use `nameTH`/`nameEN` the same way.
- **Screens:** Alarm list (time, label, Repeat Days, calendar, next ring, on/off switch); Alarm editor (time, Repeat Days chips, label, calendar, delete); Upcoming (30-day Occurrences for one Alarm with Override / Day Off actions); Ring overlay; settings strip (notifications, keep awake, ring-only-while-open notice).

## Testing Decisions

- Good tests call only the public core functions with concrete dates and check outputs. They never test private helpers or DOM details.
- **Seam 1 (core, main seam):** `planRings`, `pinOneTime`, and the ringer (`dueRings`, `acknowledge`, `resetAlarm`, `forgetAlarm`). Port the iOS `PlanRingsTests` cases one-for-one (Skip on Holiday, calendar choice, substitution day, Override, Day Off, Day Off on Holiday, One-time on Holiday, Uncovered Date, disabled Alarm, window bounds, past Occurrence today excluded, Repeat Days filtering, real bundled data end-to-end). Add ringer cases: due exactly on time and 10 min late (inclusive), dropped after 11 min, handled not repeated, Skips never due, two Alarms at the same minute both ring, snooze is per Alarm, a disabled Alarm's snooze does not ring, save cancels a snooze.
- **Seam 2 (core):** `decodeHolidayData` + `mergeHolidayData`. Port the iOS `HolidayDataTests` cases, including "bundled file decodes; BOT and OIC cover 2026–2027, Thai Government 2026 (2027 is not yet announced)". The insecure-source rule matches iOS exactly (lowercase `https` scheme and a host).
- Tests run with the time zone pinned to `Asia/Bangkok` so results do not depend on the machine.
- UI, ringer, wake lock and service worker are checked by running the built app in a browser (create an Alarm due in about a minute; see it ring; Snooze; Stop; Upcoming shows Holiday Skips; Override flips a Skip to ring). There are no automated DOM tests.
- Prior art: the iOS core test suites.

## Out of Scope

- Ringing when the page or browser is closed (needs Web Push and a server).
- Sync between devices or with the iOS app; accounts.
- Deploying or hosting (separate, approved step).
- Custom sounds, volume control, vibration patterns.

## Further Notes

- Planning uses a 30-day window, like iOS (ADR 0001). On the web the window is rebuilt every tick, so it never runs out while the page is open.
- The holiday update URL and the data schema are shared with iOS. A schema change must update both decoders.
