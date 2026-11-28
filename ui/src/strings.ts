import type { Lang } from "./desktop-state";
import zh from "./locales/zh.json";
import en from "./locales/en.json";
import ja from "./locales/ja.json";
import ko from "./locales/ko.json";
import fr from "./locales/fr.json";
import es from "./locales/es.json";
import de from "./locales/de.json";
import pt from "./locales/pt.json";

export const languages: Record<Lang, string> = {
  zh: "简体中文", en: "English", ja: "日本語", ko: "한국어",
  fr: "Français", es: "Español", de: "Deutsch", pt: "Português",
};
export type Message = keyof typeof en;
const messages: Record<Lang, Record<Message, string>> = { zh, en, ja, ko, fr, es, de, pt };
export const translator = (lang: Lang) => (key: Message) => (messages[lang] ?? en)[key];
