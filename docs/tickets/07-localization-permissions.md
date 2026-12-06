# 07: Thai/English localization and permission onboarding

Model: sonnet
Effort: medium

**Spec:** docs/specs/0001-daily-alarm-mvp.md

**What to build:** All UI strings in Thai and English via a String Catalog, Holiday names shown in the device language, an explanation before requesting AlarmKit authorization, and a denied-state message linking to Settings.

**Blocked by:** 04, 05, 06

**Status:** ready-for-agent

- [ ] String Catalog with th + en for every user-facing string
- [ ] Holiday name: th device → nameTH, else nameEN
- [ ] AlarmKit usage description in Info.plist; pre-permission explanation screen
- [ ] Denied state shows message and opens Settings
