import { useEffect, useMemo, useRef, useState } from "preact/hooks";
import {
  type Alarm,
  type AlarmTime,
  HOLIDAY_CALENDAR_IDS,
  type HolidayCalendar,
  type HolidayCalendarID,
  type PlannedRing,
  type Weekday,
  WORKDAYS,
  holidayOn,
  isOneTime,
  localDate,
  parseLocalDate,
  rings,
  weekdayExceptions,
} from "./core/domain";
import { bedtimeReminder, SLEEP_LENGTHS } from "./core/bedtime";
import { mergeHolidayData } from "./core/holidayData";
import { pinOneTime, planRings } from "./core/plan";
import { type DueRing, type RingState, acknowledge, dueRings, forgetAlarm, resetAlarm } from "./core/ringer";
import {
  audioReady,
  notificationsSupported,
  notify,
  requestNotifications,
  setWakeLock,
  startTone,
  stopTone,
  unlockAudio,
  wakeLockSupported,
} from "./alerts";
import { formatClock, formatDay, formatTime, formatYear, holidayName, t, weekdayName } from "./i18n";
import * as store from "./store";

/** Remote holiday updates are checked at most this often. */
const HOLIDAY_REFRESH_MS = 6 * 60 * 60 * 1000;
/** Monday-first display order. */
const DISPLAY_DAYS: Weekday[] = [2, 3, 4, 5, 6, 7, 1];

type Screen =
  | { kind: "list" }
  | { kind: "edit"; draft: Alarm; isNew: boolean }
  | { kind: "upcoming"; alarmID: string }
  | { kind: "holidays" };

type UpdateResult = "updated" | "upToDate" | "failed";

const newAlarm = (): Alarm => ({
  id: crypto.randomUUID(),
  hour: 7,
  minute: 0,
  repeatDays: [...WORKDAYS],
  calendarID: "thaiGovernment",
  isEnabled: true,
  overrides: [],
  daysOff: [],
});

