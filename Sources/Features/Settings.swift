import SwiftUI
import ZenUI
import ZenSystem
import History

@MainActor
struct Settings: View {
    @ObservedObject var model: Model
    @ObservedObject var services: ZenServices
    var initial: ZenSection = .primary
    var applicationName: (String) -> String? = { id in
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.deletingPathExtension().lastPathComponent
    }
    @State var confirm = false

    var body: some View {
        ZenSettings(tabs: ZenTabs("Clipboard", "Privacy"), services: services, height: 532,
                    accessibilityHint: "Enable direct paste or use ⌘V after selecting a clip.",
                    initial: initial) { section in
            VStack(spacing: 0) {
                if !model.message.isEmpty {
                    Text(model.message).foregroundStyle(.orange).padding(.horizontal)
                }
                Form {
                    if section == .secondary { privacy } else { clipboard }
                }
            }
        } footer: {
            Label(model.capture ? "Recording locally" : "Recording off",
                  systemImage: model.capture ? "record.circle" : "pause.circle").foregroundStyle(.secondary)
        }
            .onChange(of: model.capture) { model.message = ""; model.start() }
            .onChange(of: model.shortcut) { model.refreshShortcut() }
            .onChange(of: [model.days, model.limit, model.size]) { model.commit() }
    }

    @ViewBuilder var clipboard: some View {
        Section {
            Toggle(isOn: $model.capture) { Label("Save clipboard history", systemImage: "clipboard") }
            Picker(selection: $model.shortcut) {
                Text("⇧⌘V").tag(0)
                Text("⌥⌘V").tag(1)
                Text("⌃⌥V").tag(2)
                Text("Menu bar only").tag(3)
            } label: { Label("Open history", systemImage: "keyboard") }
            if model.shortcutError { Text("Shortcut unavailable. Choose another.").foregroundStyle(.orange) }
            Picker(selection: $model.center) {
                Text("Near pointer").tag(false)
                Text("Screen center").tag(true)
            } label: { Label("Show panel", systemImage: "macwindow") }
        } header: { Text("Clipboard") } footer: {
            ZenHint("Copies stay on this Mac. Unmarked passwords can be saved. Exclude sensitive apps in Privacy before recording.")
        }
        Section {
            Picker(selection: $model.days) {
                ForEach([1, 7, 14, 30, 90], id: \.self) { Text($0 == 1 ? "1 day" : "\($0) days") }
            } label: { Label("Keep for", systemImage: "calendar") }
            Picker(selection: $model.limit) {
                ForEach([50, 100, 200, 500], id: \.self) { Text("\($0)") }
            } label: { Label("Recent items", systemImage: "clock") }
            Picker(selection: $model.size) {
                ForEach([20, 50, 100], id: \.self) { Text("\($0) MB") }
            } label: { Label("Content limit", systemImage: "internaldrive") }
        } header: { Text("History") } footer: {
            ZenHint("Pins count toward the size limit only. Reducing limits may delete history.")
        }
    }
    @ViewBuilder var privacy: some View {
        Section {
            ForEach(model.excludedIDs, id: \.self) { id in
                HStack {
                    Text(applicationName(id) ?? id).lineLimit(1)
                    Spacer()
                    Button { model.excluded = model.excludedIDs.filter { $0 != id }.joined(separator: ",") } label: {
                        Image(systemName: "minus.circle")
                    }.buttonStyle(.plain).accessibilityLabel("Remove " + id)
                }
            }
            Button("Add Application…", action: model.addExcluded)
        } header: { Text("Excluded apps") } footer: {
            ZenHint("New copies from these apps are skipped. Existing clips stay in history. Concealed and transient items are ignored.")
        }
        Section {
            Button("Clear All History…", role: .destructive) { confirm = true }
                .alert("Delete all clips including pins?", isPresented: $confirm) {
                    Button("Delete All", role: .destructive, action: model.clear)
                    Button("Cancel", role: .cancel) {}
                }
        }
    }
}
