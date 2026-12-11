// The in-page ringer: which Alarms should be ringing now, and how Stop, Snooze and edits change that.
// Pure functions over a small per-Alarm state, so the page only renders and plays sound.
import { type Alarm, type HolidayCalendar, type SnoozeLimit, rings } from "./domain";
import { planRings } from "./plan";

/** How long after its time a ring still rings when the page wakes or reopens. Older missed rings are dropped. */
export const GRACE_MS = 10 * 60 * 1000;
/** Snooze length, the same as on iOS. */
export const SNOOZE_MS = 9 * 60 * 1000;

/** Per-Alarm ringer state, keyed by Alarm id. */
export interface RingState {
  /** Rings at or before this time are done (stopped, snoozed, or the Alarm was edited after them). */
  readonly handledUntil: Readonly<Record<string, Date>>;
  /** A snoozed Alarm rings again at this time. */
  readonly snoozes: Readonly<Record<string, Date>>;
  readonly snoozeCounts?: Readonly<Record<string, number>>;
}

export const EMPTY_RING_STATE: RingState = { handledUntil: {}, snoozes: {}, snoozeCounts: {} };

export interface DueRing {
  readonly alarmID: string;
  readonly date: Date;
  readonly snoozed: boolean;
}

/**
 * Every enabled Alarm that should be ringing at `now`, earliest first, at most one per Alarm:
 * its latest ringing Occurrence or snooze in `[now − grace, now]` that is not yet handled.
 */
export function dueRings(
  alarms: readonly Alarm[],
  calendars: readonly HolidayCalendar[],
  now: Date,
  state: RingState,
): DueRing[] {
  const earliest = now.getTime() - GRACE_MS;
  const inWindow = (date: Date) => date.getTime() >= earliest && date <= now;
  // planRings excludes its start instant, so start 1 ms early to keep the grace bound inclusive.
  const planned = planRings(alarms, calendars, new Date(earliest - 1), 1);

  const due: DueRing[] = [];
  for (const alarm of alarms) {
    if (!alarm.isEnabled) continue;
    const handled = state.handledUntil[alarm.id];
    const fresh = (date: Date) => inWindow(date) && (!handled || date > handled);
    const candidates: DueRing[] = planned
      .filter((r) => r.alarmID === alarm.id && rings(r.decision) && fresh(r.date))
      .map((r) => ({ alarmID: alarm.id, date: r.date, snoozed: false }));
    const snooze = state.snoozes[alarm.id];
    if (snooze && fresh(snooze)) candidates.push({ alarmID: alarm.id, date: snooze, snoozed: true });
    const latest = candidates.reduce<DueRing | undefined>((best, c) => (!best || c.date > best.date ? c : best), undefined);
    if (latest) due.push(latest);
  }
  return due.sort((a, b) => a.date.getTime() - b.date.getTime());
}

export function canSnooze(limit: SnoozeLimit = -1, ring: DueRing, state: RingState): boolean {
  const count = ring.snoozed ? state.snoozeCounts?.[ring.alarmID] ?? 1 : 0;
  return limit === -1 || count < limit;
}

/** Stop ends the ring (and any snooze of that Alarm); Snooze makes it ring again in 9 minutes. */
export function acknowledge(state: RingState, ring: DueRing, now: Date, action: "stop" | "snooze"): RingState {
  const { [ring.alarmID]: _, ...otherSnoozes } = state.snoozes;
  const { [ring.alarmID]: count, ...otherCounts } = state.snoozeCounts ?? {};
  const nextCount = ring.snoozed ? Math.min((count ?? 1) + 1, Number.MAX_SAFE_INTEGER) : 1;
  return {
    snoozeCounts: action === "snooze" ? { ...otherCounts, [ring.alarmID]: nextCount } : otherCounts,
    handledUntil: { ...state.handledUntil, [ring.alarmID]: latest(state.handledUntil[ring.alarmID], ring.date) },
    snoozes: action === "snooze" ? { ...otherSnoozes, [ring.alarmID]: new Date(now.getTime() + SNOOZE_MS) } : otherSnoozes,
  };
}

/** After saving or switching an Alarm on/off: nothing already past rings, and its snooze is cancelled. */
export function resetAlarm(state: RingState, alarmID: string, now: Date): RingState {
  const { [alarmID]: _, ...snoozes } = state.snoozes;
  const { [alarmID]: _count, ...snoozeCounts } = state.snoozeCounts ?? {};
  return { snoozeCounts, handledUntil: { ...state.handledUntil, [alarmID]: latest(state.handledUntil[alarmID], now) }, snoozes };
}

/** After deleting an Alarm. */
export function forgetAlarm(state: RingState, alarmID: string): RingState {
  const { [alarmID]: _h, ...handledUntil } = state.handledUntil;
  const { [alarmID]: _s, ...snoozes } = state.snoozes;
  const { [alarmID]: _count, ...snoozeCounts } = state.snoozeCounts ?? {};
  return { handledUntil, snoozes, snoozeCounts };
}

const latest = (a: Date | undefined, b: Date) => (a && a > b ? a : b);