export function App() {
  const [alarms, setAlarms] = useState<Alarm[]>(store.loadAlarms);
  const [calendars, setCalendars] = useState<HolidayCalendar[]>(store.loadHolidays);
  const [screen, setScreen] = useState<Screen>({ kind: "list" });
  const [ringState, setRingState] = useState<RingState>(store.loadRingState);
  const [now, setNow] = useState(() => new Date());
  const [permission, setPermission] = useState(() =>
    notificationsSupported() ? Notification.permission : "denied",
  );
  const [keepAwake, setKeepAwake] = useState(store.loadKeepAwake);
  const [bedtime, setBedtime] = useState(store.loadBedtime);
  const [bedtimeNotice, setBedtimeNotice] = useState<string>();
  const minute = Math.floor(now.getTime() / 60_000);
  const bedtimePlan = useMemo(
    () => bedtime.enabled ? planRings(alarms, calendars, now) : [],
    [bedtime.enabled, alarms, calendars, minute],
  );
  const bedtimeRing = bedtimePlan.find((item) => rings(item.decision));
  const bedtimeRingTime = bedtimeRing?.date.getTime();
  const bedtimeRingID = bedtimeRing?.alarmID;
  const bedtimeLabel = alarms.find((alarm) => alarm.id === bedtimeRingID)?.label;
  const plannedBedtime = useRef(bedtimePlan);
  plannedBedtime.current = bedtimePlan;

  useEffect(() => store.saveBedtime(bedtime), [bedtime]);
  useEffect(() => {
    setBedtimeNotice(undefined);
    if (!bedtime.enabled) return;

    const currentTime = new Date();
    // The selected ring and label are captured by the timer; edits re-arm it only
    // when an input that affects this reminder changes.
    const reminder = bedtimeReminder(plannedBedtime.current, alarms, bedtime.sleepMinutes, currentTime);
    if (!reminder) return;
    const text = t.bedtimeNotice(formatClock(reminder.ring.date), reminder.label);
    let timeout: number | undefined;
    const tick = () => {
      const remaining = reminder.date.getTime() - Date.now();
      if (remaining > 0) {
        timeout = window.setTimeout(tick, Math.min(remaining, 2_147_483_647));
      } else if (Date.now() < reminder.ring.date.getTime()) {
        const currentRing = plannedBedtime.current.find((item) => rings(item.decision));
        if (currentRing?.alarmID !== reminder.ring.alarmID ||
            currentRing.date.getTime() !== reminder.ring.date.getTime()) return;
        setBedtimeNotice(text);
        void notify(text, "", `bedtime-${reminder.ring.alarmID}-${reminder.ring.date.getTime()}`);
      }
    };
    tick();
    return () => window.clearTimeout(timeout);
  }, [bedtime.enabled, bedtime.sleepMinutes, bedtimeRingID, bedtimeRingTime, bedtimeLabel]);

  // Persist on every change.
  useEffect(() => store.saveAlarms(alarms), [alarms]);
  useEffect(() => store.saveRingState(ringState), [ringState]);

  // Remote holiday update on launch and when the page comes back, at most every 6 hours; silent on failure.
  useEffect(() => {
    let last = 0;
    const refresh = () => {
      if (document.visibilityState !== "visible" || Date.now() - last < HOLIDAY_REFRESH_MS) return;
      last = Date.now();
      void store.refreshHolidays().then((incoming) => incoming && setCalendars((current) => mergeHolidayData(current, incoming)));
    };
    refresh();
    document.addEventListener("visibilitychange", refresh);
    return () => document.removeEventListener("visibilitychange", refresh);
  }, []);

  // Sound may only start after a user gesture: unlock on the first tap anywhere.
  useEffect(() => {
    const unlock = () => {
      unlockAudio();
      setNow(new Date()); // re-render now so the sound banner hides without waiting for the clock
    };
    window.addEventListener("pointerdown", unlock);
    window.addEventListener("keydown", unlock);
    return () => {
      window.removeEventListener("pointerdown", unlock);
      window.removeEventListener("keydown", unlock);
    };
  }, []);

  // Wake lock follows the toggle and is re-acquired when the page becomes visible again.
  useEffect(() => {
    store.saveKeepAwake(keepAwake);
    void setWakeLock(keepAwake);
    const onVisible = () => void setWakeLock(keepAwake);
    document.addEventListener("visibilitychange", onVisible);
    return () => document.removeEventListener("visibilitychange", onVisible);
  }, [keepAwake]);

  // The clock: tick every second (browsers slow this in background tabs; the grace period covers it).
  useEffect(() => {
    const tick = () => setNow(new Date());
    const id = window.setInterval(tick, 1000);
    document.addEventListener("visibilitychange", tick);
    return () => {
      window.clearInterval(id);
      document.removeEventListener("visibilitychange", tick);
    };
  }, []);

  // What rings is derived from the plan and the ringer state; one ring is shown at a time, earliest first.
  const ringing: DueRing | undefined = dueRings(alarms, calendars, now, ringState)[0];
  const ringingAlarm = ringing && alarms.find((a) => a.id === ringing.alarmID);
  const ringKey = ringing && `${ringing.alarmID}@${ringing.date.getTime()}`;
  useEffect(() => {
    if (!ringing) return;
    const title = ringingAlarm?.label || t.alarm;
    startTone();
    document.title = `⏰ ${title}`;
    void notify(title, formatClock(ringing.date), ringKey!);
    return () => {
      stopTone();
      document.title = t.appName;
    };
  }, [ringKey]);

  function acknowledgeRing(action: "stop" | "snooze") {
    if (!ringing) return;
    setRingState((state) => acknowledge(state, ringing, new Date(), action));
    // A One-time Alarm is done once it has rung.
    if (action === "stop") {
      setAlarms((all) => all.map((a) => (a.id === ringing.alarmID && isOneTime(a) ? { ...a, isEnabled: false } : a)));
    }
  }

  /** Saving or switching an Alarm never rings for a time already past, and cancels its snooze. */
  function commit(alarmID: string, update: (all: Alarm[]) => Alarm[]) {
    setRingState((state) => resetAlarm(state, alarmID, new Date()));
    setAlarms(update);
  }

  const saveDraft = (draft: Alarm) => {
    const times = weekdayExceptions(draft);
    const pinned = pinOneTime({
      ...draft,
      label: draft.label?.trim() || undefined,
      weekdayTimes: Object.keys(times).length ? times : undefined,
    }, new Date());
    commit(pinned.id, (all) => (all.some((a) => a.id === pinned.id) ? all.map((a) => (a.id === pinned.id ? pinned : a)) : [...all, pinned]));
    setScreen({ kind: "list" });
  };

  const toggleAlarm = (alarm: Alarm, on: boolean) =>
    commit(alarm.id, (all) => all.map((a) => (a.id === alarm.id ? (on ? pinOneTime({ ...a, isEnabled: true }, new Date()) : { ...a, isEnabled: false }) : a)));

  const deleteAlarm = (id: string) => {
    setAlarms((all) => all.filter((a) => a.id !== id));
    setRingState((state) => forgetAlarm(state, id));
    setScreen({ kind: "list" });
  };

  const updateAlarm = (alarm: Alarm) => setAlarms((all) => all.map((a) => (a.id === alarm.id ? alarm : a)));

  const askNotifications = async () => setPermission(await requestNotifications());

  /** Fetches the shared holiday file now and merges it, reporting whether anything changed. */
  async function checkHolidayUpdates(): Promise<UpdateResult> {
    const incoming = await store.refreshHolidays();
    if (!incoming) return "failed";
    const merged = mergeHolidayData(calendars, incoming);
    if (JSON.stringify(merged) === JSON.stringify(calendars)) return "upToDate";
    setCalendars(merged);
    return "updated";
  }

  return (
    <div class="app">
      {bedtimeNotice && <p class="notice bedtime-notice" role="status">{bedtimeNotice}</p>}
      {screen.kind === "list" && (
        <AlarmList
          alarms={alarms}
          calendars={calendars}
          now={now}
          snoozes={ringState.snoozes}
          onAdd={() => setScreen({ kind: "edit", draft: newAlarm(), isNew: true })}
          onHolidays={() => setScreen({ kind: "holidays" })}
          onEdit={(a) => setScreen({ kind: "edit", draft: a, isNew: false })}
          onOpen={(a) => setScreen({ kind: "upcoming", alarmID: a.id })}
          onToggle={toggleAlarm}
          onCancelSnooze={(id) => setRingState((state) => resetAlarm(state, id, new Date()))}
          banners={
            <Banners
              soundReady={audioReady()}
              permission={permission}
              onAskNotifications={askNotifications}
              keepAwake={keepAwake}
              onKeepAwake={setKeepAwake}
            />
          }
        />
      )}
      {screen.kind === "edit" && (
        <AlarmEditor
          initial={screen.draft}
          isNew={screen.isNew}
          onCancel={() => setScreen({ kind: "list" })}
          onSave={saveDraft}
          onDelete={() => deleteAlarm(screen.draft.id)}
        />
      )}
      {screen.kind === "upcoming" && (() => {
        const alarm = alarms.find((a) => a.id === screen.alarmID);
        if (!alarm) return null;
        return (
          <Upcoming
            alarm={alarm}
            calendars={calendars}
            now={now}
            onBack={() => setScreen({ kind: "list" })}
            onEdit={() => setScreen({ kind: "edit", draft: alarm, isNew: false })}
            onChange={updateAlarm}
          />
        );
      })()}
      {screen.kind === "holidays" && (
        <Holidays
          calendars={calendars}
          initialCalendar={alarms[0]?.calendarID ?? "thaiGovernment"}
          now={now}
          onBack={() => setScreen({ kind: "list" })}
          onCheckUpdates={checkHolidayUpdates}
          bedtime={bedtime}
          onBedtimeChange={setBedtime}
        />
      )}
      {ringing && (
        <RingView
          time={formatClock(ringing.date)}
          label={ringingAlarm?.label || t.alarm}
          onStop={() => acknowledgeRing("stop")}
          onSnooze={() => acknowledgeRing("snooze")}
        />
      )}
    </div>
  );
}

