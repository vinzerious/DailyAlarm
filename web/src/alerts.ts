// Browser side effects for ringing: alarm tone (Web Audio), system notification, screen wake lock.

let audio: AudioContext | undefined;
let toneTimer: number | undefined;

/**
 * Browsers only allow sound after a user gesture. Call from any tap/click; once the context is
 * running it stays usable for alarms later, even without a fresh gesture.
 */
export function unlockAudio() {
  audio ??= new AudioContext();
  if (audio.state === "suspended") void audio.resume();
}

export const audioReady = () => audio?.state === "running";

/**
 * Loops a two-tone beep pattern until `stopTone`. If sound is still locked (e.g. a ring restored
 * after a reload), the loop waits silently and becomes audible on the next tap via `unlockAudio`.
 */
export function startTone() {
  stopTone();
  const ctx = (audio ??= new AudioContext());
  if (ctx.state === "suspended") void ctx.resume();
  const burst = () => {
    // A suspended context does not advance time; scheduling then would play every queued beep at once.
    if (ctx.state !== "running") return;
    const start = ctx.currentTime + 0.05;
    for (let i = 0; i < 4; i++) {
      const at = start + i * 0.22;
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = "square";
      osc.frequency.value = i % 2 === 0 ? 880 : 1175;
      gain.gain.setValueAtTime(0.0001, at);
      gain.gain.exponentialRampToValueAtTime(0.35, at + 0.01);
      gain.gain.exponentialRampToValueAtTime(0.0001, at + 0.18);
      osc.connect(gain).connect(ctx.destination);
      osc.start(at);
      osc.stop(at + 0.2);
    }
  };
  burst();
  toneTimer = window.setInterval(burst, 1400);
}

export function stopTone() {
  if (toneTimer !== undefined) window.clearInterval(toneTimer);
  toneTimer = undefined;
}

// --- Notifications ----------------------------------------------------------------------

export const notificationsSupported = () => "Notification" in window;

export async function requestNotifications(): Promise<NotificationPermission> {
  if (!notificationsSupported()) return "denied";
  return Notification.requestPermission();
}

/**
 * Shows a system notification (via the service worker where available, required on Android).
 * `tag` identifies the ring, so a page reload does not show a second notification for it.
 */
export async function notify(title: string, body: string, tag: string) {
  if (!notificationsSupported() || Notification.permission !== "granted") return;
  const options: NotificationOptions = {
    body, tag, requireInteraction: true, icon: "icon-192.png",
  };
  try {
    const registration = await navigator.serviceWorker?.getRegistration();
    if (registration) return await registration.showNotification(title, options);
    new Notification(title, options);
  } catch {
    // Some browsers throw for page-created notifications; the in-page ring still shows.
  }
}

// --- Screen wake lock -------------------------------------------------------------------

export const wakeLockSupported = () => "wakeLock" in navigator;

let sentinel: WakeLockSentinel | undefined;

/** Holds or releases the screen wake lock. The browser drops it when the page is hidden; call again on visibility. */
export async function setWakeLock(on: boolean) {
  if (!wakeLockSupported()) return;
  if (!on) {
    await sentinel?.release();
    sentinel = undefined;
    return;
  }
  if (sentinel && !sentinel.released) return;
  if (document.visibilityState !== "visible") return;
  try {
    sentinel = await navigator.wakeLock.request("screen");
  } catch {
    // Denied (e.g. battery saver); the toggle stays on and retries on the next visibility change.
  }
}
