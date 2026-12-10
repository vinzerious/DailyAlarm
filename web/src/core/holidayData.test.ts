// Ported from DailyAlarmCore/Tests/DailyAlarmCoreTests/HolidayDataTests.swift.
import { readFileSync } from "node:fs";
import { describe, expect, test } from "vitest";
import type { HolidayCalendar, HolidayYear } from "./domain";
import { holidayOn } from "./domain";
import { type HolidayDataError, decodeHolidayData, mergeHolidayData } from "./holidayData";

const file = (calendars: string, version = 1) => `{ "schemaVersion": ${version}, "calendars": [${calendars}] }`;

const validBOT = `{ "id": "bot", "years": [ { "year": 2026, "source": "https://www.bot.or.th/x.pdf",
  "holidays": [ { "date": "2026-01-01", "nameTH": "วันขึ้นปีใหม่", "nameEN": "New Year's Day" } ] } ] }`;

const year = (holidays: string, source = "https://www.bot.or.th/x.pdf") =>
  `{ "year": 2026, "source": "${source}", "holidays": [${holidays}] }`;
const holiday = (date = "2026-01-01", th = "ก", en = "A") => `{ "date": "${date}", "nameTH": "${th}", "nameEN": "${en}" }`;
const calendar = (id = "bot", ...years: string[]) => `{ "id": "${id}", "years": [${years.join(",")}] }`;

describe("decodeHolidayData", () => {
  test("decodes a valid file into Holiday Calendars", () => {
    expect(decodeHolidayData(file(validBOT))).toEqual({
      ok: true,
      calendars: [
        {
          id: "bot",
          years: [{
            year: 2026,
            source: "https://www.bot.or.th/x.pdf",
            holidays: [{ date: "2026-01-01", nameTH: "วันขึ้นปีใหม่", nameEN: "New Year's Day" }],
          }],
        },
      ],
    });
  });

  test("sorts holidays by date and years by year", () => {
    const text = file(`{ "id": "oic", "years": [
      { "year": 2027, "source": "https://a.b/c", "holidays": [${holiday("2027-02-01")}] },
      { "year": 2026, "source": "https://a.b/c", "holidays": [${holiday("2026-05-01")}, ${holiday("2026-01-01")}] } ] }`);
    const result = decodeHolidayData(text);
    if (!result.ok) throw new Error("expected ok");
    expect(result.calendars[0]!.years.map((y) => y.year)).toEqual([2026, 2027]);
    expect(result.calendars[0]!.years[0]!.holidays.map((h) => h.date)).toEqual(["2026-01-01", "2026-05-01"]);
  });

  const invalidFiles: [string, string, HolidayDataError][] = [
    ["not JSON", "nope", { kind: "malformed" }],
    ["missing field", file(`{ "id": "bot" }`), { kind: "malformed" }],
    ["fractional year", file(`{ "id": "bot", "years": [ { "year": 2026.5, "source": "https://a.b", "holidays": [] } ] }`), { kind: "malformed" }],
    ["schema version 2", file(validBOT, 2), { kind: "unsupportedSchemaVersion", version: 2 }],
    ["unknown calendar id", file(calendar("kbank", year(holiday()))), { kind: "unknownCalendar", id: "kbank" }],
    ["duplicate calendar id", file(`${validBOT},${validBOT}`), { kind: "duplicateCalendar", id: "bot" }],
    ["duplicate year", file(calendar("bot", year(holiday()), year(holiday()))), { kind: "duplicateYear", id: "bot", year: 2026 }],
    ["non-https source", file(calendar("bot", year(holiday(), "http://www.bot.or.th/x.pdf"))), { kind: "insecureSource", id: "bot", year: 2026 }],
    ["https source with no host", file(calendar("bot", year(holiday(), "https:///x.pdf"))), { kind: "insecureSource", id: "bot", year: 2026 }],
    ["https source without slashes", file(calendar("bot", year(holiday(), "https:x.pdf"))), { kind: "insecureSource", id: "bot", year: 2026 }],
    ["uppercase scheme (iOS rejects it)", file(calendar("bot", year(holiday(), "HTTPS://a.b"))), { kind: "insecureSource", id: "bot", year: 2026 }],
    ["date that does not exist", file(calendar("bot", year(holiday("2026-02-30")))), { kind: "invalidDate", date: "2026-02-30" }],
    ["date not ISO", file(calendar("bot", year(holiday("1/1/2026")))), { kind: "invalidDate", date: "1/1/2026" }],
    ["date outside its year", file(calendar("bot", year(holiday("2027-01-01")))), { kind: "dateOutsideYear", id: "bot", year: 2026, date: "2027-01-01" }],
    ["empty Thai name", file(calendar("bot", year(holiday("2026-01-01", " ")))), { kind: "emptyName", date: "2026-01-01" }],
    ["empty English name", file(calendar("bot", year(holiday("2026-01-01", "ก", "")))), { kind: "emptyName", date: "2026-01-01" }],
    ["duplicate date", file(calendar("bot", year(`${holiday()},${holiday()}`))), { kind: "duplicateDate", id: "bot", date: "2026-01-01" }],
  ];

  test.each(invalidFiles)("rejects the whole file on any invalid entry: %s", (_name, text, expected) => {
    expect(decodeHolidayData(text)).toEqual({ ok: false, error: expected });
  });

  test("bundled holiday file decodes and covers the published calendar-years", () => {
    const text = readFileSync(new URL("../../../DailyAlarm/Resources/holidays.json", import.meta.url), "utf8");
    const result = decodeHolidayData(text);
    if (!result.ok) throw new Error(JSON.stringify(result.error));
    const covered = new Set(result.calendars.flatMap((c) => c.years.map((y) => `${c.id} ${y.year}`)));
    // Thai Government 2027 is not yet announced by the Cabinet (as of 2026-12): an Uncovered year.
    expect(covered).toEqual(new Set(["thaiGovernment 2026", "bot 2026", "bot 2027", "oic 2026", "oic 2027"]));
    for (const c of result.calendars) {
      for (const y of c.years) {
        expect(y.holidays.length).toBeGreaterThanOrEqual(15);
        expect(holidayOn(c, `${y.year}-12-05`), `${c.id} ${y.year} lacks 5 Dec`).toBeDefined();
      }
    }
  });
});

describe("mergeHolidayData", () => {
  test("incoming replaces each (calendar, year) it contains; other years and calendars are kept", () => {
    const y = (year: number, ...names: string[]): HolidayYear => ({
      year,
      source: "https://example.org/a.pdf",
      holidays: names.map((n, i) => ({ date: `${year}-01-0${i + 1}`, nameTH: n, nameEN: n })),
    });
    const stored: HolidayCalendar[] = [
      { id: "thaiGovernment", years: [y(2026, "old26")] },
      { id: "bot", years: [y(2026, "bot26"), y(2027, "bot27-old")] },
    ];
    const incoming: HolidayCalendar[] = [
      { id: "bot", years: [y(2027, "bot27-new", "bot27-sub")] },
      { id: "oic", years: [y(2027, "oic27")] },
    ];
    expect(mergeHolidayData(stored, incoming)).toEqual([
      { id: "thaiGovernment", years: [y(2026, "old26")] },
      { id: "bot", years: [y(2026, "bot26"), y(2027, "bot27-new", "bot27-sub")] },
      { id: "oic", years: [y(2027, "oic27")] },
    ]);
  });
});
