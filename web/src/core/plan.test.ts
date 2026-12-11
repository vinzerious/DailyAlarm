// Ported from DailyAlarmCore/Tests/DailyAlarmCoreTests/PlanRingsTests.swift.
// Runs with TZ=Asia/Bangkok (see package.json), so local dates match the iOS tests.
import { readFileSync } from "node:fs";
import { describe, expect, test } from "vitest";
import {
  type Alarm,
  type HolidayCalendar,
  type HolidayCalendarID,
  type LocalDate,
  type Weekday,
  WORKDAYS,
  holidayOn,
  localDate,
  rings,
  weekdayExceptions,
} from "./domain";
import { nextRingingOccurrence, pinOneTime, planRings } from "./plan";
import { decodeHolidayData } from "./holidayData";

const at = (y: number, m: number, d: number, h = 0, min = 0) => new Date(y, m - 1, d, h, min);

const SUN = 1, MON = 2, TUE = 3, WED = 4, THU = 5, FRI = 6, SAT = 7;

let nextID = 0;
function alarm(
  hour = 7,
  minute = 0,
  days: Weekday[] = WORKDAYS,
  calendarID: HolidayCalendarID = "thaiGovernment",
  isEnabled = true,
): Alarm {
  return {
    id: `a${nextID++}`, hour, minute, repeatDays: days, calendarID, isEnabled,
    overrides: [], daysOff: [],
  };
}

function calendarWith(
  id: HolidayCalendarID,
  holidays: [LocalDate, string][],
  years = [2026, 2027],
): HolidayCalendar {
  return {
    id,
    years: years.map((year) => ({
      year,
      source: `https://example.org/${year}`,
      holidays: holidays
        .filter(([date]) => date.startsWith(`${year}-`))
        .map(([date, name]) => ({ date, nameTH: name, nameEN: name })),
    })),
  };
}

const government = (holidays: [LocalDate, string][], years?: number[]) =>
  calendarWith("thaiGovernment", holidays, years);

const bundled = () => {
  const text = readFileSync(new URL("../../../DailyAlarm/Resources/holidays.json", import.meta.url), "utf8");
  const result = decodeHolidayData(text);
  if (!result.ok) throw new Error(`bundled data invalid: ${JSON.stringify(result.error)}`);
  return result.calendars;
};

