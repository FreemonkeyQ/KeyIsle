import { useState } from "react";
import { Button, Modal } from "@heroui/react";
import {
  AppWindow,
  ArrowDownUp,
  Crosshair,
  Ellipsis,
  MousePointer2,
  Plus,
  Search,
  ShieldCheck,
  Trash2,
  X,
} from "lucide-react";
import { Choice, SettingSwitch } from "./controls";
import { send, type State } from "./desktop-state";
import type { Message } from "./strings";

export type Text = (key: Message) => string;
export type GroupProps = { s: State; t: Text };
export function sourceOptions(s: State, value: string, none: string, t: Text) {
  const options = [{ id: "", name: none }, ...s.sources];
  if (value && !options.some((o) => o.id === value))
    options.push({ id: value, name: value + " · " + t("unavailable") });
  return options;
}
export function ApplicationRules({ s, t }: GroupProps) {
  const [query, setQuery] = useState("");
  const [sort, setSort] = useState<"original" | "asc" | "desc">("original");
  const [editing, setEditing] = useState<string | null>(null);
  const active = s.apps.find((rule) => rule.id === editing);
  const q = query.trim().toLocaleLowerCase();
  const rows = s.apps.filter(
    (a) => !q || (a.name + " " + a.id).toLocaleLowerCase().includes(q),
  );
  if (sort !== "original")
    rows.sort(
      (a, b) => a.name.localeCompare(b.name) * (sort === "asc" ? 1 : -1),
    );
  return (
    <section className="library-page" aria-labelledby="app-title">
      <div className="page-heading">
        <h2 id="app-title">
          {t("appRules")} <small>{s.apps.length}</small>
        </h2>
        <div className="page-tools">
          <label className="search-box">
            <Search size={15} />
            <input
              type="search"
              aria-label={t("search")}
              placeholder={t("search")}
              value={query}
              onChange={(e) => setQuery(e.target.value)}
            />
          </label>
          <Button size="sm" onPress={() => send("pick")}>
            <Plus size={15} />
            {t("add")}
          </Button>
        </div>
      </div>
      <div className="app-scroll">
        <table>
          <thead>
            <tr>
              <th
                scope="col"
                aria-sort={
                  sort === "original"
                    ? "none"
                    : sort === "asc"
                      ? "ascending"
                      : "descending"
                }
              >
                <button
                  className="sort"
                  onClick={() => setSort(sort === "asc" ? "desc" : "asc")}
                >
                  {t("app")}
                  <ArrowDownUp size={12} />
                </button>
              </th>
              <th scope="col">{t("source")}</th>

              <th scope="col" aria-label={t("details")} />
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => (
              <tr key={r.id}>
                <td>
                  <div className="app-cell">
                    <span className="app-icon">
                      {s.icons[r.id] ? (
                        <img alt="" src={s.icons[r.id]} />
                      ) : (
                        <AppWindow size={20} />
                      )}
                    </span>
                    <div>
                      <strong title={r.name}>{r.name}</strong>
                    </div>
                  </div>
                </td>
                <td>
                  <Choice
                    label={r.name + " · " + t("source")}
                    value={r.source}
                    options={sourceOptions(s, r.source, t("inherit"), t)}
                    change={(value) =>
                      send("rule", { id: r.id, key: "source", value })
                    }
                  />
                </td>
                <td>
                  <Button
                    size="sm"
                    isIconOnly
                    variant="ghost"
                    className="row-action"
                    aria-label={t("details") + " · " + r.name}
                    onPress={() => setEditing(r.id)}
                  >
                    <Ellipsis size={17} />
                  </Button>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
        {!rows.length && (
          <p className="empty-note">{t(q ? "noResults" : "noApps")}</p>
        )}
      </div>
      <Modal
        isOpen={Boolean(active)}
        onOpenChange={(open) => {
          if (!open) setEditing(null);
        }}
      >
        <Modal.Backdrop>
          <Modal.Container>
            <Modal.Dialog className="glass sheet" aria-label={t("details")}>
              {active && (
                <>
                  <Modal.Header>
                    <div className="detail-title">
                      {s.icons[active.id] && (
                        <img alt="" src={s.icons[active.id]} />
                      )}
                      <div>
                        <Modal.Heading>{active.name}</Modal.Heading>
                        <small>{active.id}</small>
                      </div>
                    </div>
                    <Button
                      size="sm"
                      isIconOnly
                      variant="ghost"
                      aria-label={t("close")}
                      onPress={() => setEditing(null)}
                    >
                      <X size={16} />
                    </Button>
                  </Modal.Header>
                  <Modal.Body>
                    <div className="setting-line">
                      <strong>{t("source")}</strong>
                      <Choice
                        label={t("source")}
                        value={active.source}
                        options={sourceOptions(
                          s,
                          active.source,
                          t("inherit"),
                          t,
                        )}
                        change={(value) =>
                          send("rule", { id: active.id, key: "source", value })
                        }
                      />
                    </div>
                    <SettingSwitch
                      label={t("english")}
                      value={active.english}
                      onChange={(value) =>
                        send("rule", { id: active.id, key: "english", value })
                      }
                    />
                    {active.english && !s.trusted && <Access s={s} t={t} />}
                    <button
                      className="remove-rule"
                      onClick={() => {
                        send("rule", { id: active.id, key: "remove" });
                        setEditing(null);
                      }}
                    >
                      <Trash2 size={14} />
                      {t("remove")}
                    </button>
                  </Modal.Body>
                </>
              )}
            </Modal.Dialog>
          </Modal.Container>
        </Modal.Backdrop>
      </Modal>
    </section>
  );
}
export function Access({ s, t }: GroupProps) {
  return (
    <div className="access">
      <ShieldCheck size={18} />
      <div>
        <h3>{t("access")}</h3>
        <p>{t("accessHelp")}</p>
        {s.trusted ? (
          <small>{t("granted")}</small>
        ) : (
          <button className="text-button" onClick={() => send("permission")}>
            {t("openSettings")} ↗
          </button>
        )}
      </div>
    </div>
  );
}
export function Positions({ s, t }: GroupProps) {
  return (
    <section className="library-page" aria-labelledby="positions-title">
      <div className="page-heading">
        <h2 id="positions-title">
          {t("positionRules")} <small>{s.positions.length}</small>
        </h2>{" "}
        <Button
          size="sm"
          variant="secondary"
          className="capture-button"
          onPress={() => send("capture", { value: !s.capturing })}
        >
          {s.capturing ? <X size={15} /> : <MousePointer2 size={15} />}
          {t(s.capturing ? "cancel" : "capture")}
        </Button>
      </div>
      {s.positions.length === 0 && (
        <div className="empty-position">
          <Crosshair size={34} />
          <h3>{t("noPlaces")}</h3>
          <p>{t("fieldHelp")}</p>
        </div>
      )}
      <div className="position-list">
        {s.positions.map((p) => (
          <div className="position-entry" key={p.id}>
            <div className="position-name">
              <input
                aria-label={t("place")}
                key={p.name}
                defaultValue={p.name}
                maxLength={160}
                onKeyDown={(e) => {
                  if (e.key === "Enter") e.currentTarget.blur();
                }}
                onBlur={(e) => {
                  const value = e.currentTarget.value.trim();
                  if (value && value !== p.name)
                    send("position", { id: p.id, key: "name", value });
                  else e.currentTarget.value = p.name;
                }}
              />
              <small>{p.app}</small>
            </div>
            <Button
              size="sm"
              isIconOnly
              variant="ghost"
              aria-label={t("remove") + " " + p.name}
              onPress={() => send("position", { id: p.id, key: "remove" })}
            >
              <Trash2 size={14} />
            </Button>
            <Choice
              label={p.name + " · " + t("source")}
              value={p.source}
              options={sourceOptions(s, p.source, t("inherit"), t)}
              change={(value) =>
                send("position", { id: p.id, key: "source", value })
              }
            />
          </div>
        ))}
      </div>
      {s.capturing && (
        <p className="active-hint" role="status">
          {t("captureHelp")}
        </p>
      )}
      {s.notice === "ax-required" && !s.trusted && <Access s={s} t={t} />}
    </section>
  );
}
