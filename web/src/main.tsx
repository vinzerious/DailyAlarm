import { render } from "preact";
import { App } from "./app";
import { lang, t } from "./i18n";
import "./styles.css";

document.documentElement.lang = lang;
document.title = t.appName;
render(<App />, document.getElementById("app")!);

// The service worker (built by vite.config.ts) makes the app installable and work offline.
if (import.meta.env.PROD && "serviceWorker" in navigator) {
  void navigator.serviceWorker.register("./sw.js").catch((error) => console.warn("Service worker not registered:", error));
}
