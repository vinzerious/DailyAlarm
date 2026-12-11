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
