import { afterEach, expect, test, vi } from "vitest";
import { loadAlarms } from "./store";

afterEach(() => vi.unstubAllGlobals());

test("old and unknown alarm sounds fall back to Classic", () => {
  const old = {
    id: "old", hour: 7, minute: 0, repeatDays: [2], calendarID: "thaiGovernment",
    isEnabled: true, overrides: [], daysOff: [],
  };
  const alarms = [old, { ...old, id: "unknown", sound: "unknown" }, { ...old, id: "known", sound: "chime" }];
  vi.stubGlobal("localStorage", { getItem: () => JSON.stringify(alarms) });

  expect(loadAlarms().map((alarm) => alarm.sound)).toEqual(["classic", "classic", "chime"]);
});

test("loads existing alarms and preserves valid weekday exceptions", () => {
  const alarm = {
    id: "work", label: "Work", hour: 6, minute: 30, repeatDays: [2, 6], calendarID: "thaiGovernment",
    isEnabled: true, overrides: [], daysOff: [],
  };
  const modified = {
    ...alarm, id: "varied",
    weekdayTimes: {
      2: { hour: 6, minute: 30 },
      3: { hour: 7, minute: 30 },
      6: { hour: 7, minute: 30 },
      7: { hour: 99, minute: 30 },
    },
  };
  vi.stubGlobal("localStorage", { getItem: () => JSON.stringify([alarm, modified]) });

  expect(loadAlarms()).toEqual([{ ...alarm, sound: "classic" }, { ...modified, sound: "classic", weekdayTimes: { 6: { hour: 7, minute: 30 } } }]);
});
