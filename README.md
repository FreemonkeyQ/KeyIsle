# KeyIsle · 键屿

English · [简体中文](README.zh-CN.md)

KeyIsle remembers which keyboard input source you want in each Mac app or text field. For example, you can use ABC in Terminal and a Chinese input method in your messaging app. A menu bar item lets you pause switching while you work.

![Application rules in the English browser preview with sample apps](docs/images/workspace-en.png)

## Install

Choose the ZIP that matches your Mac in [Releases](https://github.com/FreemonkeyQ/KeyIsle/releases). Use **arm64** for Apple silicon or **x86_64** for Intel. Unzip it and move KeyIsle.app to Applications before enabling launch at login. Packages target macOS 14 and later. Preview builds use ad-hoc signing and have no Apple notarization ticket. You can also build locally.

To verify a download, place its matching SHA-256 file alongside the ZIP and run `shasum -a 256 -c <filename>.sha256`.

## Use KeyIsle

- **Apps** — Pick an installed input source for an app. Its detail menu also controls English punctuation. Set a fallback in General Settings for apps without their own rule.
- **Fields** — Start capture, hold Fn, and click a text field in another app. A matching field rule takes precedence over the app rule. Field matching relies on the accessibility information exposed by the other app.
- **Shortcuts** — Record a global keyboard shortcut for an input source. KeyIsle reports conflicts when macOS cannot register the combination.
- **Backup & sync** — Export a local `.AutoInputRules` file, save a manual iCloud backup or sync configured rules across Macs using the same iCloud Drive. A restore previews rule counts before replacing the rules on this Mac.

## Permissions and storage

Per-app switching works with macOS input source services. Field capture, English punctuation and positioning the floating indicator on the active window require Accessibility access. Secure input suppresses punctuation processing.

Settings and the local app list live in `~/Library/Application Support/KeyIsle/settings.json`. Automatic sync is opt-in. It stores configured rules, shortcuts and the fallback source under `iCloud Drive/KeyIsle/Sync-v1/`. Manual backups include the full app rule list. Sync merges records from different Macs and carries deletions forward.

## Build and test

Install Xcode Command Line Tools, stable Rust, Python 3 and Node.js 22.12+ with npm. In a checkout, run the following commands.

```sh
./macos/bundle.sh
open target/KeyIsle.app
./scripts/test.sh
```

The build installs locked UI dependencies and embeds the compiled interface into the executable. To preview the editor with sample data, run `npm ci --prefix ui` followed by `npm run dev --prefix ui`.

## Project layout

| Directory | Contents |
| --- | --- |
| `src/` | Rust window host, WebKit bridge and screenshot utilities |
| `macos/` | Input sources, field matching, AppKit toolbar, hotkeys, backups and iCloud |
| `ui/src/` | React and HeroUI editor, browser preview and translation catalogs |
| `tests/` | Native rule and multi-device sync regression tests with isolated fixtures |
| `scripts/` | Test, localization, notices and release packaging tools |
| `docs/` | Architecture notes, third-party license texts and release instructions |

The interface supports English, Simplified Chinese, Japanese, Korean, French, Spanish, German and Portuguese. A new installation follows the preferred system languages. An explicit language choice persists in General Settings.

[Contributing and translations](CONTRIBUTING.md) · [Security reports](SECURITY.md) · [Release guide](docs/releasing.md) · [GPL-3.0-only](LICENSE) · [Third-party notices](THIRD_PARTY.md)
