// Browser side effects for ringing: alarm tone (Web Audio), system notification, screen wake lock.

import type { AlarmSound } from "./core/domain";

let audio: AudioContext | undefined;
const buffers = new Map<AlarmSound, Promise<AudioBuffer>>();
let ringing: AbortController | undefined;
let preview: AbortController | undefined;

/** Unlock audio from user input. A ring restored after a reload waits for this gesture. */
export function unlockAudio() {
  audio ??= new AudioContext();
  if (audio.state === "suspended") void audio.resume();
}

export const audioReady = () => audio?.state === "running";

async function loadSound(context: AudioContext, sound: AlarmSound): Promise<AudioBuffer> {
  const cached = buffers.get(sound);
  if (cached) return cached;
  const decoded = fetch(`${import.meta.env.BASE_URL}sounds/${sound}.wav`).then(async (response) => {
    if (!response.ok) throw new Error(`Alarm sound unavailable: ${sound}`);
    return context.decodeAudioData(await response.arrayBuffer());
  });
  buffers.set(sound, decoded);
  try {
    return await decoded;
  } catch (error) {
    buffers.delete(sound);
    throw error;
  }
}

async function playSound(sound: AlarmSound, loop: boolean, signal: AbortSignal) {
  const context = (audio ??= new AudioContext());
  try {
    const buffer = await loadSound(context, sound);
    if (signal.aborted) return;

    const source = context.createBufferSource();
    const volume = context.createGain();
    source.buffer = buffer;
    source.loop = loop;
    source.connect(volume).connect(context.destination);
    const start = context.currentTime;
    volume.gain.setValueAtTime(loop ? 0.1 : 1, start);
    if (loop) volume.gain.linearRampToValueAtTime(1, start + 60);

    const stop = () => source.stop();
    signal.addEventListener("abort", stop, { once: true });
    source.onended = () => {
      signal.removeEventListener("abort", stop);
      source.disconnect();
      volume.disconnect();
    };
    source.start(start);
  } catch (error) {
    if (!signal.aborted) console.warn("Couldn't play alarm sound:", error);
  }
}

export function startTone(sound: AlarmSound) {
  stopTone();
  stopTonePreview();
  ringing = new AbortController();
  void playSound(sound, true, ringing.signal);
}

export function stopTone() {
  ringing?.abort();
  ringing = undefined;
}

export function previewTone(sound: AlarmSound) {
  if (ringing) return;
  stopTonePreview();
  unlockAudio();
  preview = new AbortController();
  void playSound(sound, false, preview.signal);
}

export function stopTonePreview() {
  preview?.abort();
  preview = undefined;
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
