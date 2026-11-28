import {
  AppWindow, BookOpen, Braces, CalendarDays, ChartNoAxesCombined, Clapperboard,
  Compass, FileText, Folder, Image, KeyRound, ListChecks, Mail, MessagesSquare,
  Monitor, Music2, NotebookPen, PenTool, Settings2, Sheet, SquareTerminal,
} from 'lucide-react';

export const sources = ['ABC', 'Pinyin', 'Kana', 'Hangul', 'Cyrillic'] as const;
export type Source = typeof sources[number];

const applications = [
  ['Text editor', FileText, 'blue'], ['Terminal', SquareTerminal, 'slate'],
  ['Code editor', Braces, 'violet'], ['Chat', MessagesSquare, 'green'],
  ['Notes', NotebookPen, 'amber'], ['Mail', Mail, 'blue'],
  ['Calendar', CalendarDays, 'rose'], ['Browser', Compass, 'teal'],
  ['Spreadsheet', Sheet, 'green'], ['Presentation', ChartNoAxesCombined, 'amber'],
  ['Document reader', BookOpen, 'violet'], ['Music', Music2, 'rose'],
  ['Photo viewer', Image, 'blue'], ['Design tool', PenTool, 'violet'],
  ['Video editor', Clapperboard, 'slate'], ['File manager', Folder, 'amber'],
  ['System settings', Settings2, 'slate'], ['Task tracker', ListChecks, 'teal'],
  ['Password manager', KeyRound, 'green'], ['Remote desktop', Monitor, 'blue'],
] as const;

export interface Rule {
  id: number;
  app: string;
  source: Source;
  enabled: boolean;
  matchTitle: boolean;
}

export function initialRules(): Rule[] {
  return applications.map(([app], id) => ({
    id, app, source: app === 'Chat' || app === 'Notes' ? 'Pinyin' : 'ABC',
    enabled: true, matchTitle: false,
  }));
}

export function applicationIcon(name: string) {
  const entry = applications.find(([app]) => app === name);
  return { Icon: entry?.[1] ?? AppWindow, tone: entry?.[2] ?? 'violet' };
}
