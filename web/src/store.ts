// Browser persistence: Alarms and cached holiday updates in localStorage; remote holiday updates.
import bundledHolidays from "../../DailyAlarm/Resources/holidays.json?raw";
import { type Alarm, type AlarmTime, HOLIDAY_CALENDAR_IDS, type HolidayCalendar, WEEKDAYS, parseLocalDate, weekdayExceptions } from "./core/domain";
import { decodeHolidayData, mergeHolidayData } from "./core/holidayData";
import { SLEEP_LENGTHS } from "./core/bedtime";
import type { RingState } from "./core/ringer";

const ALARMS_KEY = "dailyalarm.alarms.v1";
const HOLIDAYS_KEY = "dailyalarm.holidays.v1";
const RING_STATE_KEY = "dailyalarm.ringState.v1";
const KEEP_AWAKE_KEY = "dailyalarm.keepAwake.v1";

/** Same file the iOS app fetches; one source of holiday truth for both apps. */
export const REMOTE_HOLIDAYS_URL =
  "https://raw.githubusercontent.com/vinzerious/DailyAlarm/main/DailyAlarm/Resources/holidays.json";

function read(key: string): unknown {
  try {
    const raw = localStorage.getItem(key);
    return raw === null ? undefined : JSON.parse(raw);
  } catch {
    return undefined;
  }
}

function write(key: string, value: unknown) {
  try {
    if (value === undefined || value === null) localStorage.removeItem(key);
    else localStorage.setItem(key, JSON.stringify(value));
  } catch {
    // Storage full or disabled (private mode): the app keeps working for this session.
  }
}

// --- Alarms -------------------------------------------------------------------------------

const isDateList = (v: unknown): v is string[] =>
  Array.isArray(v) && v.every((d) => typeof d === "string" && parseLocalDate(d) !== undefined);

const isRecord = (value: unknown): value is Record<string, unknown> =>
  typeof value === "object" && value !== null && !Array.isArray(value);
const isHour = (value: unknown): value is number =>
  typeof value === "number" && Number.isInteger(value) && value >= 0 && value < 24;
const isMinute = (value: unknown): value is number =>
  typeof value === "number" && Number.isInteger(value) && value >= 0 && value < 60;

function loadWeekdayTimes(stored: unknown): Alarm["weekdayTimes"] {
  if (!isRecord(stored)) return undefined;
  const times: NonNullable<Alarm["weekdayTimes"]> = {};
  for (const day of WEEKDAYS) {
    const time = stored[day];
    if (isRecord(time) && isHour(time.hour) && isMinute(time.minute)) {
      const parsed: AlarmTime = { hour: time.hour, minute: time.minute };
      times[day] = parsed;
    }
  }
  return times;
}

/** Keeps only well-formed stored Alarms, so a corrupted or hand-edited entry cannot break planning. */
function isAlarm(v: unknown): v is Alarm {
  if (!isRecord(v)) return false;
  const a = v;
  return (
    typeof a.id === "string" &&
    isHour(a.hour) &&
    isMinute(a.minute) &&
    Array.isArray(a.repeatDays) && a.repeatDays.every((d) => Number.isInteger(d) && d >= 1 && d <= 7) &&
    (a.label === undefined || typeof a.label === "string") &&
    (HOLIDAY_CALENDAR_IDS as readonly unknown[]).includes(a.calendarID) &&
    typeof a.isEnabled === "boolean" &&
    isDateList(a.overrides) &&
    isDateList(a.daysOff) &&
    (a.oneTimeDate === undefined || (typeof a.oneTimeDate === "string" && parseLocalDate(a.oneTimeDate) !== undefined))
  );
}

export function loadAlarms(): Alarm[] {
  const stored = read(ALARMS_KEY);
  if (!Array.isArray(stored)) return [];
  return stored.flatMap((entry: unknown) => {
    if (!isRecord(entry)) return [];
    const { weekdayTimes, ...alarm } = entry;
    if (!isAlarm(alarm)) return [];
    const exceptions = weekdayExceptions({ ...alarm, weekdayTimes: loadWeekdayTimes(weekdayTimes) });
    return [Object.keys(exceptions).length ? { ...alarm, weekdayTimes: exceptions } : alarm];
  });
}

