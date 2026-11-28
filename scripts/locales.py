"""Check the UI catalogs and compile the subset used by AppKit."""
import json
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
catalogs = {p.stem: json.loads(p.read_text()) for p in sorted((root / "ui/src/locales").glob("*.json"))}
native_keys = ("editMenu", "cut", "copy", "paste", "selectAll", "menuOpen", "menuHide", "general", "close", "menuQuit", "auto", "import", "cancel", "appTab", "fieldTab", "keyTab", "replaceRules")
rows = []
for language, messages in catalogs.items():
    if messages.keys() != catalogs["en"].keys() or not all(isinstance(v, str) and v.strip() for v in messages.values()):
        sys.exit(f"Incomplete language catalog: {language}")
    pairs = [f'@"{key}": @{json.dumps(messages[key], ensure_ascii=False)}' for key in native_keys]
    rows.append(f'@"{language}": @{{' + ", ".join(pairs) + "}")
if len(sys.argv) == 2:
    Path(sys.argv[1]).write_text("@{" + ",\n".join(rows) + "}\n")
print(f"Checked {len(catalogs)} catalogs with {len(catalogs['en'])} messages each")
