import SwiftUI

struct SidePanel: View {
    @ObservedObject var store: PlannerStore
    let week: PlannerWeek
    let today: Date
    var exporting = false
    @Environment(\.colorScheme) private var scheme
    @State private var goalName = ""
    @State private var todoTitle = ""
    @State private var addingGoal = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !exporting, let timer = store.data.timer {
                NowCard(store: store, timer: timer)
            }
            card {
                cardTitle("Görevlerim", icon: "scope")
                goals
            }
            card {
                let items = store.todos(in: week)
                HStack {
                    cardTitle("Bu hafta yapılacaklar", icon: "checklist")
                    Spacer(minLength: 0)
                    Text("\(items.filter(\.done).count)/\(items.count)")
                        .font(Theme.number(11, weight: .bold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(accent.opacity(0.11), in: Capsule())
                        .accessibilityLabel("\(items.count) işten \(items.filter(\.done).count) tanesi tamamlandı")
                }
                todos(items)
            }
        }
        .frame(width: Theme.sideWidth)
        .sheet(isPresented: $addingGoal, onDismiss: { goalName = "" }) {
            GoalEditor(store: store, initialName: goalName)
        }
    }

    private var accent: Color { Theme.accent(scheme) }

    private var goals: some View {
        let currentWeek = PlannerWeek(containing: today)
        let day = currentWeek.dayIndex(for: today)
        return VStack(alignment: .leading, spacing: 6) {
            if store.activeGoals.isEmpty {
                Text("Henüz günlük hedef yok.").font(.callout).foregroundStyle(Theme.muted(scheme))
            }
            ForEach(store.activeGoals) { goal in
                goalRow(goal, entry: store.entry(week: currentWeek, day: day, goal: goal.id))
            }
            if !exporting {
                HStack(spacing: Theme.gap) {
                    TextField("Hedef ekle", text: $goalName,
                              prompt: Text("Hedef ekle").foregroundStyle(Theme.muted(scheme)))
                        .textFieldStyle(.plain)
                        .onSubmit { addingGoal = true }
                    Button { addingGoal = true } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(accent)
                            .frame(width: 25, height: 25)
                            .background(accent.opacity(0.13), in: .rect(cornerRadius: 7))
                    }
                    .buttonStyle(.plain)
                    .help("Hedef ekle")
                    .accessibilityLabel("Hedef ekle")
                }
                .padding(.leading, 10)
                .padding(4)
                .background(.primary.opacity(0.04), in: .rect(cornerRadius: 8))
                .padding(.top, 3)
            }
        }
    }

    private func goalRow(_ goal: Goal, entry: DayEntry) -> some View {
        let tint = goal.displayColor.tint(scheme)
        return HStack(spacing: Theme.gap) {
            GoalBadge(goal: goal, size: 33)
            VStack(alignment: .leading, spacing: 2) {
                Text(goal.name).font(Theme.title(13, weight: .bold)).lineLimit(1)
                Text(goalProgress(goal, entry: entry))
                    .font(Theme.number(11, weight: .medium))
                    .foregroundStyle(Theme.muted(scheme))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if let target = goal.targetMinutes, target > 0 {
                ProgressRing(fraction: Double(entry.minutes) / Double(target), tint: tint, size: 17)
            } else if entry.state == .done {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(tint)
                    .accessibilityLabel("Yapıldı")
            }
            if !exporting {
                Button {
                    withAnimation(.snappy) { store.startTimer(for: goal.id) }
                } label: {
                    Image(systemName: "play.fill")
                }
                .buttonStyle(PlannerButtonStyle(tint: tint, circle: true, emphasized: true))
                .disabled(store.data.timer != nil)
                .help("Sayacı başlat")
                .accessibilityLabel("\(goal.name) sayacını başlat")
            }
        }
        .frame(minHeight: 36)
    }

    private func goalProgress(_ goal: Goal, entry: DayEntry) -> String {
        if let target = goal.targetMinutes, target > 0 {
            return "\(entry.minutes) / \(target) dk"
        }
        if entry.minutes > 0 { return durationLabel(entry.minutes) }
        if entry.state != .empty { return entry.state.title }
        return "Bugün süre yok"
    }

    private func todos(_ items: [TodoItem]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if exporting && items.isEmpty {
                Text("Bu haftanın listesi boş.").font(.callout).foregroundStyle(Theme.muted(scheme))
            }
            ForEach(items) { item in
                TodoRow(item: item, exporting: exporting) {
                    withAnimation(.snappy) { store.toggleTodo(item.id, in: week) }
                } delete: {
                    withAnimation(.snappy) { store.deleteTodo(item.id, in: week) }
                } move: { dragged in
                    withAnimation(.snappy) { store.moveTodo(dragged, onto: item.id, in: week) }
                }
            }
            if !exporting {
                HStack(spacing: Theme.gap) {
                    Button(action: addTodo) { Image(systemName: "plus") }
                        .buttonStyle(.plain)
                        .foregroundStyle(accent)
                        .help("Yapılacak ekle")
                        .accessibilityLabel("Yapılacak ekle")
                    TextField("Yapılacak ekle", text: $todoTitle,
                              prompt: Text("Yapılacak ekle").foregroundStyle(Theme.muted(scheme)))
                        .textFieldStyle(.plain)
                        .onSubmit(addTodo)
                }
                .padding(8)
                .background(.primary.opacity(0.04), in: .rect(cornerRadius: 8))
                .padding(.top, 5)
                if items.isEmpty, store.todos(in: week.moved(by: -1)).contains(where: { !$0.done }) {
                    Button("Geçen haftadan kalanları getir") {
                        withAnimation(.snappy) { store.carryTodos(into: week) }
                    }
                    .font(.caption)
                    .buttonStyle(.link)
                    .padding(.top, 6)
                }
            }
        }
    }

    private func addTodo() {
        withAnimation(.snappy) { store.addTodo(todoTitle, in: week) }
        todoTitle = ""
    }

    private func cardTitle(_ title: String, icon: String) -> some View {
        Label {
            Text(title).font(Theme.title(17, weight: .bold)).lineLimit(1)
        } icon: {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(accent)
        }
        .accessibilityAddTraits(.isHeader)
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .font(.system(size: 12))
            .padding(Theme.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plannerCard()
    }
}