// --- List -------------------------------------------------------------------------------

function repeatSummary(alarm: Alarm): string {
  if (isOneTime(alarm)) {
    const date = alarm.oneTimeDate && parseLocalDate(alarm.oneTimeDate);
    return date ? `${t.once} · ${formatDay(date)}` : t.once;
  }
  return DISPLAY_DAYS.filter((d) => alarm.repeatDays.includes(d)).map(weekdayName).join(" ");
}

function nextRing(alarm: Alarm, calendars: HolidayCalendar[], now: Date): PlannedRing | undefined {
  return planRings([alarm], calendars, now, 30).find((r) => rings(r.decision));
}

function AlarmList(props: {
  alarms: Alarm[];
  calendars: HolidayCalendar[];
  now: Date;
  snoozes: RingState["snoozes"];
  banners: preact.ComponentChildren;
  onAdd: () => void;
  onHolidays: () => void;
  onEdit: (a: Alarm) => void;
  onOpen: (a: Alarm) => void;
  onToggle: (a: Alarm, on: boolean) => void;
  onCancelSnooze: (alarmID: string) => void;
}) {
  const sorted = [...props.alarms].sort((a, b) => a.hour * 60 + a.minute - (b.hour * 60 + b.minute));
  return (
    <>
      <header class="bar">
        <button class="icon-button quiet" aria-label={t.holidays} title={t.holidays} onClick={props.onHolidays}>
          <svg viewBox="0 0 24 24" width="22" height="22" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
            <rect x="3.5" y="5" width="17" height="15" rx="2.5" />
            <path d="M3.5 10h17M8 3v4M16 3v4" />
          </svg>
        </button>
        <h1>{t.appName}</h1>
        <button class="icon-button" aria-label={t.addAlarm} title={t.addAlarm} onClick={props.onAdd}>
          <svg viewBox="0 0 24 24" width="22" height="22" aria-hidden="true">
            <path d="M12 5v14M5 12h14" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" fill="none" />
          </svg>
        </button>
      </header>
      <main>
        {Object.entries(props.snoozes).map(([alarmID, until]) => {
          const alarm = props.alarms.find((a) => a.id === alarmID);
          if (!alarm || until <= props.now) return null;
          return (
            <div key={alarmID} class="notice snooze" role="status">
              <span>
                {alarm.label || t.alarm} · {t.snoozedUntil} {formatClock(until)}
              </span>
              <button class="link" onClick={() => props.onCancelSnooze(alarmID)}>{t.stop}</button>
            </div>
          );
        })}
        {sorted.length === 0 ? (
          <div class="empty">
            <p class="empty-title">{t.noAlarms}</p>
            <p>{t.tapToAdd}</p>
          </div>
        ) : (
          <ul class="alarms">
            {sorted.map((alarm) => {
              const next = alarm.isEnabled ? nextRing(alarm, props.calendars, props.now) : undefined;
              const exceptions = weekdayExceptions(alarm);
              const timeSummary = DISPLAY_DAYS.flatMap((day) => {
                const time = exceptions[day];
                return time ? [`${weekdayName(day)} ${formatTime(time.hour, time.minute)}`] : [];
              }).join(" · ");
              return (
                <li key={alarm.id} class={alarm.isEnabled ? "alarm" : "alarm off"}>
                  <button class="alarm-main" onClick={() => props.onOpen(alarm)}>
                    <span class="alarm-time">{formatTime(alarm.hour, alarm.minute)}</span>
                    <span class="alarm-meta">
                      {alarm.label && <span class="alarm-label">{alarm.label}</span>}
                      <span>{repeatSummary(alarm)}</span>
                      {timeSummary && <span>{timeSummary}</span>}
                      <span class="muted">{t.calendarNames[alarm.calendarID]}</span>
                      {next && (
                        <span class="next">
                          {t.next}: {formatDay(next.date)}
                        </span>
                      )}
                    </span>
                  </button>
                  <div class="alarm-actions">
                    <Switch
                      checked={alarm.isEnabled}
                      label={`${formatTime(alarm.hour, alarm.minute)} ${t.enabled}`}
                      onChange={(on) => props.onToggle(alarm, on)}
                    />
                    <button class="link" onClick={() => props.onEdit(alarm)}>{t.edit}</button>
                  </div>
                </li>
              );
            })}
          </ul>
        )}
        {props.banners}
      </main>
    </>
  );
}

