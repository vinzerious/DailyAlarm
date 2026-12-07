// Mirrors DailyAlarmCore/HolidayData.swift: strict decode (any invalid entry rejects the whole file) and merge.
import {
  HOLIDAY_CALENDAR_IDS,
  type Holiday,
  type HolidayCalendar,
  type HolidayCalendarID,
  type HolidayYear,
  parseLocalDate,
  yearOf,
} from "./domain";

export type HolidayDataError =
  | { kind: "malformed" }
  | { kind: "unsupportedSchemaVersion"; version: number }
  | { kind: "unknownCalendar"; id: string }
  | { kind: "duplicateCalendar"; id: HolidayCalendarID }
  | { kind: "duplicateYear"; id: HolidayCalendarID; year: number }
  | { kind: "insecureSource"; id: HolidayCalendarID; year: number }
  | { kind: "invalidDate"; date: string }
  | { kind: "dateOutsideYear"; id: HolidayCalendarID; year: number; date: string }
  | { kind: "emptyName"; date: string }
  | { kind: "duplicateDate"; id: HolidayCalendarID; date: string };

export type HolidayDataResult =
  | { ok: true; calendars: HolidayCalendar[] }
  | { ok: false; error: HolidayDataError };

class Invalid extends Error {
  constructor(readonly error: HolidayDataError) {
    super(error.kind);
  }
}

const fail = (error: HolidayDataError): never => {
  throw new Invalid(error);
};

// Wire-format shape checks (the Swift side gets these from Decodable).
const isObject = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);
const str = (v: unknown) => (typeof v === "string" ? v : fail({ kind: "malformed" }));
const int = (v: unknown) => (Number.isInteger(v) ? (v as number) : fail({ kind: "malformed" }));
const arr = (v: unknown) => (Array.isArray(v) ? v : fail({ kind: "malformed" }));
const obj = (v: unknown) => (isObject(v) ? v : fail({ kind: "malformed" }));

/** Decodes a holiday data file (schema version 1). Any invalid entry rejects the whole file. */
export function decodeHolidayData(text: string): HolidayDataResult {
  try {
    let json: unknown;
    try {
      json = JSON.parse(text);
    } catch {
      return { ok: false, error: { kind: "malformed" } };
    }
    const file = obj(json);
    const version = int(file.schemaVersion);
    // Decode the whole shape before validating, so a shape error anywhere reports `malformed` like Swift's Decodable.
    const shaped = arr(file.calendars).map(obj).map((c) => ({
      id: str(c.id),
      years: arr(c.years).map(obj).map((y) => ({
        year: int(y.year),
        source: str(y.source),
        holidays: arr(y.holidays).map(obj).map((h) => ({
          date: str(h.date),
          nameTH: str(h.nameTH),
          nameEN: str(h.nameEN),
        })),
      })),
    }));
    if (version !== 1) return { ok: false, error: { kind: "unsupportedSchemaVersion", version } };

    const seen = new Set<HolidayCalendarID>();
    const calendars = shaped.map((raw) => {
      const calendar = validated(raw);
      if (seen.has(calendar.id)) fail({ kind: "duplicateCalendar", id: calendar.id });
      seen.add(calendar.id);
      return calendar;
    });
    return { ok: true, calendars };
  } catch (e) {
    if (e instanceof Invalid) return { ok: false, error: e.error };
    throw e;
  }
}

type Shaped = { id: string; years: { year: number; source: string; holidays: Holiday[] }[] };

function validated(raw: Shaped): HolidayCalendar {
  const id = (HOLIDAY_CALENDAR_IDS as readonly string[]).includes(raw.id)
    ? (raw.id as HolidayCalendarID)
    : fail({ kind: "unknownCalendar", id: raw.id });
  const seenYears = new Set<number>();
  const years = raw.years.map((year): HolidayYear => {
    if (seenYears.has(year.year)) fail({ kind: "duplicateYear", id, year: year.year });
    seenYears.add(year.year);
    if (!isSecureURL(year.source)) fail({ kind: "insecureSource", id, year: year.year });
    const seenDates = new Set<string>();
    const holidays = year.holidays.map((h): Holiday => {
      if (!parseLocalDate(h.date)) fail({ kind: "invalidDate", date: h.date });
      if (yearOf(h.date) !== year.year) fail({ kind: "dateOutsideYear", id, year: year.year, date: h.date });
      if (seenDates.has(h.date)) fail({ kind: "duplicateDate", id, date: h.date });
      seenDates.add(h.date);
      const nameTH = h.nameTH.trim();
      const nameEN = h.nameEN.trim();
      if (!nameTH || !nameEN) fail({ kind: "emptyName", date: h.date });
      return { date: h.date, nameTH, nameEN };
    });
    holidays.sort((a, b) => a.date.localeCompare(b.date));
    return { year: year.year, source: year.source, holidays };
  });
  years.sort((a, b) => a.year - b.year);
  return { id, years };
}

/** Like iOS (`scheme == "https"` and a host): the literal lowercase scheme and a non-empty authority. */
function isSecureURL(source: string): boolean {
  if (!/^https:\/\/[^/?#]/.test(source)) return false;
  try {
    return new URL(source).hostname !== "";
  } catch {
    return false;
  }
}

/**
 * Applies a validated update over stored data: each (calendar, year) in `incoming` replaces the
 * stored one; everything else is kept. Calendars keep stored order, new ones are appended; years are sorted.
 */
export function mergeHolidayData(stored: HolidayCalendar[], incoming: HolidayCalendar[]): HolidayCalendar[] {
  const result = [...stored];
  for (const update of incoming) {
    const index = result.findIndex((c) => c.id === update.id);
    if (index < 0) {
      result.push(update);
      continue;
    }
    const replaced = new Set(update.years.map((y) => y.year));
    const years = [...result[index]!.years.filter((y) => !replaced.has(y.year)), ...update.years];
    result[index] = { id: update.id, years: years.sort((a, b) => a.year - b.year) };
  }
  return result;
}
