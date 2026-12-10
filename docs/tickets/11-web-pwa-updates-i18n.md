# 11: Web PWA: offline, holiday updates, Thai/English, keep awake

Model: opus
Effort: medium

**Spec:** docs/specs/0002-web-version.md

**What to build:** Installable offline PWA (manifest, icons, service worker), remote holiday updates from the shared GitHub raw URL with strict decode + merge + cache, Thai/English UI by browser language, and Keep screen awake toggle.

**Blocked by:** 09

**Status:** done

- [x] Manifest + service worker; shell served offline after first load
- [x] Remote update decoded strictly, merged per calendar-year, cached; failures silent
- [x] Thai UI when browser language is Thai, else English
- [x] Wake Lock toggle (hidden when unsupported), re-acquired on visibility
- [x] `npm run build` succeeds; verified in a browser