function Banners(props: {
  soundReady: boolean;
  permission: NotificationPermission;
  onAskNotifications: () => void;
  keepAwake: boolean;
  onKeepAwake: (on: boolean) => void;
}) {
  return (
    <section class="banners">
      <p class="notice warn">{t.keepOpen}</p>
      {!props.soundReady && <p class="notice">{t.enableSound}</p>}
      {notificationsSupported() && props.permission === "default" && (
        <button class="secondary" onClick={props.onAskNotifications}>{t.allowNotifications}</button>
      )}
      {notificationsSupported() && props.permission === "denied" && <p class="notice">{t.notificationsBlocked}</p>}
      {wakeLockSupported() && (
        <label class="row-toggle">
          <span>{t.keepAwake}</span>
          <Switch checked={props.keepAwake} label={t.keepAwake} onChange={props.onKeepAwake} />
        </label>
      )}
    </section>
  );
}

function Switch(props: { checked: boolean; label: string; onChange: (on: boolean) => void }) {
  return (
    <input
      type="checkbox"
      role="switch"
      class="switch"
      aria-label={props.label}
      checked={props.checked}
      onChange={(e) => props.onChange(e.currentTarget.checked)}
    />
  );
}

// --- Editor -----------------------------------------------------------------------------

function parseTimeInput(value: string): AlarmTime | undefined {
  if (!/^([01][0-9]|2[0-3]):[0-5][0-9]$/.test(value)) return undefined;
  return { hour: Number(value.slice(0, 2)), minute: Number(value.slice(3)) };
}

