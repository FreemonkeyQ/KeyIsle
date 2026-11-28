"""Collect notices from the locked dependencies installed for this build."""
import json
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
host = next(line.split()[1] for line in subprocess.check_output(["rustc", "-vV"], text=True).splitlines() if line.startswith("host:"))
metadata = json.loads(subprocess.check_output(["cargo", "metadata", "--locked", "--format-version", "1", "--filter-platform", host], cwd=root))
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

for package in metadata["packages"]:
    if not package["source"]:
        continue
    fallback = root / "docs/licenses/objc2-MIT.txt" if package["repository"] == "https://github.com/madsmtm/objc2" else None
    collect(package["name"], package["version"], package["license"], Path(package["manifest_path"]).parent, fallback)

packages = json.loads((root / "ui/package-lock.json").read_text())["packages"]
for path, package in packages.items():
    directory = root / "ui" / path
    if not path or package.get("dev") or not directory.is_dir():
        continue
    manifest = json.loads((directory / "package.json").read_text())
    fallback = root / "ui/node_modules/react/LICENSE" if manifest["name"] == "client-only" else None
    collect(manifest["name"], manifest["version"], manifest.get("license", ""), directory, fallback)
Path(sys.argv[1]).write_text("\n\n".join(sorted(sections)))
