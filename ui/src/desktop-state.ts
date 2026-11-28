export type Lang = "zh" | "en" | "ja" | "ko" | "fr" | "es" | "de" | "pt";
export interface Source {
  id: string;
  name: string;
}
export interface AppRule extends Source {
  source: string;
  english: boolean;
}
export interface Position extends Source {
  app: string;
  match: string;
  source: string;
}
export interface Binding {
  modifierFlagsString: string;
  keyCodeString: string;
}
export interface State {
  theme?: { accent: string; onAccent: string; dark: boolean };
  apps: AppRule[];
  positions: Position[];
  sources: Source[];
  keys: Record<string, Binding>;
  current: string;
  count: number;
  trusted: boolean;
  capturing: boolean;
  login: boolean;
  syncStatus:
    | "idle"
    | "pending"
    | "syncing"
    | "downloading"
    | "synced"
    | "offline";
  cloudAvailable: boolean;
  cloudDate: number;
  hasCloudArchive: boolean;
  hasSyncedRules: boolean;
  readingSyncedRules: boolean;
  conflicts: string[];
  notice: string;
  icons: Record<string, string>;
  settings: {
    autoSync: boolean;
    enabled: boolean;
    fallback: string;
    hideMenu: boolean;
    floating: boolean;
    anchor: string;
    style: string;
    lang: Lang;
  };
}
export const empty: State = {
  apps: [],
  positions: [],
  sources: [],
  keys: {},
  current: "",
  count: 0,
  trusted: false,
  capturing: false,
  syncStatus: "idle",
  login: false,
  cloudAvailable: false,
  cloudDate: 0,
  hasCloudArchive: false,
  hasSyncedRules: false,
  readingSyncedRules: false,
  conflicts: [],
  notice: "",
  icons: {},
  settings: {
    autoSync: false,
    enabled: true,
    fallback: "",
    hideMenu: false,
    floating: false,
    anchor: "free",
    style: "glass",
    lang: "zh",
  },
};
export function send(op: string, args: Record<string, unknown> = {}) {
  window.ipc?.postMessage(JSON.stringify({ op, ...args }));
}
export const setting = (key: string, value: string | boolean) =>
  send("setting", { key, value });