function AlarmEditor(props: {
  initial: Alarm;
  isNew: boolean;
  onCancel: () => void;
  onSave: (a: Alarm) => void;
  onDelete: () => void;
}) {
  const [draft, setDraft] = useState(props.initial);
  const [usesWeekdayTimes, setUsesWeekdayTimes] = useState(() => Object.keys(weekdayExceptions(props.initial)).length > 0);

  function toggleDay(day: Weekday) {
    const repeatDays = draft.repeatDays.includes(day)
      ? draft.repeatDays.filter((selected) => selected !== day)
      : [...draft.repeatDays, day];
    if (repeatDays.length === 0) setUsesWeekdayTimes(false);
    setDraft((current) => {
      const weekdayTimes = { ...current.weekdayTimes };
      delete weekdayTimes[day];
      return { ...current, repeatDays, weekdayTimes };
    });
  }

  return (
    <>
      <header class="bar">
        <button class="link" onClick={props.onCancel}>{t.cancel}</button>
        <h1>{props.isNew ? t.addAlarm : t.editAlarm}</h1>
        <button class="link strong" onClick={() => props.onSave(draft)}>{t.save}</button>
      </header>
      <main class="form">
        <label class="field">
          <span>{t.time}</span>
          <input
            type="time"
            class="time-input"
            required
            value={formatTime(draft.hour, draft.minute)}
            onInput={(e) => {
              const time = parseTimeInput(e.currentTarget.value);
              if (time) setDraft((a) => ({ ...a, ...time }));
            }}
          />
        </label>

        <fieldset class="field">
          <legend>{t.repeat}</legend>
          <div class="days">
            {DISPLAY_DAYS.map((d) => (
              <button
                key={d}
                type="button"
                class="day"
                aria-pressed={draft.repeatDays.includes(d)}
                onClick={() => toggleDay(d)}
              >
                {weekdayName(d)}
              </button>
            ))}
          </div>
          {draft.repeatDays.length === 0 && <p class="hint">{t.once}</p>}
        </fieldset>

        {draft.repeatDays.length > 0 && (
          <div class="field">
            <label class="row-toggle">
              <span>{t.differentWeekdayTimes}</span>
              <Switch
                label={t.differentWeekdayTimes}
                checked={usesWeekdayTimes}
                onChange={(on) => {
                  setUsesWeekdayTimes(on);
                  if (!on) setDraft((a) => ({ ...a, weekdayTimes: undefined }));
                }}
              />
            </label>
            {usesWeekdayTimes && DISPLAY_DAYS.filter((day) => draft.repeatDays.includes(day)).map((day) => {
              const time = draft.weekdayTimes?.[day] ?? draft;
              return (
                <label class="row-toggle" key={day}>
                  <span>{weekdayName(day)}</span>
                  <input
                    type="time"
                    required
                    value={formatTime(time.hour, time.minute)}
                    onInput={(e) => {
                      const time = parseTimeInput(e.currentTarget.value);
                      if (time) setDraft((a) => ({ ...a, weekdayTimes: { ...a.weekdayTimes, [day]: time } }));
                    }}
                  />
                </label>
              );
            })}
          </div>
        )}

        <label class="field">
          <span>{t.label}</span>
          <input
            type="text"
            maxLength={60}
            value={draft.label ?? ""}
            placeholder={t.alarm}
            onInput={(e) => setDraft((a) => ({ ...a, label: e.currentTarget.value }))}
          />
        </label>

        <fieldset class="field">
          <legend>{t.skipHolidaysOf}</legend>
          {HOLIDAY_CALENDAR_IDS.map((id: HolidayCalendarID) => (
            <label key={id} class="radio">
              <input
                type="radio"
                name="calendar"
                checked={draft.calendarID === id}
                onChange={() => setDraft((a) => ({ ...a, calendarID: id }))}
              />
              <span>{t.calendarNames[id]}</span>
            </label>
          ))}
          <p class="hint">{t.skipHolidaysHelp}</p>
        </fieldset>

        {!props.isNew && (
          <button class="danger" onClick={props.onDelete}>{t.deleteAlarm}</button>
        )}
      </main>
    </>
  );
}

