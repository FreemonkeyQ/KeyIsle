import AppKit
import SwiftUI

struct Rule: Identifiable, Equatable {
  let id, name, source, app: String
  let english: Bool

  init(_ fields: [String: Any]) {
    id = fields["id"] as? String ?? ""
    name = fields["name"] as? String ?? id
    source = fields["source"] as? String ?? ""
    app = fields["app"] as? String ?? ""
    english = fields["english"] as? Bool ?? false
  }
}

enum Page: String, CaseIterable {
  case apps = "appTab"
  case fields = "fieldTab"
  case keys = "keyTab"
  case general, storage
  var symbol: String {
    switch self {
    case .apps: return "macwindow.on.rectangle"
    case .fields: return "text.cursor"
    case .keys: return "command"
    case .general: return "gearshape"
    case .storage: return "icloud"
    }
  }
}

@MainActor final class WorkspaceModel: ObservableObject {
  @Published var page = Page.apps
  @Published private(set) var state: [String: Any] = [:]
  private(set) var apps: [Rule] = [], fields: [Rule] = [], sources: [Rule] = []
  private(set) var settings: [String: Any] = [:], strings: [String: String] = [:]
  private(set) var keys: [String: [String: String]] = [:]
  let command: ([String: Any]) -> Void
  let icons = NSCache<NSString, NSImage>()

  init(command: @escaping ([String: Any]) -> Void) { self.command = command }
  func update(_ value: [String: Any]) {
    apps = (value["apps"] as? [[String: Any]] ?? []).map(Rule.init)
    fields = (value["positions"] as? [[String: Any]] ?? []).map(Rule.init)
    sources = (value["sources"] as? [[String: Any]] ?? []).map(Rule.init)
    keys = value["keys"] as? [String: [String: String]] ?? [:]
    settings = value["settings"] as? [String: Any] ?? [:]
    strings = value["strings"] as? [String: String] ?? [:]
    state = value
  }
  func text(_ key: String) -> String { strings[key] ?? key }
  func flag(_ key: String) -> Bool { state[key] as? Bool ?? false }
  func send(_ op: String) { command(["op": op]) }
  func setting(_ key: String, _ value: Any) {
    command(["op": "setting", "key": key, "value": value])
  }
  func toggle(_ key: String) -> Binding<Bool> {
    Binding(
      get: { (key == "login" ? self.state[key] : self.settings[key]) as? Bool ?? false },
      set: { self.setting(key, $0) })
  }
  func choice(_ key: String) -> Binding<String> {
    Binding(get: { self.settings[key] as? String ?? "" }, set: { self.setting(key, $0) })
  }
  func edit(_ op: String, _ id: String, _ key: String, _ value: Any = "") {
    command(["op": op, "id": id, "key": key, "value": value])
  }
  func appIcon(_ id: String) -> NSImage {
    if let image = icons.object(forKey: id as NSString) { return image }
    let image =
      NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map {
        NSWorkspace.shared.icon(forFile: $0.path)
      } ?? NSImage(systemSymbolName: "app", accessibilityDescription: nil)!
    icons.setObject(image, forKey: id as NSString)
    return image
  }
}

@objc(KIWorkspace) @MainActor final class WorkspaceController: NSObject {
  private let model: WorkspaceModel
  @objc let view: NSView
  @objc(initWithCommand:) init(command: @escaping ([String: Any]) -> Void) {
    let model = WorkspaceModel(command: command)
    self.model = model
    self.view = NSHostingView(rootView: WorkspaceView(model: model))
    super.init()
  }
  @objc(update:) func update(_ state: [String: Any]) { model.update(state) }
  @objc func openSettings() { model.page = .general }
}

struct WorkspaceView: View {
  @ObservedObject var model: WorkspaceModel
  @State private var dismissed = ""
  private let notices = [
    "shortcut-conflict": "conflict", "need-modifier": "modifier", "ax-required": "accessHelp",
    "punctuation-permission": "accessHelp", "position-unavailable": "noHit",
    "invalid-file": "invalidFile",
    "source-unavailable": "unavailable", "cloud-unavailable": "cloudOff", "exported": "done",
    "imported": "done", "uploaded": "backupWritten",
  ]

  var body: some View {
    GeometryReader { bounds in
      HStack(spacing: 0) {
        if bounds.size.width >= 720 {
          List(selection: $model.page) {
            Section(model.text("rules")) { links([.apps, .fields, .keys]) }
            Section { links([.general, .storage]) }
          }
          .listStyle(.sidebar).frame(width: 176)
          Divider()
        }
        VStack(alignment: .leading, spacing: 0) {
          if bounds.size.width < 720 {
            Picker("", selection: $model.page) { links(Page.allCases) }
              .labelsHidden().accessibilityLabel(model.text("management")).padding(12)
          }
          Group {
            switch model.page {
            case .apps: ApplicationRulesView(model: model)
            case .fields: FieldsView(model: model)
            case .keys: ShortcutsView(model: model)
            case .general: GeneralSettingsView(model: model)
            case .storage: BackupView(model: model)
            }
          }.frame(maxWidth: .infinity, maxHeight: .infinity)
          if let notice = model.state["notice"] as? String, !notice.isEmpty, dismissed != notice {
            HStack {
              Text(model.text(notices[notice] ?? notice)).font(.callout)
              Spacer()
              Button {
                dismissed = notice
              } label: {
                Image(systemName: "xmark")
              }
              .buttonStyle(.borderless).accessibilityLabel(model.text("close"))
            }.padding(10)
          }
          Divider()
          footer
        }.background(.regularMaterial)
      }
    }
    .environment(\.locale, Locale(identifier: model.settings["lang"] as? String ?? "en"))
    .onChange(of: model.state["notice"] as? String) { _, notice in
      if notice?.isEmpty != false { dismissed = "" }
    }
    .onChange(of: model.page) { old, _ in
      if old == .fields && model.flag("capturing") {
        model.command(["op": "capture", "value": false])
      }
    }
  }
  @ViewBuilder private func links(_ pages: [Page]) -> some View {
    ForEach(pages, id: \.self) { page in
      Label(model.text(page.rawValue), systemImage: page.symbol).tag(page)
    }
  }
  private var footer: some View {
    HStack(spacing: 10) {
      Toggle(model.text("auto"), isOn: model.toggle("enabled")).toggleStyle(.switch)
      Text(model.text(model.settings["enabled"] as? Bool == true ? "running" : "paused"))
        .foregroundStyle(.secondary)
      Spacer()
      let current = model.state["current"] as? String ?? ""
      Text(model.sources.first { $0.id == current }?.name ?? current)
        .help(model.text("current"))
      Divider().frame(height: 12)
      Text(model.text("count") + " " + String(model.state["count"] as? Int ?? 0)).foregroundStyle(
        .secondary)
    }.controlSize(.small).font(.caption).lineLimit(1).padding(.horizontal, 18).frame(height: 38)
  }
}

struct SourcePicker: View {
  @ObservedObject var model: WorkspaceModel
  let selected: String, inherit: String, label: String
  let change: (String) -> Void
  var body: some View {
    Picker(label, selection: Binding(get: { selected }, set: change)) {
      Text(model.text(inherit)).tag("")
      Divider()
      ForEach(model.sources) { Text($0.name).tag($0.id) }
      if !selected.isEmpty && !model.sources.contains(where: { $0.id == selected }) {
        Text(selected + " · " + model.text("unavailable")).tag(selected)
      }
    }.pickerStyle(.menu).labelsHidden()
  }
}
