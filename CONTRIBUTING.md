# Contributing to KeyIsle

Issues and pull requests in English or Chinese are welcome. For a bug report, include the macOS version, chip architecture, KeyIsle version, input method and a minimal sequence that reproduces the problem. Use fictitious app or field rules when sharing examples.

## Development

Build with `./macos/bundle.sh` on macOS. Run `./scripts/test.sh` after installing frontend dependencies with `npm ci --prefix ui`. The default tests use temporary directories. The optional `./scripts/test.sh --live-icloud` writes dummy rules in a new temporary folder on your own iCloud Drive and removes it after testing.

Keep compatibility with saved settings, existing rule archives and synchronized deletion records. For changes to switching, describe the before-and-after behavior when the app is running and paused. For layout changes, include light and dark screenshots with sample data.

## Translations

Each JSON file under `ui/src/locales/` contains one language. Start with `en.json`, preserve the keys and translate the displayed values. `python3 scripts/locales.py` checks that every catalog has matching keys and contains nonempty text. AppKit menus and the import confirmation use entries from the same catalog. Test a translation by selecting it in General Settings and opening Backup & Sync.

For a new language, register the catalog and its native display name in `strings.ts`, extend the `Lang` type, and add the matching localization to the app bundle in `macos/bundle.sh`.

KeyIsle contributions are distributed under GPL-3.0-only. Include the original license and attribution when adding third-party code or assets.

## 参与贡献

欢迎用中文提交 Issue 或 PR。请注明 macOS 版本、芯片、键屿版本及复现步骤。涉及同步、快捷键或界面截图时请使用示例规则。修改翻译后可运行 `python3 scripts/locales.py` 检查完整性，并在通用设置中切换语言实测。
