# Third-party components

KeyIsle's original source and icon artwork are licensed under GPL-3.0-only. Dependency code retains its original terms. Exact versions are recorded in Cargo.lock and ui/package-lock.json.

The macOS window and WebKit host use Tao, Wry and the objc2 family. The interface uses React, React Aria Components, the publicly distributed HeroUI React and styles packages, Tailwind CSS and Lucide. The app icon is drawn by macos/icon.swift.

Every packaged app includes the project license and ThirdPartyNotices.txt in Contents/Resources. The build collects dependency license and notice files from the locked macOS target graph and the installed frontend production packages. For objc2 crates distributed without standalone notices, the build includes the upstream MIT text. The client-only marker package uses the React project's MIT text.

[objc2 licensing](https://github.com/madsmtm/objc2/blob/master/LICENSE.md) · [React license](https://github.com/facebook/react/blob/main/LICENSE) · [HeroUI](https://github.com/heroui-inc/heroui) · [Lucide license](https://lucide.dev/license)
