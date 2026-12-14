import SwiftUI

/// Lists every command a scan may run and every host it may contact, for the
/// sources that are switched on. Nothing here runs a command or a request.
@MainActor
struct PrivacyView: View {
    @ObservedObject private var settings = UserSettings.shared
    @State private var customSources: [CustomSource] = []

    private var enabledKinds: [SourceKind] {
        SourceKind.allCases.filter { kind in
            // Casks share the Homebrew scan, so list Homebrew once.
            kind != .homebrewCask && kind != .custom
                && (settings.isEnabled(kind) || (kind == .homebrewFormula && settings.isEnabled(.homebrewCask)))
        }
    }

    var body: some View {
        List {
            Section {
                Text("Scans run only the commands below and contact only the hosts below. Nothing is sent to an Update Scout server; there isn't one.")
                    .foregroundStyle(.secondary)
                ContactLines(commands: [PrivacyInventory.loginPath], hosts: [], note: nil)
            } header: {
                Text("Every launch")
            }

            ForEach(enabledKinds) { kind in
                Section(kind == .homebrewFormula ? "Homebrew" : kind.title) {
                    let contacts = PrivacyInventory.contacts(for: kind)
                    ContactLines(commands: contacts.commands, hosts: contacts.hosts, note: contacts.note)
                }
            }

            if settings.isEnabled(.custom) && !customSources.isEmpty {
                ForEach(customSources, id: \.id) { source in
                    Section("\(source.title) (sources.json)") {
                        let contacts = PrivacyInventory.contacts(for: source)
                        ContactLines(commands: contacts.commands, hosts: contacts.hosts, note: nil)
                    }
                }
            }

            Section("Only when you ask") {
                Text("Check All Apps sends app names and installed versions to the lookup service you chose in Settings, after you confirm.")
                Text("Search Web opens a search in your browser with the app name only.")
                Text("Update and Update All run the shown command after you confirm it.")
            }
            .foregroundStyle(.secondary)
        }
        .task {
            customSources = await Shell.offPool { PrivacyInventory.loadCustomSources() }
        }
    }
}

private struct ContactLines: View {
    let commands: [String]
    let hosts: [String]
    let note: String?

    var body: some View {
        ForEach(commands, id: \.self) { command in
            Label {
                Text(command).font(.system(.body, design: .monospaced)).textSelection(.enabled)
            } icon: {
                Image(systemName: "terminal")
            }
        }
        ForEach(hosts, id: \.self) { host in
            Label(host, systemImage: "network")
        }
        if let note {
            Label(note, systemImage: "info.circle").foregroundStyle(.secondary)
        }
    }
}
