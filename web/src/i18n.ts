// Thai + English UI strings. Thai wording reuses DailyAlarm/Resources/Localizable.xcstrings.
import type { Holiday, HolidayCalendarID } from "./core/domain";

export type Lang = "th" | "en";

// The first preferred language the app supports wins (English-first users with Thai as a fallback get English).
export const lang: Lang =
  navigator.languages
    .map((l) => l.toLowerCase().slice(0, 2))
    .find((l): l is Lang => l === "th" || l === "en") ?? "en";

const en = {
  appName: "DailyAlarm",
  addAlarm: "Add Alarm",
  editAlarm: "Edit Alarm",
  alarm: "Alarm",
  noAlarms: "No Alarms",
  tapToAdd: "Tap + to add an alarm.",
  time: "Time",
  repeat: "Repeat",
  differentWeekdayTimes: "Different time on some days",
  once: "Once",
  label: "Label",
  skipHolidaysOf: "Skip holidays of",
  skipHolidaysHelp: "The alarm stays silent on this calendar's holidays.",
  cancel: "Cancel",
  save: "Save",
  deleteAlarm: "Delete Alarm",
  edit: "Edit",
  upcoming: "Upcoming",
  back: "Back",
  rings: "Rings",
  silent: "Silent",
  ringAnyway: "Ring anyway",
  dayOff: "Day Off",
  uncovered: "No holiday data for this year yet. Rings normally.",
  alarmOff: "This alarm is off. Nothing will ring.",
  nothingUpcoming: "Nothing rings in the next 30 days.",
  next: "Next",
  stop: "Stop",
  snooze: "Snooze",
  snoozedUntil: "Snoozed until",
  keepOpen: "Alarms ring only while this page is open. Keep this tab or the installed app open, and the device awake and plugged in.",
  enableSound: "Tap anywhere to enable alarm sound.",
  allowNotifications: "Allow notifications",
  notificationsBlocked: "Notifications are blocked. Enable them in browser settings to be alerted when this tab is in the background.",
  keepAwake: "Keep screen awake",
  enabled: "Enabled",
  bedtimeReminder: "Bedtime reminder",
  sleepLength: "Sleep length",
  sleepHours: (hours: number) => `${hours} hours`,
  bedtimeNotice: (time: string, label?: string) => `Time for bed — next alarm ${time}${label ? ` (${label})` : ""}`,
  holidays: "Holidays",
  holidayCalendar: "Holiday calendar",
  year: "Year",
  holidayCount: (n: number) => (n === 1 ? "1 holiday" : `${n} holidays`),
  yearNotAvailable: (calendar: string, year: string) =>
    `${calendar} holidays for ${year} are not available yet. Alarms ring normally on those days.`,
  source: "Official source",
  checkUpdates: "Check for updates",
  checking: "Checking…",
  updated: "Holiday lists updated.",
  upToDate: "Holiday lists are up to date.",
  updateFailed: "Couldn't check for updates. Showing the saved lists.",
  calendarNames: {
    thaiGovernment: "Thai Government",
    bot: "Bank of Thailand (BOT)",
    oic: "Office of Insurance Commission (OIC)",
  } satisfies Record<HolidayCalendarID, string>,
};