// --- Upcoming ---------------------------------------------------------------------------

const toggle = (dates: string[], date: string) =>
  dates.includes(date) ? dates.filter((d) => d !== date) : [...dates, date].sort();

function Upcoming(props: {
  alarm: Alarm;
  calendars: HolidayCalendar[];
  now: Date;
  onBack: () => void;
  onEdit: () => void;
  onChange: (a: Alarm) => void;
}) {
  const { alarm } = props;
  // Re-plan at most once a minute; the per-second clock is not needed here.
  const minute = Math.floor(props.now.getTime() / 60000);
  const plan = useMemo(
    () => planRings([alarm], props.calendars, props.now, 30),
    [alarm, props.calendars, minute],
  );
  const calendar = props.calendars.find((c) => c.id === alarm.calendarID);

  return (
    <>
      <header class="bar">
        <button class="link" onClick={props.onBack}>{t.back}</button>
        <h1>
          {formatTime(alarm.hour, alarm.minute)}
          {alarm.label ? ` · ${alarm.label}` : ""}
        </h1>
        <button class="link" onClick={props.onEdit}>{t.edit}</button>
      </header>
      <main>
        <p class="muted center">{t.calendarNames[alarm.calendarID]}</p>
        {!alarm.isEnabled ? (
          <p class="notice">{t.alarmOff}</p>
        ) : plan.length === 0 ? (
          <p class="notice">{t.nothingUpcoming}</p>
        ) : (
          <ul class="upcoming">
            {plan.map((r) => {
              const holiday = calendar && holidayOn(calendar, r.localDate);
              const ringsThen = rings(r.decision);
              const isOverride = alarm.overrides.includes(r.localDate);
              const isDayOff = alarm.daysOff.includes(r.localDate);
              return (
                <li key={r.localDate} class={ringsThen ? "occ" : "occ skip"}>
                  <div class="occ-head">
                    <span class="occ-date">{formatDay(r.date)} · {formatClock(r.date)}</span>
                    <span class={ringsThen ? "pill ring" : "pill silent"}>{ringsThen ? t.rings : t.silent}</span>
                  </div>
                  {holiday && !isOneTime(alarm) && <p class="occ-reason">{holidayName(holiday)}</p>}
                  {r.decision.kind === "ringUncovered" && <p class="occ-reason muted">{t.uncovered}</p>}
                  <div class="occ-actions">
                    {holiday && !isOneTime(alarm) && (
                      <label class="check">
                        <input
                          type="checkbox"
                          checked={isOverride}
                          onChange={() => props.onChange({ ...alarm, overrides: toggle(alarm.overrides, r.localDate) })}
                        />
                        <span>{t.ringAnyway}</span>
                      </label>
                    )}
                    <label class="check">
                      <input
                        type="checkbox"
                        checked={isDayOff}
                        onChange={() => props.onChange({ ...alarm, daysOff: toggle(alarm.daysOff, r.localDate) })}
                      />
                      <span>{t.dayOff}</span>
                    </label>
                  </div>
                </li>
              );
            })}
          </ul>
        )}
      </main>
    </>
  );
}

// --- Ringing ----------------------------------------------------------------------------

// --- Holidays ---------------------------------------------------------------------------

