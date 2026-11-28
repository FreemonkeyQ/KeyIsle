import { useEffect, useState } from "react";
import { Button } from "@heroui/react";
import { Command, X } from "lucide-react";
import { send, type Binding } from "./desktop-state";
import type { GroupProps } from "./Workspace";

const keyNames: Record<string, string> = {
  Space: "Space",
  Enter: "Return",
  Backspace: "Delete",
  Tab: "Tab",
  ArrowUp: "Up",
  ArrowDown: "Down",
  ArrowLeft: "Left",
  ArrowRight: "Right",
  Comma: ",",
  Period: ".",
  Slash: "/",
  Semicolon: ";",
  Quote: "'",
  Minus: "-",
  Equal: "=",
  BracketLeft: "[",
  BracketRight: "]",
  Backslash: "\\",
  Backquote: "`",
};
function binding(event: KeyboardEvent): Binding | undefined {
  const k =
    keyNames[event.code] ??
    (/^Key[A-Z]$/.test(event.code)
      ? event.code.slice(3).toLowerCase()
      : /^Digit[0-9]$/.test(event.code)
        ? event.code.slice(5)
        : /^F([1-9]|1[0-2])$/.test(event.code)
          ? event.code
          : undefined);
  if (!k) return;
  const mods =
    (event.ctrlKey ? "⌃" : "") +
    (event.altKey ? "⌥" : "") +
    (event.shiftKey ? "⇧" : "") +
    (event.metaKey ? "⌘" : "");
  if (!mods && !/^F[0-9]+$/.test(k)) return;
  return { keyCodeString: k, modifierFlagsString: mods };
}
export function Shortcuts({ s, t }: GroupProps) {
  const [record, setRecord] = useState("");
  const [hint, setHint] = useState("");
  useEffect(() => {
    if (!record) return;
    const stop = () => setRecord("");
    const handle = (e: KeyboardEvent) => {
      e.preventDefault();
      e.stopPropagation();
      if (e.key === "Escape") {
        stop();
        return;
      }
      if (["Shift", "Meta", "Control", "Alt"].includes(e.key)) return;
      const value = binding(e);
      if (!value) {
        setHint(t("modifier"));
        return;
      }
      send("shortcut", { id: record, value });
      stop();
      setHint("");
    };
    window.addEventListener("keydown", handle, true);
    window.addEventListener("blur", stop);
    return () => {
      window.removeEventListener("keydown", handle, true);
      window.removeEventListener("blur", stop);
    };
  }, [record, t]);
  return (
    <section className="library-page">
      <div className="page-heading">
        <h2>
          {t("shortcutsTitle")} <small>{s.sources.length}</small>
        </h2>
      </div>
      <div className="keys-list">
        {s.sources.map((source) => {
          const key = s.keys[source.id];
          return (
            <div className="hotkey-row" key={source.id}>
              <span>
                <Command size={16} />
                {source.name}
              </span>
              <Button
                size="sm"
                variant={record === source.id ? "primary" : "secondary"}
                onPress={() => {
                  setRecord(record === source.id ? "" : source.id);
                  setHint("");
                }}
              >
                {record === source.id
                  ? t("recording")
                  : key
                    ? key.modifierFlagsString + key.keyCodeString.toUpperCase()
                    : t("record")}
              </Button>
              {key && (
                <Button
                  isIconOnly
                  size="sm"
                  variant="ghost"
                  aria-label={t("clear") + " " + source.name}
                  onPress={() => {
                    setRecord("");
                    send("shortcut", { id: source.id, value: null });
                  }}
                >
                  <X size={15} />
                </Button>
              )}
              {s.conflicts.includes(source.id) && (
                <small>{t("conflict")}</small>
              )}
            </div>
          );
        })}
        {hint && (
          <p className="pane-note" role="status">
            {hint}
          </p>
        )}
      </div>
    </section>
  );
}
