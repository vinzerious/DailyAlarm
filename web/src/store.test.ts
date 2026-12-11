import { afterEach, expect, test, vi } from "vitest";
import { loadAlarms } from "./store";

afterEach(() => vi.unstubAllGlobals());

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

  expect(loadAlarms()).toEqual([alarm, { ...modified, weekdayTimes: { 6: { hour: 7, minute: 30 } } }]);
});
