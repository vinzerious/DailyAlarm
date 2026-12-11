// Domain types for DailyAlarm (see GLOSSARY.md). Mirrors DailyAlarmCore/Domain.swift.

/** A calendar day with no time or zone, as `yyyy-MM-dd`. Compares correctly as a string. */
export type LocalDate = string;

/** Day of week, 1 = Sunday … 7 = Saturday (same numbering as iOS). */
export type Weekday = 1 | 2 | 3 | 4 | 5 | 6 | 7;

export const WEEKDAYS: Weekday[] = [1, 2, 3, 4, 5, 6, 7];
export const WORKDAYS: Weekday[] = [2, 3, 4, 5, 6];

export const HOLIDAY_CALENDAR_IDS = ["thaiGovernment", "bot", "oic"] as const;
export type HolidayCalendarID = (typeof HOLIDAY_CALENDAR_IDS)[number];

export interface Holiday {
  date: LocalDate;
  nameTH: string;
  nameEN: string;
}

export interface HolidayYear {
  year: number;
  source: string;
  holidays: Holiday[];
}

export interface HolidayCalendar {
  id: HolidayCalendarID;
  years: HolidayYear[];
}

export const ALARM_SOUNDS = ["classic", "chime", "soft-bells", "digital", "rising"] as const;
export type AlarmSound = (typeof ALARM_SOUNDS)[number];

export const alarmSound = (stored: unknown): AlarmSound =>
  ALARM_SOUNDS.find((sound) => sound === stored) ?? "classic";

export interface AlarmTime {
  hour: number;
  minute: number;
}

export interface Alarm extends AlarmTime {
  id: string;
  /** Empty means a One-time Alarm. */
  repeatDays: Weekday[];
  label?: string;
  calendarID: HolidayCalendarID;
  isEnabled: boolean;
  /** Holidays on which this Alarm rings anyway. */
  overrides: LocalDate[];
  /** Dates on which this Alarm stays silent. */
  daysOff: LocalDate[];
  /** For a One-time Alarm: the date it rings on, pinned when saved. */
  oneTimeDate?: LocalDate;
  sound?: AlarmSound;
  weekdayTimes?: Partial<Record<Weekday, AlarmTime>>;
}

export function weekdayExceptions(alarm: Alarm): Partial<Record<Weekday, AlarmTime>> {
  const times: Partial<Record<Weekday, AlarmTime>> = {};
  for (const day of alarm.repeatDays) {
    const time = alarm.weekdayTimes?.[day];
    if (time && (time.hour !== alarm.hour || time.minute !== alarm.minute)) times[day] = time;
  }
  return times;
}

export type Decision =
  | { kind: "ring" }
  | { kind: "ringOverride"; holiday: Holiday }
  | { kind: "ringUncovered" }
  | { kind: "skipHoliday"; holiday: Holiday }
  | { kind: "skipDayOff" };

/** One Occurrence of an Alarm and what will happen on it. */
export interface PlannedRing {
  alarmID: string;
  localDate: LocalDate;
  date: Date;
  decision: Decision;
}

export const isOneTime = (alarm: Alarm) => alarm.repeatDays.length === 0;

export const rings = (decision: Decision) =>
  decision.kind === "ring" || decision.kind === "ringOverride" || decision.kind === "ringUncovered";

/** Whether this calendar has published data for `year`; dates in other years are Uncovered Dates. */
export const covers = (calendar: HolidayCalendar, year: number) => calendar.years.some((y) => y.year === year);

export const holidayOn = (calendar: HolidayCalendar, date: LocalDate): Holiday | undefined =>
  calendar.years.find((y) => y.year === yearOf(date))?.holidays.find((h) => h.date === date);

export const yearOf = (date: LocalDate) => Number(date.slice(0, 4));

const pad = (n: number, width = 2) => String(n).padStart(width, "0");

/** The Gregorian local date of `date` in the browser's time zone. */
export const localDate = (date: Date): LocalDate =>
  `${pad(date.getFullYear(), 4)}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;

/** Parses `yyyy-MM-dd` into local midnight, or undefined unless the date exists. */
export function parseLocalDate(iso: string): Date | undefined {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(iso);
  if (!match) return undefined;
  const [y, m, d] = [Number(match[1]), Number(match[2]), Number(match[3])];
  const date = new Date(y, m - 1, d);
  // Year < 100 would be mapped to 19xx by the Date constructor; not a real holiday year anyway.
  if (date.getFullYear() !== y || date.getMonth() !== m - 1 || date.getDate() !== d) return undefined;
  return date;
}
