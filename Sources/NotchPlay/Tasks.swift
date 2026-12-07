import Foundation
import SwiftUI

// MARK: - Model

struct TodoTask: Codable, Identifiable, Equatable {
    let id: UUID
    var text: String
    var done: Bool
    var priority: Int   // 0=low, 1=med, 2=high
    var createdAt: Date
    var dueDate: Date?

    init(text: String, priority: Int = 1) {
        self.id = UUID(); self.text = text; self.done = false
        self.priority = priority; self.createdAt = Date(); self.dueDate = nil
    }
}

final class TaskManager: ObservableObject {
    static let shared = TaskManager()
    @Published var tasks: [TodoTask] = [] { didSet { save() } }
    @Published var filter: Filter = .pending

    enum Filter: String, CaseIterable { case pending = "À faire", done = "Terminées", all = "Toutes" }

    private let key = "notchplay.tasks.v1"

    init() { load() }

    var visible: [TodoTask] {
        let sorted = tasks.sorted { a, b in
            if a.done != b.done { return !a.done && b.done }
            if a.priority != b.priority { return a.priority > b.priority }
            return a.createdAt > b.createdAt
        }
        switch filter {
        case .pending: return sorted.filter { !$0.done }
        case .done:    return sorted.filter { $0.done }
        case .all:     return sorted
        }
    }

    var pendingCount: Int { tasks.filter { !$0.done }.count }

    func add(_ text: String, priority: Int = 1) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        tasks.append(TodoTask(text: t, priority: priority))
    }

    func toggle(_ id: UUID) {
        guard let idx = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[idx].done.toggle()
    }

    func delete(_ id: UUID) { tasks.removeAll { $0.id == id } }
    func setPriority(_ id: UUID, p: Int) {
        if let i = tasks.firstIndex(where: { $0.id == id }) { tasks[i].priority = p }
    }
    func clearCompleted() { tasks.removeAll { $0.done } }

    private func save() {
        if let data = try? JSONEncoder().encode(tasks) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let arr = try? JSONDecoder().decode([TodoTask].self, from: data) else { return }
        tasks = arr
    }
}

// MARK: - Section view

struct TasksSection: View {
    @ObservedObject var manager = TaskManager.shared
    @State private var newText: String = ""
    @State private var newPrio: Int = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Tâches (\(manager.pendingCount))")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.5))
                Spacer()
                ForEach(TaskManager.Filter.allCases, id: \.self) { f in
                    Button { withAnimation(.spring()) { manager.filter = f } } label: {
                        Text(f.rawValue)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(manager.filter == f ? .white : .white.opacity(0.4))
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Capsule().fill(manager.filter == f ? Color.white.opacity(0.12) : .clear))
                    }.buttonStyle(.plain)
                }
            }

            // champ d'ajout
            HStack(spacing: 6) {
                prioDot(0, selected: newPrio == 0) { newPrio = 0 }
                prioDot(1, selected: newPrio == 1) { newPrio = 1 }
                prioDot(2, selected: newPrio == 2) { newPrio = 2 }
                TextField("Nouvelle tâche…", text: $newText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11)).foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(Capsule().fill(.white.opacity(0.08)))
                    .onSubmit {
                        withAnimation(.spring()) {
                            manager.add(newText, priority: newPrio)
                            newText = ""
                        }
                    }
                Button {
                    withAnimation(.spring()) { manager.add(newText, priority: newPrio); newText = "" }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.white, .white.opacity(0.15))
                }.buttonStyle(.plain).disabled(newText.isEmpty)
            }

            // liste
            if manager.visible.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "checklist")
                        .font(.system(size: 22)).foregroundStyle(.white.opacity(0.25))
                    Text(manager.filter == .pending ? "Rien à faire. 🎉" :
                         manager.filter == .done ? "Aucune tâche terminée." : "Aucune tâche.")
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.4))
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 3) {
                        ForEach(manager.visible) { t in
                            taskRow(t)
                                .transition(.asymmetric(
                                    insertion: .scale(scale: 0.9).combined(with: .opacity),
                                    removal: .scale(scale: 0.5).combined(with: .opacity)))
                        }
                        if manager.tasks.contains(where: { $0.done }) {
                            Button { withAnimation { manager.clearCompleted() } } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "trash").font(.system(size: 9))
                                    Text("Supprimer les terminées")
                                }
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.4))
                            }.buttonStyle(.plain).padding(.top, 4)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: manager.tasks)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: manager.filter)
    }

    private func taskRow(_ t: TodoTask) -> some View {
        HStack(spacing: 8) {
            Button { withAnimation { manager.toggle(t.id) } } label: {
                Image(systemName: t.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14))
                    .foregroundStyle(t.done ? .green : prioColor(t.priority).opacity(0.7))
            }.buttonStyle(.plain)

            Text(t.text)
                .font(.system(size: 11))
                .foregroundStyle(t.done ? .white.opacity(0.35) : .white.opacity(0.9))
                .strikethrough(t.done, color: .white.opacity(0.4))
                .lineLimit(2)

            Spacer()

            Button { withAnimation { manager.delete(t.id) } } label: {
                Image(systemName: "xmark.circle.fill").font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.3))
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(.white.opacity(0.04)).cornerRadius(6)
    }

    private func prioDot(_ p: Int, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle().fill(prioColor(p)).frame(width: 8, height: 8)
                .overlay(Circle().stroke(.white.opacity(selected ? 0.8 : 0), lineWidth: 1.5))
        }.buttonStyle(.plain)
    }

    private func prioColor(_ p: Int) -> Color {
        switch p { case 2: return .red; case 1: return .yellow; default: return .gray }
    }
}
