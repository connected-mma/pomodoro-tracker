import SwiftUI

struct HistoryView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if store.sessions.isEmpty {
            Text("No sessions yet.").foregroundStyle(.secondary).padding(.top, 40)
        } else {
            VStack(spacing: 8) {
                List {
                    ForEach(store.sessions) { s in
                        HStack {
                            Image(systemName: s.completed ? "checkmark.circle.fill" : "forward.circle")
                                .foregroundStyle(s.completed ? Color.green : Color.secondary)
                            VStack(alignment: .leading) {
                                Text(s.task.isEmpty ? "No label" : s.task).lineLimit(1)
                                Text(s.start.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(formatDuration(s.seconds)).foregroundStyle(.secondary)
                            Button { store.delete(s) } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless)
                        }
                    }
                }
                .listStyle(.plain)
                Button("Clear all history", role: .destructive) { store.clear() }
                    .buttonStyle(.link)
            }
        }
    }
}
