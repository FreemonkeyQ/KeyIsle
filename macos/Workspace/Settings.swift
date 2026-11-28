import SwiftUI

struct AccessRow: View {
  @ObservedObject var model: WorkspaceModel
  var body: some View {
    LabeledContent(model.text("access")) {
      if model.flag("trusted") {
        Label(model.text("granted"), systemImage: "checkmark.circle")
      } else {
        Button(model.text("openSettings")) { model.send("permission") }
      }
    }
  }
}

struct GeneralSettingsView: View {
  @ObservedObject var model: WorkspaceModel
  private let languages = [
    ("en", "English"), ("zh", "简体中文"), ("de", "Deutsch"), ("es", "Español"),
    ("fr", "Français"), ("ja", "日本語"), ("ko", "한국어"), ("pt", "Português"),
  ]
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      PageTitle(title: model.text("general"))
      Form {
        Section {
          LabeledContent(model.text("fallback")) {
            SourcePicker(
              model: model, selected: model.settings["fallback"] as? String ?? "",
              inherit: "keep", label: model.text("fallback")
            ) { model.setting("fallback", $0) }
          }
        } footer: {
          Text(model.text("fallbackHelp"))
        }
        Section(model.text("startup")) {
          Toggle(model.text("login"), isOn: model.toggle("login"))
          Toggle(model.text("hideMenu"), isOn: model.toggle("hideMenu"))
          Toggle(model.text("floating"), isOn: model.toggle("floating"))
          Picker(model.text("anchor"), selection: model.choice("anchor")) {
            Text(model.text("free")).tag("free")
            Text(model.text("corner")).tag("corner")
          }.disabled(model.settings["floating"] as? Bool != true)
          Picker(model.text("style"), selection: model.choice("style")) {
            Text(model.text("glass")).tag("glass")
            Text(model.text("blur")).tag("blur")
          }
          Picker(model.text("lang"), selection: model.choice("lang")) {
            ForEach(languages, id: \.0) { Text($0.1).tag($0.0) }
          }
        }
        Section {
          AccessRow(model: model)
        } footer: {
          Text(model.text("accessHelp"))
        }
      }.formStyle(.grouped)
    }
  }
}

struct BackupView: View {
  @ObservedObject var model: WorkspaceModel
  private let statuses = [
    "idle": "waiting", "pending": "pending", "syncing": "syncing", "downloading": "fetching",
    "synced": "synced", "offline": "cloudOff",
  ]
  private var available: Bool { model.flag("cloudAvailable") }
  private var synced: Bool { model.flag("hasSyncedRules") }
  private var archive: Bool { model.flag("hasCloudArchive") }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      PageTitle(title: model.text("storage"))
      Form {
        Section {
          Toggle(model.text("autoSync"), isOn: model.toggle("autoSync"))
          if model.settings["autoSync"] as? Bool == true {
            let status = model.state["syncStatus"] as? String ?? "idle"
            LabeledContent(model.text(statuses[status] ?? "waiting")) {
              Button(model.text("syncNow")) { model.send("syncNow") }.disabled(
                !available || status == "syncing")
            }
          }
          ViewThatFits(in: .horizontal) {
            HStack { cloudButtons }
            VStack(alignment: .leading) { cloudButtons }
          }
          if available, let seconds = model.state["cloudDate"] as? Double, seconds > 0 {
            LabeledContent(model.text("date")) {
              Text(Date(timeIntervalSince1970: seconds), format: .dateTime)
            }
          } else {
            Text(
              model.text(
                !available
                  ? "cloudOff"
                  : synced ? "syncedAvailable" : archive ? "restoreArchive" : "noBackup")
            )
            .foregroundStyle(.secondary)
          }
        } header: {
          Label(model.text("cloud"), systemImage: "icloud")
        } footer: {
          Text(model.text("syncHelp"))
        }
        Section {
          HStack {
            Button(model.text("import")) { model.send("import") }
            Button(model.text("export")) { model.send("export") }
          }
        } header: {
          Label(model.text("files"), systemImage: "externaldrive")
        } footer: {
          Text(model.text("filesHelp"))
        }
      }.formStyle(.grouped)
    }.onAppear { model.send("refreshCloud") }
      .onReceive(Timer.publish(every: 5, on: .main, in: .common).autoconnect()) { _ in
        model.send("refreshCloud")
      }
  }
  @ViewBuilder private var cloudButtons: some View {
    Button(model.text("upload")) { model.send("upload") }.disabled(!available)
    Button(model.text(synced && archive ? "restoreSynced" : "download")) {
      model.send(synced ? "restoreSync" : "download")
    }
    .disabled(!available || model.flag("readingSyncedRules") || !(synced || archive))
    if synced && archive {
      Button(model.text("restoreArchive")) { model.send("download") }.disabled(
        !available || model.flag("readingSyncedRules"))
    }
  }
}
