import SwiftUI

final class HistoryModel: ObservableObject {
    @Published var editing: SessionDraft?
}

final class SessionEditorModel: ObservableObject {
    @Published var draft: SessionDraft
    init(_ draft: SessionDraft) { self.draft = draft }
}

struct HistoryView: View {
    @EnvironmentObject var store: Store
    @StateObject private var model = HistoryModel()

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("\(store.sessions.count) sessions").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button {
                    model.editing = .new()
                } label: { Label("Add session", systemImage: "plus") }
                .controlSize(.small)
            }

            if store.sessions.isEmpty {
                Text("No sessions yet.").foregroundStyle(.secondary).padding(.top, 40)
                Spacer()
            } else {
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
                            Button { model.editing = SessionDraft(editing: s) } label: { Image(systemName: "pencil") }
                                .buttonStyle(.borderless)
                                .help("Edit")
                            Button { store.delete(s) } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless)
                                .help("Delete")
                        }
                    }
                }
                .listStyle(.plain)
                Button("Clear all history", role: .destructive) { store.clear() }
                    .buttonStyle(.link)
            }
        }
        .sheet(item: $model.editing) { draft in
            SessionEditorView(draft: draft) { saved in
                if draft.isNew { store.add(saved) } else { store.update(saved) }
                model.editing = nil
            } onCancel: {
                model.editing = nil
            }
        }
    }
}

struct SessionEditorView: View {
    @StateObject private var editor: SessionEditorModel
    let onSave: (SessionRecord) -> Void
    let onCancel: () -> Void

    init(draft: SessionDraft, onSave: @escaping (SessionRecord) -> Void, onCancel: @escaping () -> Void) {
        _editor = StateObject(wrappedValue: SessionEditorModel(draft))
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        let problems = editor.draft.problems()
        VStack(alignment: .leading, spacing: 12) {
            Text(editor.draft.isNew ? "Add a session" : "Edit session").font(.headline)

            TextField("What did you work on?", text: $editor.draft.task)
                .textFieldStyle(.roundedBorder)
            DatePicker("Started", selection: $editor.draft.start)
            Stepper("Duration: \(editor.draft.minutes) min", value: $editor.draft.minutes, in: 1...SessionDraft.maxMinutes, step: 5)
            Toggle("Counts as a completed session", isOn: $editor.draft.completed)

            ForEach(problems, id: \.message) { problem in
                Text(problem.message).font(.caption).foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
                Button("Save") { onSave(editor.draft.makeRecord()) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!problems.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 340)
    }
}