/** Settings screen to check each Holiday Calendar's list, and to fetch updates now. */
function Holidays(props: {
  calendars: HolidayCalendar[];
  initialCalendar: HolidayCalendarID;
  now: Date;
  onBack: () => void;
  onCheckUpdates: () => Promise<UpdateResult>;
  bedtime: ReturnType<typeof store.loadBedtime>;
  onBedtimeChange: (bedtime: ReturnType<typeof store.loadBedtime>) => void;
}) {
  const thisYear = props.now.getFullYear();
  const [calendarID, setCalendarID] = useState<HolidayCalendarID>(props.initialCalendar);
  const [year, setYear] = useState(thisYear);
  const [status, setStatus] = useState<UpdateResult | "checking" | null>(null);

  const calendar = props.calendars.find((c) => c.id === calendarID);
  // Published years, plus this year and next, so a year not yet published (Uncovered) is visible.
  const years = [...new Set([...(calendar?.years.map((y) => y.year) ?? []), thisYear, thisYear + 1])].sort((a, b) => a - b);
  const data = calendar?.years.find((y) => y.year === year);
  const today = localDate(props.now);

  const check = async () => {
    setStatus("checking");
    setStatus(await props.onCheckUpdates());
  };

  return (
    <>
      <header class="bar">
        <button class="link" onClick={props.onBack}>{t.back}</button>
        <h1>{t.holidays}</h1>
      </header>
      <main class="form">
        <section class="field" aria-label={t.bedtimeReminder}>
          <label class="row-toggle">
            <span>{t.bedtimeReminder}</span>
            <Switch
              label={t.bedtimeReminder}
              checked={props.bedtime.enabled}
              onChange={(enabled) => props.onBedtimeChange({ ...props.bedtime, enabled })}
            />
          </label>
          {props.bedtime.enabled && (
            <label class="field">
              <span>{t.sleepLength}</span>
              <select value={props.bedtime.sleepMinutes}
                onChange={(e) => props.onBedtimeChange({ ...props.bedtime, sleepMinutes: Number(e.currentTarget.value) })}
              >
                {SLEEP_LENGTHS.map((minutes) => (
                  <option key={minutes} value={minutes}>{t.sleepHours(minutes / 60)}</option>
                ))}
              </select>
            </label>
          )}
        </section>

        <fieldset class="field">
          <legend>{t.holidayCalendar}</legend>
          {HOLIDAY_CALENDAR_IDS.map((id: HolidayCalendarID) => (
            <label key={id} class="radio">
              <input type="radio" name="holiday-calendar" checked={calendarID === id} onChange={() => setCalendarID(id)} />
              <span>{t.calendarNames[id]}</span>
            </label>
          ))}
        </fieldset>

        <label class="field">
          <span>{t.year}</span>
          <select value={year} onChange={(e) => setYear(Number(e.currentTarget.value))}>
            {years.map((y) => (
              <option key={y} value={y}>{formatYear(y)}</option>
            ))}
          </select>
        </label>

        {!data ? (
          <p class="notice">{t.yearNotAvailable(t.calendarNames[calendarID], formatYear(year))}</p>
        ) : (
          <section aria-label={`${t.calendarNames[calendarID]} ${formatYear(year)}`}>
            <p class="muted holiday-count">{t.holidayCount(data.holidays.length)}</p>
            <ul class="holidays">
              {data.holidays.map((h) => (
                <li key={h.date} class={h.date < today ? "holiday past" : "holiday"}>
                  <span class="holiday-date">{formatDay(parseLocalDate(h.date)!)}</span>
                  <span class="holiday-name">{holidayName(h)}</span>
                </li>
              ))}
            </ul>
            <a class="link" href={data.source} target="_blank" rel="noopener noreferrer">{t.source}</a>
          </section>
        )}

        <button class="secondary" onClick={check} disabled={status === "checking"}>
          {status === "checking" ? t.checking : t.checkUpdates}
        </button>
        {status && status !== "checking" && (
          <p class="hint center" role="status">
            {status === "updated" ? t.updated : status === "upToDate" ? t.upToDate : t.updateFailed}
          </p>
        )}
      </main>
    </>
  );
}

function RingView(props: { time: string; label: string; onStop: () => void; onSnooze: () => void }) {
  const stopRef = useRef<HTMLButtonElement>(null);
  useEffect(() => stopRef.current?.focus(), []);
  return (
    <div class="ring-screen" role="alertdialog" aria-modal="true" aria-labelledby="ring-label">
      <div class="ring-pulse" aria-hidden="true" />
      <p class="ring-time">{props.time}</p>
      <p class="ring-label" id="ring-label">{props.label}</p>
      <div class="ring-actions">
        <button class="ring-snooze" onClick={props.onSnooze}>{t.snooze}</button>
        <button class="ring-stop" ref={stopRef} onClick={props.onStop}>{t.stop}</button>
      </div>
    </div>
  );
}
