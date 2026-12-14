import ScoutCore
import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var store: UpdateStore
    @AppStorage("recordActivity") private var enabled = true
    @State private var clearing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Toggle("Keep the last 100 events on this Mac", isOn: $enabled)
                Spacer()
                Button("Clear History") { clearing = true }.disabled(store.activity.isEmpty)
            }
            Text("Includes provider times and update outcomes. Commands, console output and credentials are excluded.")
                .font(.caption).foregroundStyle(.secondary)
            if store.activity.isEmpty {
                Spacer()
                Text("No recorded scans or updates.").frame(maxWidth: .infinity)
                Spacer()
            } else {
                List(store.activity) { entry in
                    DisclosureGroup {
                        ForEach(entry.details.indices, id: \.self) { Text(entry.details[$0]).font(.callout) }
                    } label: {
                        HStack {
                            Text(entry.title)
                            Spacer()
                            Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }.padding()
        .confirmationDialog("Clear local scan and update history?", isPresented: $clearing) {
            Button("Clear History", role: .destructive) { store.clearActivity() }
        }
    }
}