describe("planRings", () => {
  test("rings only on Repeat Days within the window", () => {
    // Mon 2026-12-07 00:00, window of 7 days → Mon..Sun.
    const plan = planRings([alarm(7, 0, [MON, WED])], [government([])], at(2026, 12, 7), 7);
    expect(plan.map((r) => r.localDate)).toEqual(["2026-12-07", "2026-12-09"]);
    expect(plan.map((r) => r.date)).toEqual([at(2026, 12, 7, 7), at(2026, 12, 9, 7)]);
    expect(plan.every((r) => r.decision.kind === "ring")).toBe(true);
  });

  test("Skips an Occurrence on a Holiday in the Alarm's Holiday Calendar", () => {
    const constitution = { date: "2026-12-10", nameTH: "วันรัฐธรรมนูญ", nameEN: "Constitution Day" };
    const cal: HolidayCalendar = {
      id: "thaiGovernment",
      years: [{ year: 2026, source: "https://example.org", holidays: [constitution] }],
    };
    const plan = planRings([alarm(7, 0, [WED, THU, FRI])], [cal], at(2026, 12, 7), 7);
    expect(plan.map((r) => r.decision)).toEqual([
      { kind: "ring" },
      { kind: "skipHoliday", holiday: constitution },
      { kind: "ring" },
    ]);
  });

  test("Holiday Calendar choice matters: a Government-only Holiday Skips Government Alarms, BOT Alarms ring", () => {
    const gov = alarm(7, 0, [MON]);
    const bot = alarm(7, 0, [MON], "bot");
    const plan = planRings(
      [gov, bot],
      [government([["2027-05-10", "Royal Ploughing Day"]]), calendarWith("bot", [])],
      at(2027, 5, 10),
      1,
    );
    expect(rings(plan.find((r) => r.alarmID === gov.id)!.decision)).toBe(false);
    expect(rings(plan.find((r) => r.alarmID === bot.id)!.decision)).toBe(true);
  });

  test("Override rings on its Holiday only; Day Off silences an ordinary day; Day Off wins on a Holiday", () => {
    const cal = government([
      ["2026-12-10", "Constitution Day"],
      ["2026-12-31", "New Year's Eve"],
      ["2027-01-01", "New Year's Day"],
    ]);
    const a = { ...alarm(7, 0, [MON, THU, FRI]), overrides: ["2026-12-10", "2027-01-01"], daysOff: ["2026-12-07", "2027-01-01"] };
    const plan = planRings([a], [cal], at(2026, 12, 6), 30);
    const decisions = new Map(plan.map((r) => [r.localDate, r.decision]));

    const constitution = holidayOn(cal, "2026-12-10")!;
    const newYearsEve = holidayOn(cal, "2026-12-31")!;
    expect(decisions.get("2026-12-07")).toEqual({ kind: "skipDayOff" });
    expect(decisions.get("2026-12-10")).toEqual({ kind: "ringOverride", holiday: constitution });
    expect(decisions.get("2026-12-31")).toEqual({ kind: "skipHoliday", holiday: newYearsEve });
    expect(decisions.get("2027-01-01")).toEqual({ kind: "skipDayOff" });
    expect(decisions.get("2026-12-11")).toEqual({ kind: "ring" });
    expect(rings({ kind: "ringOverride", holiday: constitution })).toBe(true);
    expect(rings({ kind: "skipDayOff" })).toBe(false);

    const restored = planRings([{ ...a, overrides: [] }], [cal], at(2026, 12, 6), 30);
    expect(restored.find((r) => r.localDate === "2026-12-10")!.decision).toEqual({ kind: "skipHoliday", holiday: constitution });
  });

  test("A substitution day is Skipped like any Holiday; the weekend Holiday it replaces Skips weekend Alarms", () => {
    const cal = government([
      ["2026-12-05", "Father's Day"],
      ["2026-12-07", "Substitution for Father's Day"],
    ]);
    const plan = planRings([alarm(7, 0, [SAT, MON, TUE])], [cal], at(2026, 12, 4), 5);
    expect(plan.map((r) => r.localDate)).toEqual(["2026-12-05", "2026-12-07", "2026-12-08"]);
    expect(plan.map((r) => rings(r.decision))).toEqual([false, false, true]);
  });

  test("One-time Alarm rings once on its pinned date, even on a Holiday; Day Off still applies", () => {
    const cal = government([["2026-12-10", "Constitution Day"]]);
    const onHoliday = { ...alarm(7, 0, []), oneTimeDate: "2026-12-10" };
    const dayOff = { ...alarm(8, 0, []), oneTimeDate: "2026-12-11", daysOff: ["2026-12-11"] };
    const passed = { ...alarm(9, 0, []), oneTimeDate: "2026-12-05" };
    const plan = planRings([onHoliday, dayOff, passed], [cal], at(2026, 12, 7), 30);
    expect(plan.map((r) => r.date)).toEqual([at(2026, 12, 10, 7), at(2026, 12, 11, 8)]);
    expect(plan.map((r) => r.decision)).toEqual([{ kind: "ring" }, { kind: "skipDayOff" }]);
  });

  test("Uncovered Date rings and is flagged; covered years still Skip", () => {
    const cal = government([["2026-12-31", "New Year's Eve"]], [2026]);
    const plan = planRings([alarm(7, 0, [THU, FRI])], [cal], at(2026, 12, 30), 3);
    expect(plan.map((r) => r.decision)).toEqual([
      { kind: "skipHoliday", holiday: holidayOn(cal, "2026-12-31") },
      { kind: "ringUncovered" },
    ]);
    expect(rings({ kind: "ringUncovered" })).toBe(true);
  });

  test("Excludes Occurrences already past and disabled Alarms; window ends after windowDays", () => {
    const plan = planRings(
      [alarm(7, 0, [MON]), alarm(9, 0, [MON], "thaiGovernment", false)],
      [government([])],
      at(2026, 12, 7, 8),
      7,
    );
    expect(plan.map((r) => r.date)).toEqual([at(2026, 12, 14, 7)]);
  });

  test("Sunday is weekday 1, matching iOS", () => {
    const plan = planRings([alarm(7, 0, [SUN])], [government([])], at(2026, 12, 7), 7);
    expect(plan.map((r) => r.localDate)).toEqual(["2026-12-13"]);
  });

  test("end to end with the bundled data: a weekday Alarm skips exactly the real December 2026 Holidays in every calendar", () => {
    const calendars = bundled();
    for (const id of ["thaiGovernment", "bot", "oic"] as const) {
      const plan = planRings([alarm(7, 0, WORKDAYS, id)], calendars, at(2026, 12, 7), 30);
      const skipped = plan.filter((r) => !rings(r.decision)).map((r) => r.localDate);
      expect(skipped.filter((d) => d.startsWith("2026-")), id).toEqual(["2026-12-07", "2026-12-10", "2026-12-16", "2026-12-31"]);
    }
    // 1 Jan 2027: BOT and OIC publish it; Thai Government 2027 is not announced, so it is an Uncovered Date and rings.
    for (const [id, expected] of [["bot", false], ["oic", false], ["thaiGovernment", true]] as const) {
      const plan = planRings([alarm(7, 0, [FRI], id)], calendars, at(2027, 1, 1), 1);
      expect(plan.map((r) => rings(r.decision)), id).toEqual([expected]);
    }
  });
});