export const saveAlarms = (alarms: Alarm[]) => write(ALARMS_KEY, alarms);

// --- Holiday data -------------------------------------------------------------------------

function bundled(): HolidayCalendar[] {
  const result = decodeHolidayData(bundledHolidays);
  if (!result.ok) throw new Error(`Bundled holiday data is invalid: ${JSON.stringify(result.error)}`);
  return result.calendars;
}

/** Bundled data with the last validated remote update applied on top. */
export function loadHolidays(): HolidayCalendar[] {
  const cached = read(HOLIDAYS_KEY);
  if (cached === undefined) return bundled();
  // The cache is re-validated like any other input; a bad cache is dropped.
  const result = decodeHolidayData(JSON.stringify(cached));
  if (!result.ok) {
    write(HOLIDAYS_KEY, undefined);
    return bundled();
  }
  return mergeHolidayData(bundled(), result.calendars);
}

/**
 * Fetches the shared holiday file and caches it. A file that fails strict validation is ignored entirely;
 * network failures are silent (bundled + cached data keep working offline).
 * Returns the validated calendars to merge, or undefined.
 */
export async function refreshHolidays(): Promise<HolidayCalendar[] | undefined> {
  let text: string;
  try {
    const response = await fetch(REMOTE_HOLIDAYS_URL, { cache: "no-store" });
    if (!response.ok) return undefined;
    text = await response.text();
  } catch {
    return undefined;
  }
  const result = decodeHolidayData(text);
  if (!result.ok) {
    console.warn("Ignored remote holiday update:", result.error);
    return undefined;
  }
  write(HOLIDAYS_KEY, { schemaVersion: 1, calendars: result.calendars });
  return result.calendars;
}

// --- Ringing state ------------------------------------------------------------------------

/** Ringer state: per Alarm, what has already rung and any pending snooze. Invalid entries are dropped. */
export function loadRingState(): RingState {
  const v = read(RING_STATE_KEY) as { handledUntil?: unknown; snoozes?: unknown } | undefined;
  return { handledUntil: dateMap(v?.handledUntil), snoozes: dateMap(v?.snoozes) };
}
export const saveRingState = (state: RingState) =>
  write(RING_STATE_KEY, { handledUntil: isoMap(state.handledUntil), snoozes: isoMap(state.snoozes) });

function dateMap(v: unknown): Record<string, Date> {
  if (typeof v !== "object" || v === null) return {};
  const out: Record<string, Date> = {};
  for (const [id, iso] of Object.entries(v)) {
    if (typeof iso === "string" && !Number.isNaN(Date.parse(iso))) out[id] = new Date(iso);
  }
  return out;
}
const isoMap = (m: Record<string, Date>) => Object.fromEntries(Object.entries(m).map(([id, d]) => [id, d.toISOString()]));

export const loadKeepAwake = () => read(KEEP_AWAKE_KEY) === true;
export const saveKeepAwake = (on: boolean) => write(KEEP_AWAKE_KEY, on);


const BEDTIME_KEY = "dailyalarm.bedtime.v1";
export function loadBedtime(): { enabled: boolean; sleepMinutes: number } {
  const value = read(BEDTIME_KEY);
  if (typeof value === "object" && value !== null && "enabled" in value && "sleepMinutes" in value &&
      typeof value.sleepMinutes === "number" && SLEEP_LENGTHS.includes(value.sleepMinutes)) {
    return { enabled: value.enabled === true, sleepMinutes: value.sleepMinutes };
  }
  return { enabled: false, sleepMinutes: 480 };
}
export const saveBedtime = (value: ReturnType<typeof loadBedtime>) => write(BEDTIME_KEY, value);
