import { type Alarm, type PlannedRing, rings } from "./domain";

export const SLEEP_LENGTHS = [360, 390, 420, 450, 480, 510, 540, 570, 600];

export function bedtimeReminder(
  plan: readonly PlannedRing[],
  alarms: readonly Alarm[],
  sleepMinutes: number,
  now: Date,
): { ring: PlannedRing; date: Date; label?: string } | undefined {
  const ring = plan.find((item) => rings(item.decision) && item.date > now);
  if (!ring) return undefined;
  const date = new Date(ring.date.getTime() - sleepMinutes * 60_000);
  if (date <= now) return undefined;
  return { ring, date, label: alarms.find((alarm) => alarm.id === ring.alarmID)?.label };
}
