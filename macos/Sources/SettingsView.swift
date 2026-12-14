import SwiftUI

struct SettingsView: View {
    @State var draft: Settings
    @State var port: String
    @State var grace: String
    let running: Bool
    let error: String?
    let save: (Settings) -> Void
    let cancel: () -> Void
    @State private var validation: String?
    private let addresses = localAddresses()

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    ScrollView {
                        VStack(spacing: 8) {
                            if draft.folders.isEmpty {
                                Text("No shared folders").foregroundStyle(.secondary).padding()
                            }
                            ForEach(draft.folders, id: \.self) { path in
                                HStack(spacing: 10) {
                                    Image(systemName: "folder.fill").font(.title2).foregroundStyle(.cyan)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(URL(fileURLWithPath: path).lastPathComponent).fontWeight(.medium)
                                        Text((path as NSString).abbreviatingWithTildeInPath)
                                            .font(.caption).foregroundStyle(.secondary).truncationMode(.middle)
                                    }
                                    .lineLimit(1).help(path)
                                    Spacer()
                                    Button { draft.folders.removeAll { $0 == path } } label: {
                                        Image(systemName: "minus.circle")
                                    }.buttonStyle(.borderless).help("Remove \(path)").accessibilityLabel("Remove \(path)")
                                }.padding(.vertical, 2)
                            }
                        }.padding(.trailing, 6)
                    }.frame(height: min(134, max(42, CGFloat(draft.folders.count) * 46)))
                    Button("Add Folder…", action: choose)
                } header: {
                    Text("Shared folders")
                } footer: {
                    Text(draft.folders.count == 1
                        ? "Players will see the contents of this folder at the server address."
                        : "Each folder appears by name at the server address.")
                }
                Section {
                    Picker("Listen on", selection: $draft.address) {
                        if !addresses.contains(draft.address) {
                            Text("\(draft.address) (unavailable)").tag(draft.address)
                        }
                        ForEach(addresses, id: \.self) { ip in
                            Text(ip == "127.0.0.1" ? "This Mac only" : ip).tag(ip)
                        }
                    }
                    LabeledContent("Port") {
                        TextField("Port", text: $port).labelsHidden().multilineTextAlignment(.trailing)
                            .frame(width: 80).textFieldStyle(.roundedBorder)
                    }
                } header: {
                    Text("Network")
                } footer: {
                    Text("Anyone who can reach this address can read the shared files. Only share on a trusted network.")
                }
                Section {
                    Toggle("Prevent sleep while playing", isOn: $draft.preventSleep).toggleStyle(.switch)
                    LabeledContent("Grace period") {
                        HStack(spacing: 6) {
                            TextField("Minutes", text: $grace).labelsHidden().multilineTextAlignment(.trailing)
                                .frame(width: 52).textFieldStyle(.roundedBorder)
                            Text(Int(grace) == 1 ? "minute" : "minutes")
                            Stepper("Minutes", value: Binding(
                                get: { Int(grace) ?? draft.graceMinutes },
                                set: { grace = String($0) }
                            ), in: Settings.allowedGrace).labelsHidden()
                        }
                    }.disabled(!draft.preventSleep)
                } footer: {
                    Text("Keep the Mac awake for 1–120 minutes after the last video transfer. The display can turn off.")
                }
            }.formStyle(.grouped)
            Divider()
            HStack {
                if let message = validation ?? error {
                    Text(message).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button(running ? "Save" : "Save & Start") {
                    draft.port = UInt16(port) ?? 0
                    if draft.preventSleep { draft.graceMinutes = Int(grace) ?? 0 }
                    else if !Settings.allowedGrace.contains(draft.graceMinutes) { draft.graceMinutes = 10 }
                    validation = draft.problem
                    if validation == nil { save(draft) }
                }.keyboardShortcut(.defaultAction)
            }.padding(16)
        }.frame(width: 490, height: 616)

    }

    private func choose() {
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.allowsMultipleSelection = true
        picker.prompt = "Share"
        guard picker.runModal() == .OK else { return }
        for url in picker.urls where !draft.folders.contains(url.path) {
            draft.folders.append(url.path)
        }
    }
}
