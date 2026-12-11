/// <reference types="vitest/config" />
import { defineConfig, type Plugin } from "vite";
import preact from "@preact/preset-vite";
import { createHash } from "node:crypto";
import { readFileSync, readdirSync } from "node:fs";

const PUBLIC_FILES = [
  "manifest.webmanifest", "icon.svg", "icon-192.png", "icon-512.png",
  ...readdirSync(new URL("./public/sounds", import.meta.url)).filter((file) => file.endsWith(".wav")).sort()
    .map((file) => `sounds/${file}`),
];

/**
 * Emits `sw.js`: precaches every built file (the app shell) so the app opens offline,
 * and serves assets cache-first (pages network-first, so a new build shows at once). The cache
 * name hashes the bundle names and the public files' content, so any change replaces the old
 * cache. Holiday updates are fetched by the page, not cached here.
 */
function serviceWorker(): Plugin {
  return {
    name: "dailyalarm-service-worker",
    apply: "build",
    generateBundle(_options, bundle) {
      const files = ["./", ...Object.keys(bundle).map((f) => `./${f}`), ...PUBLIC_FILES.map((f) => `./${f}`)];
      const hash = createHash("sha256").update(Object.keys(bundle).sort().join("|"));
      for (const f of PUBLIC_FILES) hash.update(readFileSync(new URL(`./public/${f}`, import.meta.url)));
      const source = `const CACHE = "dailyalarm-${hash.digest("hex").slice(0, 12)}";
const FILES = ${JSON.stringify(files)};
self.addEventListener("install", (event) => {
  event.waitUntil(caches.open(CACHE).then((cache) => cache.addAll(FILES.map((f) => new Request(f, { cache: "reload" })))).then(() => self.skipWaiting()));
});
self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((k) => k.startsWith("dailyalarm-") && k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim()),
  );
});
self.addEventListener("fetch", (event) => {
  const url = new URL(event.request.url);
  if (event.request.method !== "GET" || url.origin !== self.location.origin) return;
  // Pages: network first so a new build shows at once; the cached shell when offline.
  if (event.request.mode === "navigate") {
    event.respondWith(fetch(event.request).catch(() => caches.match("./")));
    return;
  }
  // Hashed assets and icons: cache first.
  event.respondWith(caches.match(event.request).then((hit) => hit || fetch(event.request)));
});
self.addEventListener("notificationclick", (event) => {
  event.notification.close();
  event.waitUntil(
    self.clients.matchAll({ type: "window", includeUncontrolled: true }).then((windows) =>
      windows.length ? windows[0].focus() : self.clients.openWindow("./"),
    ),
  );
});
`;
      this.emitFile({ type: "asset", fileName: "sw.js", source });
    },
  };
}

export default defineConfig({
  // Relative asset URLs so the build works from any sub-path (e.g. a GitHub Pages project site).
  base: "./",
  plugins: [preact(), serviceWorker()],
  // The holiday data file lives in the iOS app; allow importing it from outside web/.
  server: { fs: { allow: [".."] } },
  test: { include: ["src/**/*.test.ts"] },
});
