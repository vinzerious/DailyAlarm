# 02: Compile 2026–2027 holiday data (Thai Government, BOT, OIC)

Model: opus
Effort: high

**Spec:** docs/specs/0001-daily-alarm-mvp.md

**What to build:** The bundled holiday JSON (schema v1 in the spec) containing every Holiday for 2026 and 2027 for all three Holiday Calendars, including substitution days and announced special days, each calendar-year with an official https source URL.

**Blocked by:** None (can start immediately)

**Status:** done (pending user data review)

- [ ] Thai Government 2026 + 2027 from Cabinet / Secretariat announcements
- [ ] BOT 2026 + 2027 financial-institution holidays from bot.or.th announcements
- [ ] OIC 2026 + 2027 from oic.or.th announcements
- [ ] Every Holiday has nameTH and nameEN
- [ ] Any calendar-year not yet officially announced is omitted (becomes Uncovered Date), and noted in the ticket report
- [ ] User reviews the data before release