const th: typeof en = {
  appName: "DailyAlarm",
  addAlarm: "เพิ่มนาฬิกาปลุก",
  editAlarm: "แก้ไขนาฬิกาปลุก",
  alarm: "นาฬิกาปลุก",
  noAlarms: "ไม่มีนาฬิกาปลุก",
  tapToAdd: "แตะ + เพื่อเพิ่มนาฬิกาปลุก",
  time: "เวลา",
  differentWeekdayTimes: "ตั้งเวลาแตกต่างกันในบางวัน",
  repeat: "ทำซ้ำ",
  once: "ครั้งเดียว",
  label: "ป้ายกำกับ",
  skipHolidaysOf: "งดปลุกในวันหยุดของ",
  skipHolidaysHelp: "นาฬิกาปลุกจะไม่ดังในวันหยุดของปฏิทินนี้",
  cancel: "ยกเลิก",
  save: "บันทึก",
  deleteAlarm: "ลบนาฬิกาปลุก",
  edit: "แก้ไข",
  upcoming: "การปลุกที่จะถึง",
  back: "กลับ",
  rings: "ดัง",
  silent: "ไม่ดัง",
  ringAnyway: "ปลุกแม้เป็นวันหยุด",
  dayOff: "วันหยุดส่วนตัว",
  uncovered: "ยังไม่มีข้อมูลวันหยุดของปีนี้ จะดังตามปกติ",
  alarmOff: "นาฬิกาปลุกนี้ปิดอยู่ จะไม่มีการปลุก",
  nothingUpcoming: "ไม่มีการปลุกใน 30 วันข้างหน้า",
  next: "ครั้งถัดไป",
  stop: "หยุด",
  snooze: "เลื่อนปลุก",
  snoozedUntil: "เลื่อนปลุกถึง",
  keepOpen: "นาฬิกาปลุกจะดังเฉพาะเมื่อเปิดหน้านี้ไว้ กรุณาเปิดแท็บหรือแอปที่ติดตั้งไว้ และให้อุปกรณ์ไม่หลับและเสียบชาร์จ",
  enableSound: "แตะที่ใดก็ได้เพื่อเปิดเสียงปลุก",
  allowNotifications: "อนุญาตการแจ้งเตือน",
  notificationsBlocked: "การแจ้งเตือนถูกบล็อก เปิดได้ในการตั้งค่าเบราว์เซอร์ เพื่อให้แจ้งเตือนขณะแท็บอยู่เบื้องหลัง",
  keepAwake: "ไม่ให้หน้าจอดับ",
  enabled: "เปิดใช้งาน",
  bedtimeReminder: "เตือนเวลาเข้านอน",
  sleepLength: "ระยะเวลานอน",
  sleepHours: (hours: number) => `${hours} ชั่วโมง`,
  bedtimeNotice: (time: string, label?: string) => `ถึงเวลาเข้านอน — ปลุกครั้งถัดไป ${time}${label ? ` (${label})` : ""}`,
  holidays: "วันหยุด",
  holidayCalendar: "ปฏิทินวันหยุด",
  year: "ปี",
  holidayCount: (n: number) => `${n} วัน`,
  yearNotAvailable: (calendar: string, year: string) =>
    `ยังไม่มีข้อมูลวันหยุดของ${calendar} ปี ${year} นาฬิกาปลุกจะดังตามปกติในวันดังกล่าว`,
  source: "แหล่งข้อมูลทางการ",
  checkUpdates: "ตรวจสอบการอัปเดต",
  checking: "กำลังตรวจสอบ…",
  updated: "อัปเดตรายการวันหยุดแล้ว",
  upToDate: "รายการวันหยุดเป็นข้อมูลล่าสุดแล้ว",
  updateFailed: "ตรวจสอบการอัปเดตไม่ได้ กำลังแสดงรายการที่บันทึกไว้",
  calendarNames: {
    thaiGovernment: "ราชการไทย",
    bot: "ธนาคารแห่งประเทศไทย (ธปท.)",
    oic: "สำนักงาน คปภ. (OIC)",
  },
};

export const t = lang === "th" ? th : en;

export const holidayName = (h: Holiday) => (lang === "th" ? h.nameTH : h.nameEN);

const locale = lang === "th" ? "th-TH" : "en-GB";

export const formatTime = (hour: number, minute: number) =>
  `${String(hour).padStart(2, "0")}:${String(minute).padStart(2, "0")}`;
/** A calendar year as people read it (Buddhist Era in Thai). */
export const formatYear = (year: number) =>
  new Intl.DateTimeFormat(locale, { year: "numeric" }).format(new Date(year, 6, 1));
export const formatClock = (date: Date) => formatTime(date.getHours(), date.getMinutes());

const dayFormat = new Intl.DateTimeFormat(locale, { weekday: "short", day: "numeric", month: "short", year: "numeric" });
export const formatDay = (date: Date) => dayFormat.format(date);

const weekdayFormat = new Intl.DateTimeFormat(locale, { weekday: "short" });
/** Short weekday name for 1 = Sunday … 7 = Saturday. 2023-01-01 was a Sunday. */
export const weekdayName = (weekday: number) => weekdayFormat.format(new Date(2023, 0, weekday));
