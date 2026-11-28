"""Collect notices from the locked dependencies installed for this build."""
import json
from pathlib import Path
import sys

root = Path(__file__).resolve().parents[1]
sections = []

def collect(name, version, license_name, directory, fallback=None):
    files = [p for p in sorted(directory.iterdir()) if p.is_file() and
             p.name.lower().startswith(("license", "licence", "copying", "notice", "copyright"))]
    if not files and fallback:
        files = [fallback]
    if not files:
        sys.exit(f"Missing license text for {name} {version}")
    body = "\n".join(p.read_text(errors="replace") for p in files)
    sections.append(f"{name} {version} ({license_name})\n\n{body}")

packages = json.loads((root / "ui/package-lock.json").read_text())["packages"]
for path, package in packages.items():
    directory = root / "ui" / path
    if not path or package.get("dev") or not directory.is_dir():
        continue
    manifest = json.loads((directory / "package.json").read_text())
    fallback = root / "ui/node_modules/react/LICENSE" if manifest["name"] == "client-only" else None
    collect(manifest["name"], manifest["version"], manifest.get("license", ""), directory, fallback)
Path(sys.argv[1]).write_text("\n\n".join(sorted(sections)))
