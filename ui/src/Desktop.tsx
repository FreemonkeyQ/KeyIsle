import { useCallback, useEffect, useState } from "react";
import { Button, Modal } from "@heroui/react";
import {
  ArrowDownToLine,
  ArrowUpFromLine,
  Check,
  Cloud,
  FileBox,
  RefreshCw,
  Settings2,
  X,
} from "lucide-react";
import { Choice, SettingSwitch, Toggle } from "./controls";
import { empty, send, setting, type State } from "./desktop-state";
import { languages, translator, type Message } from "./strings";
import {
  ApplicationRules,
  sourceOptions,
  Positions,
  Access,
  type GroupProps,
} from "./Workspace";
import { Shortcuts } from "./Shortcuts";
import mark from "./keyisle.png";
import "./desktop.css";

function General({ s, t }: GroupProps) {
  const q = s.settings;
  return (
    <>
      <div className="settings-group">
        <div className="setting-line">
          <div>
            <strong>{t("fallback")}</strong>
            <p>{t("fallbackHelp")}</p>
          </div>
          <Choice
            label={t("fallback")}
            value={q.fallback}
            options={sourceOptions(s, q.fallback, t("keep"), t)}
            change={(v) => setting("fallback", v)}
          />
        </div>

        <SettingSwitch
          label={t("login")}
          value={s.login}
          onChange={(v) => setting("login", v)}
        />
        <SettingSwitch
          label={t("hideMenu")}
          value={q.hideMenu}
          onChange={(v) => setting("hideMenu", v)}
        />
        <SettingSwitch
          label={t("floating")}
          value={q.floating}
          onChange={(v) => setting("floating", v)}
        />
        {(["anchor", "style", "lang"] as const).map((k) => (
          <div className="setting-line" key={k}>
            <strong>{t(k)}</strong>
            <Choice
              label={t(k)}
              value={q[k]}
              disabled={k === "anchor" && !q.floating}
              change={(v) => setting(k, v)}
              options={
                k === "lang"
                  ? Object.entries(languages).map(([id, name]) => ({
                      id,
                      name,
                    }))
                  : (k === "anchor"
                      ? (["free", "corner"] as const)
                      : (["glass", "blur"] as const)
                    ).map((id) => ({ id, name: t(id) }))
              }
            />
          </div>
        ))}
      </div>
      <Access s={s} t={t} />
    </>
  );
}
const statuses = {
  idle: "waiting",
  pending: "pending",
  syncing: "syncing",
  downloading: "fetching",
  synced: "synced",
  offline: "cloudOff",
} as const;
function Management({ s, t }: GroupProps) {
  useEffect(() => {
    const refresh = () => send("refreshCloud");
    refresh();
    const timer = window.setInterval(refresh, 5000);
    return () => window.clearInterval(timer);
  }, []);
  const bothSources = s.hasSyncedRules && s.hasCloudArchive;
  return (
    <>
      <section className="transfer">
        <h3>
          <Cloud />
          {t("cloud")}
        </h3>
        <p>{t("syncHelp")}</p>
        <SettingSwitch
          label={t("autoSync")}
          value={s.settings.autoSync}
          onChange={(v) => setting("autoSync", v)}
        />
        {s.settings.autoSync && (
          <div className="sync-line">
            <span role="status">{t(statuses[s.syncStatus] ?? "waiting")}</span>
            <Button
              variant="secondary"
              size="sm"
              isDisabled={!s.cloudAvailable || s.syncStatus === "syncing"}
              onPress={() => send("syncNow")}
            >
              <RefreshCw size={14} />
              {t("syncNow")}
            </Button>
          </div>
        )}
        <div className="backup-actions">
          <Button
            size="sm"
            variant="secondary"
            isDisabled={!s.cloudAvailable}
            onPress={() => send("upload")}
          >
            {t("upload")}
          </Button>
          <Button
            size="sm"
            variant="secondary"
            isDisabled={!s.cloudAvailable || s.readingSyncedRules || !(s.hasSyncedRules || s.hasCloudArchive)}
            onPress={() => send(s.hasSyncedRules ? "restoreSync" : "download")}
          >
            {t(bothSources ? "restoreSynced" : "download")}
          </Button>
          {bothSources && (
            <Button size="sm" variant="secondary" isDisabled={!s.cloudAvailable || s.readingSyncedRules} onPress={() => send("download")}>
              {t("restoreArchive")}
            </Button>
          )}
        </div>
        <p>
          {!s.cloudAvailable
            ? t("cloudOff")
            : s.cloudDate
              ? t("date") +
                " · " +
                new Date(s.cloudDate * 1000).toLocaleString(s.settings.lang)
              : s.hasSyncedRules ? t("syncedAvailable") : s.hasCloudArchive ? t("restoreArchive") : t("noBackup")}
        </p>
      </section>
      <section className="transfer">
        <h3>
          <FileBox />
          {t("files")}
        </h3>
        <p>{t("filesHelp")}</p>
        <div className="backup-actions">
          <Button size="sm" variant="secondary" onPress={() => send("import")}>
            <ArrowDownToLine size={15} />
            {t("import")}
          </Button>
          <Button size="sm" variant="secondary" onPress={() => send("export")}>
            <ArrowUpFromLine size={15} />
            {t("export")}
          </Button>
        </div>
      </section>
    </>
  );
}
const noticeKeys: Record<string, Message> = {
  preview: "preview",
  "shortcut-conflict": "conflict",
  "need-modifier": "modifier",
  "ax-required": "accessHelp",
  "punctuation-permission": "accessHelp",
  "position-unavailable": "noHit",
  "invalid-file": "invalidFile",
  "source-unavailable": "unavailable",
  "cloud-unavailable": "cloudOff",
  downloading: "downloading",
  exported: "done",
  imported: "done",
  uploaded: "backupWritten",
};
export function Desktop({ onReady }: { onReady: () => void }) {
  const [s, setState] = useState<State>(empty),
    [ready, setReady] = useState(false);
  const [sheet, setSheet] = useState<"general" | "storage" | null>(null);
  const [view, setView] = useState<"appTab" | "fieldTab" | "keyTab">("appTab");
  const [dismissed, setDismissed] = useState("");
  const t = useCallback(translator(s.settings.lang), [s.settings.lang]);
  useEffect(() => {
    const update = (event: Event) => {
      setState((event as CustomEvent<State>).detail);
      setReady(true);
      if (!(event as CustomEvent<State>).detail.notice) setDismissed("");
    };
    window.addEventListener("input-state", update);
    send("get");
    return () => window.removeEventListener("input-state", update);
  }, []);
  useEffect(() => {
    if (ready) onReady();
  }, [ready, onReady]);
  useEffect(() => {
    document.documentElement.lang = s.settings.lang;
    document.documentElement.dataset.material = s.settings.style;
  }, [s.settings.lang, s.settings.style]);
  const nativeToolbar = Boolean(window.desktop?.nativeSnapshot);
  useEffect(() => {
    if (!nativeToolbar || !ready) return;
    const keys = ["appTab", "fieldTab", "keyTab"] as const;
    send("toolbar", {
      labels: [
        ...keys.map((k) => t(k)),
        t("storage"),
        t("general"),
        s.settings.lang === "zh" ? "键屿 KeyIsle" : "KeyIsle",
        t("rules"),
      ],
      selected: keys.indexOf(view),
    });
    const activate = (event: Event) => {
      const key = (event as CustomEvent<string>).detail;
      if (key === "storage" || key === "general") {
        setSheet(key);
        return;
      }
      if (key === "appTab" || key === "fieldTab" || key === "keyTab") {
        if (s.capturing && key !== "fieldTab")
          send("capture", { value: false });
        setSheet(null);
        setView(key);
      }
    };
    window.addEventListener("keyisle-toolbar", activate);
    return () => window.removeEventListener("keyisle-toolbar", activate);
  }, [nativeToolbar, ready, view, t, s.settings.lang, s.capturing]);
  useEffect(() => {
    if (!s.theme?.accent) return;
    const root = document.documentElement;
    root.style.setProperty("--system-accent", s.theme.accent);
    root.style.setProperty("--system-on-accent", s.theme.onAccent);
    root.className = s.theme.dark ? "dark" : "light";
    root.dataset.theme = root.className;
  }, [s.theme?.accent, s.theme?.onAccent, s.theme?.dark]);
  const source = s.sources.find((v) => v.id === s.current)?.name || "—";
  const notice = s.notice && s.notice !== dismissed && (
    <div role="status" className="feedback">
      <span>{noticeKeys[s.notice] ? t(noticeKeys[s.notice]) : s.notice}</span>
      <Button
        isIconOnly
        size="sm"
        variant="ghost"
        aria-label={t("clear")}
        onPress={() => setDismissed(s.notice)}
      >
        <X size={14} />
      </Button>
    </div>
  );
  return (
    <main className="desk">
      {!nativeToolbar && (
        <header className="mast">
          <div className="identity">
            <img src={mark} alt="" />
            <h1>
              {s.settings.lang === "zh" ? (
                <>
                  键屿 <small>KeyIsle</small>
                </>
              ) : (
                "KeyIsle"
              )}
            </h1>
          </div>
          <nav className="library-nav" aria-label={t("rules")}>
            {(["appTab", "fieldTab", "keyTab"] as const).map((key) => (
              <button
                key={key}
                aria-current={view === key ? "page" : undefined}
                onClick={() => {
                  if (s.capturing && key !== "fieldTab")
                    send("capture", { value: false });
                  setView(key);
                }}
              >
                {t(key)}
              </button>
            ))}
          </nav>
          <div className="tools">
            {(["storage", "general"] as const).map((key) => {
              const Icon = key === "storage" ? Cloud : Settings2;
              return (
                <span key={key} title={t(key)}>
                  <Button
                    size="sm"
                    variant="ghost"
                    aria-label={t(key)}
                    onPress={() => setSheet(key)}
                  >
                    <Icon size={17} />
                  </Button>
                </span>
              );
            })}
          </div>
        </header>
      )}
      {!window.desktop && <p className="preview-badge">{t("preview")}</p>}
      <div className="library-body" key={view}>
        {view === "appTab" ? (
          <ApplicationRules s={s} t={t} />
        ) : view === "fieldTab" ? (
          <Positions s={s} t={t} />
        ) : (
          <Shortcuts s={s} t={t} />
        )}
      </div>
      <section className="glass activity" aria-label={t("auto")}>
        <div className="switch-block">
          <div className="switch-label">
            <h2>{t("auto")}</h2>
            <span className="service-state">
              {t(s.settings.enabled ? "running" : "paused")}
            </span>
          </div>
          <Toggle
            label={t("auto")}
            value={s.settings.enabled}
            onChange={(v) => setting("enabled", v)}
          />
        </div>
        <dl>
          <div>
            <dt>{t("current")}</dt>
            <dd title={source}>{source}</dd>
          </div>
          <div>
            <dt>{t("count")}</dt>
            <dd>{s.count.toLocaleString(s.settings.lang)}</dd>
          </div>
        </dl>
      </section>
      {!sheet && notice}
      <Modal
        isOpen={sheet !== null}
        onOpenChange={(open) => {
          if (!open) setSheet(null);
        }}
      >
        <Modal.Backdrop>
          <Modal.Container>
            <Modal.Dialog
              className="glass sheet"
              aria-label={t(sheet === "general" ? "general" : "storage")}
            >
              <Modal.Header>
                <Modal.Heading>
                  {t(sheet === "general" ? "general" : "storage")}
                </Modal.Heading>
                <Button
                  size="sm"
                  isIconOnly
                  variant="ghost"
                  aria-label={t("close")}
                  onPress={() => setSheet(null)}
                >
                  <X size={18} />
                </Button>
              </Modal.Header>
              <Modal.Body>
                {sheet === "general" ? (
                  <General s={s} t={t} />
                ) : (
                  <Management s={s} t={t} />
                )}
                {notice && (
                  <div className="inline-notice">
                    <Check size={15} />
                    {notice}
                  </div>
                )}
              </Modal.Body>
            </Modal.Dialog>
          </Modal.Container>
        </Modal.Backdrop>
      </Modal>
    </main>
  );
}
