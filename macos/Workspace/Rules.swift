import AppKit
import SwiftUI

struct PageTitle: View {
  let title: String
  var body: some View {
    Text(title).font(.title.bold()).frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 10)
  }
}

struct ApplicationRulesView: View {
  @ObservedObject var model: WorkspaceModel
  @State private var search = ""
  @State private var selection: Rule.ID?
  @State private var sort = [KeyPathComparator(\Rule.name, comparator: .localizedStandard)]
  private var rows: [Rule] {
    model.apps.filter {
      search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
        || $0.id.localizedCaseInsensitiveContains(search)
    }.sorted(using: sort)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      PageTitle(title: model.text("appRules"))
      HStack {
        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
        TextField(model.text("search"), text: $search).textFieldStyle(.plain)
        if !search.isEmpty {
          Button {
            search = ""
          } label: {
            Image(systemName: "xmark.circle.fill")
          }
          .buttonStyle(.plain).accessibilityLabel(model.text("clear"))
        }
      }.padding(.horizontal, 9).frame(height: 28)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 7))
        .padding(.horizontal, 18).padding(.bottom, 12)
      Table(rows, selection: $selection, sortOrder: $sort) {
        TableColumn(model.text("app"), value: \.name) { rule in
          HStack(spacing: 8) {
            Image(nsImage: model.appIcon(rule.id)).resizable().frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 2) {
              Text(rule.name).fontWeight(.medium)
              Text(rule.id).font(.caption).foregroundStyle(.secondary)
            }.lineLimit(1).help(rule.id)
          }.padding(.vertical, 4)
        }.width(min: 100, ideal: 230)
        TableColumn(model.text("source")) { rule in
          SourcePicker(
            model: model, selected: rule.source, inherit: "inherit",
            label: model.text("source") + " · " + rule.name
          ) {
            model.edit("rule", rule.id, "source", $0)
          }.controlSize(.small)
        }.width(min: 96, ideal: 160)
        TableColumn(model.text("english")) { rule in
          Toggle(
            model.text("english") + " · " + rule.name,
            isOn: Binding(
              get: { rule.english },
              set: {
                model.edit("rule", rule.id, "english", $0)
              })
          ).toggleStyle(.checkbox).labelsHidden()
        }.width(min: 80, ideal: 125)
      }.overlay {
        if rows.isEmpty {
          ContentUnavailableView(
            model.text(search.isEmpty ? "noApps" : "noResults"), systemImage: "macwindow"
          )
          .allowsHitTesting(false)
        }
      }
      Divider()
      HStack {
        Button {
          model.send("pick")
        } label: {
          Label(model.text("add"), systemImage: "plus")
        }
        Button {
          if let selection { model.edit("rule", selection, "remove") }
        } label: {
          Label(model.text("remove"), systemImage: "minus")
        }
        .disabled(!rows.contains { $0.id == selection })
        Spacer()
        Text(rows.count.formatted()).monospacedDigit().foregroundStyle(.secondary)
      }.controlSize(.small).padding(.horizontal, 18).padding(.vertical, 9)
    }
  }
}

struct FieldsView: View {
  @ObservedObject var model: WorkspaceModel
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      PageTitle(title: model.text("positionRules"))
      HStack {
        Text(model.text("fieldHelp")).font(.callout).foregroundStyle(.secondary)
        Spacer()
        Button(model.text(model.flag("capturing") ? "cancel" : "capture")) {
          model.command(["op": "capture", "value": !model.flag("capturing")])
        }
      }.padding(.horizontal, 20).padding(.bottom, 12)
      if !model.flag("trusted") {
        AccessRow(model: model).padding(.horizontal, 20).padding(.bottom, 10)
      }
      Divider()
      if model.fields.isEmpty {
        ContentUnavailableView(model.text("noPlaces"), systemImage: "text.cursor")
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        List(model.fields) { field in FieldRow(model: model, field: field) }
      }
    }
  }
}

private struct FieldRow: View {
  @ObservedObject var model: WorkspaceModel
  let field: Rule
  @State private var draft = ""
  @FocusState private var editing: Bool
  private func commit() {
    let name = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    if !name.isEmpty && name != field.name {
      model.edit("position", field.id, "name", name)
    } else {
      draft = field.name
    }
  }
  var body: some View {
    HStack {
      VStack(alignment: .leading) {
        TextField(model.text("place"), text: $draft).focused($editing)
          .onSubmit { editing = false }.textFieldStyle(.roundedBorder)
          .onChange(of: editing) { _, focused in if !focused { commit() } }
        Text(field.app).font(.caption).foregroundStyle(.secondary)
      }
      SourcePicker(
        model: model, selected: field.source, inherit: "inherit", label: model.text("source")
      ) {
        model.edit("position", field.id, "source", $0)
      }.frame(maxWidth: 200)
      Button {
        model.edit("position", field.id, "remove")
      } label: {
        Image(systemName: "minus.circle")
      }
      .buttonStyle(.borderless).accessibilityLabel(model.text("remove"))
    }.padding(.vertical, 4)
      .onChange(of: field.name, initial: true) { _, value in if !editing { draft = value } }
  }
}

struct ShortcutsView: View {
  @ObservedObject var model: WorkspaceModel
  @State private var recording: String?
  @State private var monitor: Any?
  @State private var invalidKey = false

  private func stop() {
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
    recording = nil
    invalidKey = false
  }
  private func record(_ source: String) {
    stop()
    guard let window = NSApp.keyWindow else { return }
    recording = source
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak window] event in
      guard let window, event.window == window else { return event }
      if event.keyCode == 53 {
        stop()
        return nil
      }
      guard let key = SIKeyName(event.keyCode) else {
        invalidKey = true
        return nil
      }
      let symbols: [(NSEvent.ModifierFlags, String)] = [
        (.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘"),
      ]
      let mods = symbols.filter { event.modifierFlags.contains($0.0) }.map(\.1).joined()
      guard !mods.isEmpty || (key.hasPrefix("F") && Int(key.dropFirst()) != nil) else {
        invalidKey = true
        return nil
      }
      stop()
      model.command([
        "op": "shortcut", "id": source,
        "value": ["modifierFlagsString": mods, "keyCodeString": key],
      ])
      return nil
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      PageTitle(title: model.text("shortcutsTitle"))
      Form {
        ForEach(model.sources) { source in
          LabeledContent(source.name) {
            let key = model.keys[source.id]
            let active = recording == source.id
            if (model.state["conflicts"] as? [String])?.contains(source.id) == true {
              Image(systemName: "exclamationmark.triangle").help(model.text("conflict"))
            }
            Button(
              active
                ? model.text(invalidKey ? "modifier" : "recording")
                : key.map {
                  ($0["modifierFlagsString"] ?? "") + ($0["keyCodeString"] ?? "").uppercased()
                } ?? model.text("record")
            ) {
              if active { stop() } else { record(source.id) }
            }
            if key != nil {
              Button {
                stop()
                model.command(["op": "shortcut", "id": source.id, "value": NSNull()])
              } label: {
                Image(systemName: "xmark.circle")
              }
              .buttonStyle(.borderless).accessibilityLabel(model.text("clear"))
            }
          }
        }
      }.formStyle(.grouped)
    }.onDisappear { stop() }
      .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) {
        _ in stop()
      }
      .onChange(of: model.sources.map(\.id)) { _, ids in
        if let recording, !ids.contains(recording) { stop() }
      }
  }
}
