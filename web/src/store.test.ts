import { afterEach, expect, test, vi } from "vitest";
import { loadAlarms, loadRingState, saveRingState } from "./store";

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

test("snooze counts survive a reload and old ring state still loads", () => {
  const snoozeAt = new Date("2026-12-07T00:09:00.000Z");
  let storage: string | null = JSON.stringify({ snoozes: { first: snoozeAt.toISOString() } });
  vi.stubGlobal("localStorage", { getItem: () => storage, setItem: (_: string, value: string) => { storage = value; } });
  expect(loadRingState().snoozeCounts).toEqual({});
  saveRingState({ handledUntil: {}, snoozes: { first: snoozeAt }, snoozeCounts: { first: 2 } });
  expect(loadRingState()).toEqual({ handledUntil: {}, snoozes: { first: snoozeAt }, snoozeCounts: { first: 2 } });
});
