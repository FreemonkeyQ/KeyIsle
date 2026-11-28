import { empty, type State, type Binding } from "./desktop-state";

// The browser preview is confined to this page. macOS capabilities use the native bridge.
export function installPreview() {
  let s: State = {
    ...empty,
    current: "",
    settings: { ...empty.settings, enabled: false },
    apps: [
      { id: "com.apple.finder", name: "Finder", source: "", english: false },
      {
        id: "com.apple.Terminal",
        name: "Terminal",
        source: "abc",
        english: false,
      },
      { id: "com.apple.Notes", name: "Notes", source: "", english: false },
    ],
    sources: [
      { id: "abc", name: "ABC" },
      { id: "pinyin", name: "拼音" },
    ],
  };
  window.ipc = {
    postMessage(message) {
      const cmd = JSON.parse(message);
      switch (cmd.op) {
        case "refreshCloud":
        case "get":
          break;
        case "setting":
          if (["lang", "fallback", "style"].includes(cmd.key))
            s = { ...s, settings: { ...s.settings, [cmd.key]: cmd.value } };
          else s = { ...s, notice: "preview" };
          break;
        case "rule":
          s = {
            ...s,
            apps:
              cmd.key === "remove"
                ? s.apps.filter((a) => a.id !== cmd.id)
                : s.apps.map((a) =>
                    a.id === cmd.id ? { ...a, [cmd.key]: cmd.value } : a,
                  ),
          };
          break;
        case "shortcut": {
          const keys: Record<string, Binding> = { ...s.keys };
          if (cmd.value) keys[cmd.id] = cmd.value;
          else delete keys[cmd.id];
          s = { ...s, keys };
          break;
        }
        default:
          s = { ...s, notice: "preview" };
      }
      window.dispatchEvent(
        new CustomEvent("input-state", { detail: { ...s } }),
      );
    },
  };
}
