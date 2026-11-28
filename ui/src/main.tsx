import "./style.css";
import { createRoot } from "react-dom/client";
import { Desktop } from "./Desktop";
import { installPreview } from "./preview";

declare global {
  interface Window {
    desktop?: { title: string; screenshot: boolean; nativeSnapshot: boolean };
    ipc?: { postMessage: (message: string) => void };
  }
}
const appearance = window.matchMedia("(prefers-color-scheme: dark)");
function applyAppearance() {
  const mode = appearance.matches ? "dark" : "light";
  document.documentElement.className = mode;
  document.documentElement.dataset.theme = mode;
}
applyAppearance();
appearance.addEventListener("change", applyAppearance);
if (!window.desktop) installPreview();
function capture() {
  if (!window.desktop?.screenshot) return;
  document.fonts.ready.then(() => requestAnimationFrame(() => requestAnimationFrame(() =>
    window.ipc?.postMessage(JSON.stringify({ op: "windowSnapshot" }))
  )));
}
createRoot(document.getElementById("root")!).render(<Desktop onReady={capture} />);