describe("pinOneTime", () => {
  test("picks today if the time is still ahead, otherwise tomorrow; clears for repeating Alarms", () => {
    const a = alarm(7, 0, []);
    expect(pinOneTime(a, at(2026, 12, 7, 6, 59)).oneTimeDate).toBe("2026-12-07");
    expect(pinOneTime(a, at(2026, 12, 7, 7, 0)).oneTimeDate).toBe("2026-12-08");
    expect(pinOneTime(a, at(2026, 12, 31, 8)).oneTimeDate).toBe("2027-01-01");
    expect(pinOneTime({ ...alarm(7, 0, [MON]), oneTimeDate: "2026-12-07" }, at(2026, 12, 7)).oneTimeDate).toBeUndefined();
  });
});

describe("localDate", () => {
  test("formats with zero padding", () => {
    expect(localDate(at(2027, 1, 5, 23, 59))).toBe("2027-01-05");
  });
});

describe("nextRingingOccurrence", () => {
  const now = at(2026, 12, 7);
  const monday = localDate(now);
  const calendars = [government([[monday, "Holiday"]])];

  test("finds a normal weekday and moves past a holiday or Day Off", () => {
    const repeating = alarm();
    expect(nextRingingOccurrence(repeating, [government([])], now)?.localDate).toBe(monday);
    expect(nextRingingOccurrence(repeating, calendars, now)?.date).toEqual(at(2026, 12, 8, 7));
    const override = { ...repeating, overrides: [monday] };
    expect(nextRingingOccurrence(override, calendars, now)?.localDate).toBe(monday);
    expect(nextRingingOccurrence({ ...override, daysOff: [monday] }, calendars, now)?.date).toEqual(at(2026, 12, 8, 7));
  });

  test("uses the pinned one-time date and returns nothing if the window has no ring", () => {
    const once = pinOneTime(alarm(7, 0, []), now);
    expect(nextRingingOccurrence(once, calendars, now)?.localDate).toBe(monday);
    expect(nextRingingOccurrence(once, calendars, at(2026, 12, 7, 7))).toBeUndefined();

    const repeating = alarm(7, 0, [MON]);
    const daysOff = [7, 14, 21, 28].map((day) => localDate(at(2026, 12, day)));
    daysOff.push(localDate(at(2027, 1, 4)));
    expect(nextRingingOccurrence({ ...repeating, daysOff }, calendars, now)).toBeUndefined();
  });
});

test("uses distinct weekday times without changing the window or skip rules", () => {
  const now = at(2026, 12, 7);
  const friday = localDate(at(2026, 12, 11));
  const calendars = [government([[friday, "Holiday"]])];
  const original = alarm(6, 30);
  const repeating = { ...original, weekdayTimes: { [MON]: { hour: 6, minute: 30 }, [FRI]: { hour: 7, minute: 30 } } };

  expect(weekdayExceptions(repeating)).toEqual({ [FRI]: { hour: 7, minute: 30 } });
  const plan = planRings([repeating], calendars, now);
  expect(plan[0]).toEqual(planRings([original], calendars, now)[0]);
  expect(plan.find((ring) => ring.localDate === friday)).toMatchObject({
    date: at(2026, 12, 11, 7, 30), decision: { kind: "skipHoliday" },
  });
  const override = { ...repeating, overrides: [friday] };
  expect(planRings([override], calendars, now).find((ring) => ring.localDate === friday)?.decision.kind).toBe("ringOverride");
  expect(planRings([{ ...override, daysOff: [friday] }], calendars, now)
    .find((ring) => ring.localDate === friday)?.decision.kind).toBe("skipDayOff");
  expect(planRings([repeating], calendars, at(2026, 12, 10, 7), 1)).toEqual([]);
  expect(weekdayExceptions({ ...repeating, repeatDays: [MON] })).toEqual({});
  const once = pinOneTime({ ...repeating, repeatDays: [] }, at(2026, 12, 10, 7));
  expect(planRings([once], [], now)[0]?.date).toEqual(at(2026, 12, 11, 6, 30));
});
