// Mirrors DailyAlarmCore/PlanRings.swift and Alarm.pinningOneTime.
import {
  type Alarm,
  type Decision,
  type HolidayCalendar,
  type LocalDate,
  type PlannedRing,
  type Weekday,
  WEEKDAYS,
  covers,
  holidayOn,
  isOneTime,
  localDate,
  rings,
  yearOf,
} from "./domain";

const startOfDay = (date: Date) => new Date(date.getFullYear(), date.getMonth(), date.getDate());
const addDays = (date: Date, days: number) => {
  const copy = new Date(date);
  copy.setDate(copy.getDate() + days);
  return copy;
};
const atTime = (day: Date, hour: number, minute: number) =>
  new Date(day.getFullYear(), day.getMonth(), day.getDate(), hour, minute, 0, 0);

/**
 * Every Occurrence of the enabled Alarms in `(now, now + windowDays days)`, sorted by date,
 * each with its decision.
 */
export function planRings(
  alarms: readonly Alarm[],
  calendars: readonly HolidayCalendar[],
  now: Date,
  windowDays = 30,
): PlannedRing[] {
  const end = addDays(now, windowDays);
  const today = startOfDay(now);
  const plan: PlannedRing[] = [];
  for (const alarm of alarms) {
    if (!alarm.isEnabled) continue;
    const holidays = calendars.find((c) => c.id === alarm.calendarID);
    for (let offset = 0; offset <= windowDays; offset++) {
      const day = addDays(today, offset);
      const weekday = WEEKDAYS[day.getDay()];
      if (weekday === undefined || !occurs(alarm, day, weekday)) continue;
      const time = isOneTime(alarm) ? alarm : alarm.weekdayTimes?.[weekday] ?? alarm;
      const date = atTime(day, time.hour, time.minute);
      if (date <= now || date >= end) continue;
      const local = localDate(day);
      plan.push({ alarmID: alarm.id, localDate: local, date, decision: decide(alarm, local, holidays) });
    }
  }
  return plan.sort((a, b) => a.date.getTime() - b.date.getTime());
}

/** The next occurrence that will actually ring, including any Holiday Override. */
export function nextRingingOccurrence(
  alarm: Alarm,
  calendars: readonly HolidayCalendar[],
  now: Date,
): PlannedRing | undefined {
  return planRings([alarm], calendars, now).find(({ decision }) => rings(decision));
}

function occurs(alarm: Alarm, day: Date, weekday: Weekday): boolean {
  if (isOneTime(alarm)) return alarm.oneTimeDate === localDate(day);
  return alarm.repeatDays.includes(weekday);
}

/**
 * Precedence: Day Off → skip; One-time → ring; Uncovered Date → ring;
 * Holiday with Override → ring; Holiday → skip; else ring.
 */
function decide(alarm: Alarm, date: LocalDate, holidays: HolidayCalendar | undefined): Decision {
  if (alarm.daysOff.includes(date)) return { kind: "skipDayOff" };
  if (isOneTime(alarm)) return { kind: "ring" };
  if (!holidays || !covers(holidays, yearOf(date))) return { kind: "ringUncovered" };
  const holiday = holidayOn(holidays, date);
  if (!holiday) return { kind: "ring" };
  return alarm.overrides.includes(date) ? { kind: "ringOverride", holiday } : { kind: "skipHoliday", holiday };
}

/**
 * A copy with `oneTimeDate` pinned to the next date this Alarm's time comes round
 * (today if still ahead of `now`, else tomorrow); cleared for repeating Alarms.
 */
export function pinOneTime(alarm: Alarm, now: Date): Alarm {
  if (!isOneTime(alarm)) {
    const { oneTimeDate: _, ...rest } = alarm;
    return rest;
  }
  const today = startOfDay(now);
  const day = atTime(today, alarm.hour, alarm.minute) > now ? today : addDays(today, 1);
  return { ...alarm, oneTimeDate: localDate(day) };
}
