// The in-page ringer's decisions: which Alarms ring now, and how Stop / Snooze / edits change that.
// Runs with TZ=Asia/Bangkok (see package.json).
import { describe, expect, test } from "vitest";
import type { Alarm, HolidayCalendar, Weekday } from "./domain";
import { type RingState, EMPTY_RING_STATE, GRACE_MS, SNOOZE_MS, acknowledge, canSnooze, dueRings, forgetAlarm, resetAlarm } from "./ringer";

const at = (y: number, m: number, d: number, h = 0, min = 0) => new Date(y, m - 1, d, h, min);
const MON = 2, THU = 5;

let nextID = 0;
const alarm = (hour = 7, minute = 0, days: Weekday[] = [MON, THU], extra: Partial<Alarm> = {}): Alarm => ({
  id: `r${nextID++}`, hour, minute, repeatDays: days, calendarID: "thaiGovernment", isEnabled: true,
  overrides: [], daysOff: [], ...extra,
});

// 7 Dec 2026 is a Monday; 10 Dec (Thursday) is Constitution Day.
const cal: HolidayCalendar = {
  id: "thaiGovernment",
  years: [{ year: 2026, source: "https://example.org/2026", holidays: [{ date: "2026-12-10", nameTH: "รัฐธรรมนูญ", nameEN: "Constitution Day" }] }],
};

const due = (alarms: Alarm[], now: Date, state: RingState = EMPTY_RING_STATE) => dueRings(alarms, [cal], now, state);

describe("dueRings", () => {
  const a = alarm();

  test("rings exactly at its time and stays due through the whole grace period, inclusive", () => {
    expect(due([a], at(2026, 12, 7, 7))).toEqual([{ alarmID: a.id, date: at(2026, 12, 7, 7), snoozed: false }]);
    expect(due([a], at(2026, 12, 7, 7, 9))).toHaveLength(1);
    expect(due([a], new Date(at(2026, 12, 7, 7).getTime() + GRACE_MS))).toHaveLength(1);
  });

  test("is not due before its time, and a ring missed by more than the grace period is dropped", () => {
    expect(due([a], new Date(at(2026, 12, 7, 7).getTime() - 1000))).toEqual([]);
    expect(due([a], new Date(at(2026, 12, 7, 7).getTime() + GRACE_MS + 1000))).toEqual([]);
  });

  test("a Skipped Occurrence and a disabled Alarm never ring", () => {
    expect(due([a], at(2026, 12, 10, 7))).toEqual([]);
    expect(due([alarm(7, 0, [MON], { isEnabled: false })], at(2026, 12, 7, 7))).toEqual([]);
  });

  test("two Alarms due at the same time both ring, one after the other", () => {
    const b = alarm(7, 0, [MON]);
    const both = due([a, b], at(2026, 12, 7, 7, 1));
    expect(both.map((r) => r.alarmID)).toEqual([a.id, b.id]);
    // Stopping the first leaves the second still due.
    const afterStop = acknowledge(EMPTY_RING_STATE, both[0]!, at(2026, 12, 7, 7, 1), "stop");
    expect(due([a, b], at(2026, 12, 7, 7, 1), afterStop).map((r) => r.alarmID)).toEqual([b.id]);
  });

  test("rings due earliest first", () => {
    const b = alarm(7, 5, [MON]);
    expect(due([b, a], at(2026, 12, 7, 7, 6)).map((r) => r.alarmID)).toEqual([a.id, b.id]);
  });
});

