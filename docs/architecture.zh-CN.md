# 运行机制

## 菜单栏与窗口

键屿是长期运行的 macOS 输入服务，编辑规则时才需要主窗口。AppKit 的 `NSStatusItem` 负责菜单栏，`NSApplicationDelegate` 处理登录后台启动、Dock 重开和退出。启动参数为 `--background` 时，首次打开编辑器之前不创建 `NSWindow` 或 `WKWebView`。隐藏窗口后保留编辑位置，并暂停向界面推送后台状态。再次显示时刷新数据。

菜单栏标记由 `MenuBar.m` 用矢量路径绘制。两个错位的键帽表示输入法切换，前方键帽中的岛形留白呼应应用图标。系统根据菜单栏背景及选中状态着色。左键直接显示或隐藏窗口，右键和 Control 点按打开上下文菜单。工具栏、窗口红绿灯、应用菜单、文件面板和导入确认由 AppKit 提供。

规则编辑表单使用系统 WebKit 加载包内 HeroUI 界面。输入源与辅助功能 API 由现有 Objective-C 引擎调用，WebKit 仅接收本地界面主框架的消息。保留编辑器避免重新实现八种语言的表单和快捷键录制。SwiftUI 的场景模型也能组织设置窗口，当前单窗口应用直接使用 AppKit 即可实现按钮级别的菜单栏交互，并与已有输入引擎共享同一事件循环。

设计参考见 [Apple 的 macOS 菜单设计](https://developer.apple.com/documentation/SwiftUI/Building-and-customizing-the-menu-bar-with-SwiftUI) 和 [Input Sources 的辅助点击交互](https://github.com/j-f1/input-sources)。

## 切换输入源

KeyIsle 通过 NSWorkspace 监听前台应用变化，并通过 Text Input Source Services 列出和选择系统输入源。开启自动切换后，依次检查匹配的输入位置、应用输入法和默认输入法。默认设置为“保持当前输入法”时，未匹配的应用沿用系统当前选择。输入源已经符合规则时跳过切换与计数。

辅助功能访问使用角色、控件标识和父子关系识别输入位置。目标应用的控件树发生变化时，有些位置需要重新采集。英文标点开关在匹配的前台应用中启用标点处理。安全输入期间跳过处理。

## 持久化与系统入口

设置以 JSON 原子写入用户的 Application Support 目录。菜单栏、浮窗和登录启动由 macOS 原生层维护。快捷键通过 Carbon 注册，在主开关暂停时注销。截图模式只读取应用状态。

## 同步与恢复

自动同步将配置快照与本机记录比较，为改动和删除分配递增版本。后台通过 NSFileCoordinator 读写独立的设备文件，下载尚未在本地的文件，合并远端版本后刷新当前规则。断网期间保留本地修改，开启同步的设备定期重试。只有系统确认文件上传后，界面才显示确认状态。手动恢复会先显示导入预览，再替换本机规则。
