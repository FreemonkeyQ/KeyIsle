# KeyIsle · 键屿

English · [简体中文](README.zh-CN.md)

KeyIsle remembers which keyboard input source you want in each Mac app or text field. For example, you can use ABC in Terminal and a Chinese input method in your messaging app. The service can start in the background and creates the rule editor when you first open it.

![Application rules in the native Mac editor with sample apps](docs/images/workspace-en.png)

## Install

Choose the ZIP that matches your Mac in [Releases](https://github.com/FreemonkeyQ/KeyIsle/releases). Use **arm64** for Apple silicon or **x86_64** for Intel. Unzip it and move KeyIsle.app to Applications before enabling launch at login. Packages target macOS 14 and later. Preview builds use ad-hoc signing and have no Apple notarization ticket. You can also build locally.

To verify a download, place its matching SHA-256 file alongside the ZIP and run `shasum -a 256 -c <filename>.sha256`.

## Menu bar

![KeyIsle menu bar icon](docs/images/menu-bar-preview.png)

Click the island-shaped keycap to show the editor. Click again while the editor is in front to hide it. Right-click or Control-click for window controls, the automatic switching toggle and Quit. Closing the window with **⌘W** keeps keyboard shortcuts and switching active. Reopen it from the menu bar or Dock. **⌘,** opens General Settings.

## Use KeyIsle

- **Apps** — Search or sort the table by application name. Choose an input source or enable English punctuation directly in its row. Set a fallback in General Settings for apps without their own rule.
- **Fields** — Start capture, hold Fn, and click a text field in another app. A matching field rule takes precedence over the app rule. Field matching relies on the accessibility information exposed by the other app.
- **Shortcuts** — Record a global keyboard shortcut for an input source. KeyIsle reports conflicts when macOS cannot register the combination.
- **Backup & sync** — Export a local `.AutoInputRules` file, save a manual iCloud backup or sync configured rules across Macs using the same iCloud Drive. A restore previews rule counts before replacing the rules on this Mac.

## Permissions and storage

Per-app switching works with macOS input source services. Field capture, English punctuation and positioning the floating indicator on the active window require Accessibility access. Secure input suppresses punctuation processing.

Settings and the local app list live in `~/Library/Application Support/KeyIsle/settings.json`. Automatic sync is opt-in. It stores configured rules, shortcuts and the fallback source under `iCloud Drive/KeyIsle/Sync-v1/`. Manual backups include the full app rule list. Sync merges records from different Macs and carries deletions forward.

## Build and test

Install the macOS developer tools with a macOS 14.4 or later SDK, Swift 5.9 or newer and Python 3. In a checkout, run the following commands.

```sh
./macos/bundle.sh
open target/KeyIsle.app
./scripts/test.sh
```

The native editor is built from SwiftUI and AppKit. To run the separate, earlier browser prototype with sample data, use `npm ci --prefix ui` followed by `npm run dev --prefix ui`.

## Project layout

| Directory | Contents |
| --- | --- |
| `macos/` | AppKit lifecycle, menu bar, SwiftUI workspace, input sources, field matching, hotkeys and iCloud |
| `ui/src/` | Standalone browser prototype and shared translation catalogs |
| `tests/` | Native rule and multi-device sync regression tests with isolated fixtures |
| `scripts/` | Test, localization, notices and release packaging tools |
| `docs/` | Architecture notes, third-party license texts and release instructions |

The interface supports English, Simplified Chinese, Japanese, Korean, French, Spanish, German and Portuguese. A new installation follows the preferred system languages. An explicit language choice persists in General Settings.

[Contributing and translations](CONTRIBUTING.md) · [Security reports](SECURITY.md) · [Release guide](docs/releasing.md) · [GPL-3.0-only](LICENSE) · [Third-party notices](THIRD_PARTY.md)