describe("Stop and Snooze", () => {
  const a = alarm();
  const ringAt7 = { alarmID: a.id, date: at(2026, 12, 7, 7), snoozed: false };

  test("Stop: the ring is not due again", () => {
    const state = acknowledge(EMPTY_RING_STATE, ringAt7, at(2026, 12, 7, 7, 1), "stop");
    expect(due([a], at(2026, 12, 7, 7, 2), state)).toEqual([]);
  });

  test("Snooze: silent for 9 minutes, then rings again as a snoozed ring; Stop ends it", () => {
    const pressed = at(2026, 12, 7, 7, 1);
    const state = acknowledge(EMPTY_RING_STATE, ringAt7, pressed, "snooze");
    const again = new Date(pressed.getTime() + SNOOZE_MS);
    expect(due([a], new Date(again.getTime() - 1000), state)).toEqual([]);
    expect(due([a], again, state)).toEqual([{ alarmID: a.id, date: again, snoozed: true }]);
    const stopped = acknowledge(state, { alarmID: a.id, date: again, snoozed: true }, again, "stop");
    expect(due([a], new Date(again.getTime() + 60_000), stopped)).toEqual([]);
  });

  test("Stop or Snooze on one Alarm leaves another Alarm's snooze alone", () => {
    const b = alarm(7, 5, [MON]);
    const snoozedA = acknowledge(EMPTY_RING_STATE, ringAt7, at(2026, 12, 7, 7, 1), "snooze"); // A again at 7:10
    const ringB = due([a, b], at(2026, 12, 7, 7, 5), snoozedA);
    expect(ringB.map((r) => r.alarmID)).toEqual([b.id]);
    const stoppedB = acknowledge(snoozedA, ringB[0]!, at(2026, 12, 7, 7, 5), "stop");
    expect(due([a, b], at(2026, 12, 7, 7, 10), stoppedB).map((r) => [r.alarmID, r.snoozed])).toEqual([[a.id, true]]);
  });

  test("a snoozed Alarm that is switched off does not ring", () => {
    const state = acknowledge(EMPTY_RING_STATE, ringAt7, at(2026, 12, 7, 7, 1), "snooze");
    expect(due([{ ...a, isEnabled: false }], at(2026, 12, 7, 7, 10), state)).toEqual([]);
  });

  test("a snooze missed by more than the grace period is dropped", () => {
    const state = acknowledge(EMPTY_RING_STATE, ringAt7, at(2026, 12, 7, 7, 1), "snooze");
    expect(due([a], new Date(at(2026, 12, 7, 7, 10).getTime() + GRACE_MS + 1000), state)).toEqual([]);
  });
});

describe("editing an Alarm", () => {
  test("saving or switching on never rings for a time already past, and cancels its snooze", () => {
    const a = alarm();
    const snoozed = acknowledge(EMPTY_RING_STATE, { alarmID: a.id, date: at(2026, 12, 7, 7), snoozed: false }, at(2026, 12, 7, 7, 1), "snooze");
    const state = resetAlarm(snoozed, a.id, at(2026, 12, 7, 7, 3));
    expect(due([a], at(2026, 12, 7, 7, 3), state)).toEqual([]);
    expect(due([a], at(2026, 12, 7, 7, 10), state)).toEqual([]);
  });

  test("resetting one Alarm does not drop another Alarm's pending ring", () => {
    const a = alarm();
    const b = alarm(7, 0, [MON]);
    const state = resetAlarm(EMPTY_RING_STATE, a.id, at(2026, 12, 7, 7, 3));
    expect(due([a, b], at(2026, 12, 7, 7, 3), state).map((r) => r.alarmID)).toEqual([b.id]);
  });

  test("deleting an Alarm forgets its state", () => {
    const a = alarm();
    const snoozed = acknowledge(EMPTY_RING_STATE, { alarmID: a.id, date: at(2026, 12, 7, 7), snoozed: false }, at(2026, 12, 7, 7, 1), "snooze");
    expect(forgetAlarm(snoozed, a.id)).toEqual(EMPTY_RING_STATE);
  });
});

test("snooze limit counts only a single occurrence of a single alarm", () => {
  const first = alarm();
  const second = alarm();
  const start = at(2026, 12, 7, 7);
  const original = { alarmID: first.id, date: start, snoozed: false };
  expect(canSnooze(0, original, EMPTY_RING_STATE)).toBe(false);
  let state = acknowledge(EMPTY_RING_STATE, original, start, "snooze");
  const again = { ...original, date: new Date(start.getTime() + SNOOZE_MS), snoozed: true };
  expect(canSnooze(2, again, state)).toBe(true);
  state = acknowledge(state, again, again.date, "snooze");
  expect(canSnooze(2, again, state)).toBe(false);
  expect(canSnooze(-1, again, state)).toBe(true);
  expect(canSnooze(2, { ...original, alarmID: second.id }, state)).toBe(true);
  expect(canSnooze(2, original, state)).toBe(true);
});