private struct TodoRow: View {
    @Environment(\.colorScheme) private var scheme
    let item: TodoItem
    let exporting: Bool
    let toggle: () -> Void
    let delete: () -> Void
    let move: (UUID) -> Bool
    @State private var hovered = false

    var body: some View {
        if exporting {
            label
        } else {
            HStack(spacing: 5) {
                Button(action: toggle) { label.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .accessibilityValue(item.done ? "Yapıldı" : "Bekliyor")
                if hovered {
                    Button(action: delete) {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .semibold))
                            .frame(width: 19, height: 22)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.muted(scheme))
                    .help("Sil")
                    .accessibilityLabel("Sil")
                } else {
                    Color.clear.frame(width: 19, height: 22)
                }
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 12, height: 22)
                    .contentShape(Rectangle())
                    .help("Sıralamak için sürükle")
                    .draggable(item.id.uuidString)
            }
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
            .dropDestination(for: String.self) { values, _ in
                guard let value = values.first, let dragged = UUID(uuidString: value) else { return false }
                return move(dragged)
            }
            .contextMenu { Button("Sil", role: .destructive, action: delete) }
        }
    }

    private var label: some View {
        HStack(spacing: Theme.gap) {
            Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(item.done ? Theme.accent(scheme) : Theme.muted(scheme))
                .contentTransition(.symbolEffect(.replace))
                .accessibilityHidden(true)
            Text(item.title)
                .strikethrough(item.done)
                .foregroundStyle(item.done ? Theme.muted(scheme) : .primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
    }
}
