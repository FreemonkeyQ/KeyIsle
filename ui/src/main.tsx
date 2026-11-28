import "./style.css";
import { useEffect } from "react";
import { createRoot } from "react-dom/client";
import { Info, Keyboard } from "lucide-react";
import { Preferences } from "./demo/Preferences";
import { RuleList } from "./demo/RuleList";
import { Desktop } from "./Desktop";
import { installPreview } from "./preview";

declare global {
  interface Window {
    desktop?: {
      title: string;
      styles: Record<string, string>;
      screenshot: boolean;
      nativeSnapshot: boolean;
    };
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

const desktop = window.desktop;
if (!desktop) installPreview();
const title = desktop?.title || "KeyIsle";
document.title = title;
for (const [name, value] of Object.entries(desktop?.styles ?? {})) {
  document.documentElement.style.setProperty(name, value);
}

function capture() {
  if (!desktop?.screenshot) return;
  document.fonts.ready.then(async () => {
    if (desktop.nativeSnapshot) {
      requestAnimationFrame(() =>
        requestAnimationFrame(() =>
          window.ipc?.postMessage(JSON.stringify({ op: "windowSnapshot" })),
        ),
      );
      return;
    }
    try {
      const { domToPng } = await import("modern-screenshot");
      const png = await domToPng(document.documentElement, {
        width: window.innerWidth,
        height: window.innerHeight,
        scale: 1,
      });
      window.ipc?.postMessage(png);
    } catch (error) {
      window.ipc?.postMessage("error:" + String(error));
    }
  });
}
function LegacyEditor() {
  useEffect(capture, []);
  return (
    <main className="workspace">
      <header className="masthead">
        <span className="brand-icon">
          <Keyboard strokeWidth={1.65} size={29} />
        </span>
        <div>
          <h1>{title}</h1>
          <p>Manage keyboard input sources for each application.</p>
        </div>
      </header>
      <div className="workspace-grid">
        <RuleList />
        <Preferences />
      </div>
      <footer className="workspace-footer">
        <Info size={14} />
        Rules apply to this session. System input sources are managed
        separately.
      </footer>
    </main>
  );
}

createRoot(document.getElementById("root")!).render(
  desktop?.nativeSnapshot === false ? (
    <LegacyEditor />
  ) : (
    <Desktop onReady={capture} />
  ),
);
