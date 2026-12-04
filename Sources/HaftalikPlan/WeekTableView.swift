import SwiftUI

struct WeekTableView: View {
    @ObservedObject var store: PlannerStore
    let week: PlannerWeek
    let today: Date
    let width: CGFloat
    var dayHeight: CGFloat = 63
    var exporting = false
    var events: [[PlannerEvent]] = []
    var calendarToolbar: CalendarToolbar? = nil
    var openStatistics: ((UUID) -> Void)? = nil
    @Environment(\.colorScheme) private var scheme
    @State private var editingGoal: Goal?
    @State private var archivingGoal: Goal?
    @State private var addingGoal = false

    private var hasEvents: Bool { events.contains { !$0.isEmpty } }
    private var dayWidth: CGFloat { hasEvents ? 178 : 100 }

    static func eventRowHeight(_ count: Int) -> CGFloat {
        count > 0 ? 41 + CGFloat(min(count, 4)) * 15 : 0
    }

    private let totalWidth: CGFloat = 76
    private let minimumGoalWidth: CGFloat = 94

    var body: some View {
        let goals = store.goalColumns(for: week)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Haftalık plan").font(Theme.title(19, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !exporting {
                    calendarToolbar
                    Button { addingGoal = true } label: {
                        Label("Hedef ekle", systemImage: "plus")
                    }
                    .buttonStyle(PlannerButtonStyle(tint: Theme.accent(scheme), emphasized: true))
                    .help("Yeni günlük hedef ekle")
                }
            }
            .padding(.horizontal, Theme.cardPadding)
            .frame(minHeight: 32)

            if goals.isEmpty && !hasEvents {
                emptyState
            } else if exporting {
                table(goals)
            } else {
                ScrollView(.horizontal) { table(goals) }
                    .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            }
        }
        .padding(.vertical, Theme.cardPadding)
        .frame(width: width)
        .plannerCard()
        .sheet(isPresented: $addingGoal) { GoalEditor(store: store) }
        .sheet(item: $editingGoal) { GoalEditor(store: store, goal: $0) }
        .alert("Hedef arşivlensin mi?", isPresented: Binding(
            get: { archivingGoal != nil },
            set: { if !$0 { archivingGoal = nil } }
        ), presenting: archivingGoal) { goal in
            Button("Arşivle", role: .destructive) { store.archiveGoal(goal.id) }
            Button("Vazgeç", role: .cancel) {}
        } message: { goal in
            Text("“\(goal.name)” hedefi, kayıt bulunan haftalarda görünmeye devam eder.")
        }
    }

    private func table(_ goals: [Goal]) -> some View {
        let available = width - 2 * Theme.cardPadding - dayWidth - totalWidth
            - CGFloat(goals.count + 1) * Theme.gap
        let column = max(minimumGoalWidth, available / CGFloat(max(1, goals.count)))
        return VStack(spacing: 0) {
            HStack(spacing: Theme.gap) {
                heading("Gün", width: dayWidth, alignment: .leading)
                ForEach(Array(goals.enumerated()), id: \.element.id) { index, goal in
                    goalHeading(goal, index: index, goals: goals).frame(width: column)
                }
                if goals.isEmpty { Spacer(minLength: 0) }
                heading("Gün toplamı", width: totalWidth, alignment: .trailing)
            }
            .frame(height: 51)
            .padding(.bottom, 6)
            .overlay(alignment: .bottom) { rule }

            ForEach(0..<7) { day in
                dayRow(day, goals: goals, column: column)
            }

            HStack(spacing: Theme.gap) {
                Text("Hafta toplamı")
                    .font(Theme.title(12, weight: .bold))
                    .frame(width: dayWidth, alignment: .leading)
                ForEach(goals) { goal in
                    goalTotalCell(goal, width: column)
                }
                if goals.isEmpty { Spacer(minLength: 0) }
                time(weeklyMinutes(goals), size: 15, color: Theme.accent(scheme))
                    .frame(width: totalWidth, alignment: .trailing)
            }
            .frame(height: 58)
            .overlay(alignment: .top) { rule }
        }
        .padding(.horizontal, Theme.cardPadding)
    }

    private func dayRow(_ day: Int, goals: [Goal], column: CGFloat) -> some View {
        let isToday = PlannerWeek.calendar.isDate(week.day(day), inSameDayAs: today)
        let isWeekend = day >= 5
        let accent = Theme.accent(scheme)
        let minutes = dayMinutes(day, goals: goals)
        let dayEvents = events.indices.contains(day) ? events[day] : []
        let rowHeight = max(dayHeight, Self.eventRowHeight(dayEvents.count))
        let dayDate = week.day(day)
        return HStack(spacing: Theme.gap) {
            VStack(alignment: .leading, spacing: 4) {
                Text(week.dayName(day))
                    .font(Theme.title(13, weight: .bold))
                    .foregroundStyle(isToday ? accent : isWeekend ? Theme.muted(scheme) : .primary)
                HStack(spacing: 6) {
                    Text(week.dayDate(day))
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.muted(scheme))
                    if isToday {
                        Text("Bugün")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(accent.opacity(0.13), in: Capsule())
                    }
                }
                if !dayEvents.isEmpty {
                    CalendarDayEvents(events: dayEvents, dayLabel: week.dayLabel(day))
                }
            }
            .frame(width: dayWidth, alignment: .leading)

            if goals.isEmpty { Spacer(minLength: 0) }
            ForEach(goals) { goal in
                let suggestion = exporting ? nil : dayEvents.first {
                    store.isPending($0, in: week) && $0.canSuggest(for: goal, on: dayDate, now: today)
                }
                CellView(entry: store.entry(week: week, day: day, goal: goal.id),
                         goal: goal, dayLabel: week.dayLabel(day),
                         exporting: exporting, suggestion: suggestion,
                         resolve: { event, decision in
                             store.resolveCalendarEvent(event, as: decision, week: week, day: day,
                                                        goal: goal.id, now: today)
                         }) {
                    store.setEntry($0, week: week, day: day, goal: goal.id)
                }
                .frame(width: column, height: rowHeight - 12)
            }

            time(minutes, size: 13, color: minutes == 0 ? Theme.muted(scheme) : .primary)
                .frame(width: totalWidth, alignment: .trailing)
        }
        .frame(height: rowHeight)
        .background {
            if isToday || isWeekend {
                RoundedRectangle(cornerRadius: Theme.tileRadius)
                    .fill(isToday ? accent.opacity(0.075) : Color.primary.opacity(0.025))
                    .padding(.horizontal, -8)
                    .padding(.vertical, 1)
            }
        }
    }

    private func goalHeading(_ goal: Goal, index: Int, goals: [Goal]) -> some View {
        HStack(spacing: 7) {
            GoalBadge(goal: goal, size: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(goal.name)
                    .font(Theme.title(13, weight: .bold))
                    .lineLimit(1)
                    .foregroundStyle(goal.archived ? .secondary : .primary)
                if let target = goal.targetMinutes {
                    Text("günlük \(durationLabel(target))")
                        .font(Theme.number(10, weight: .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(Theme.muted(scheme))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .contextMenu {
            if !exporting {
                Button("Hedefi düzenle…") { editingGoal = goal }
                Button("Sola taşı") {
                    if index > 0 { store.moveGoal(goal.id, beside: goals[index - 1].id) }
                }
                .disabled(index == 0)
                Button("Sağa taşı") {
                    if index + 1 < goals.count { store.moveGoal(goal.id, beside: goals[index + 1].id) }
                }
                .disabled(index == goals.count - 1)
                if !goal.archived {
                    Divider()
                    Button("Arşivle…", role: .destructive) { archivingGoal = goal }
                }
            }
        }
        .help(goal.archived ? "\(goal.name) · Arşivde" : "\(goal.name) · Düzenlemek için sağ tıkla")
    }

    private func heading(_ title: String, width: CGFloat, alignment: Alignment) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Theme.muted(scheme))
            .frame(width: width, alignment: alignment)
    }

    @ViewBuilder
    private func goalTotalCell(_ goal: Goal, width: CGFloat) -> some View {
        if let openStatistics, !exporting {
            Button { openStatistics(goal.id) } label: {
                goalTotal(goal).frame(width: width, height: 47, alignment: .leading)
            }
            .buttonStyle(StatisticsLinkStyle(tint: goal.displayColor.tint(scheme)))
            .accessibilityHint("\(goal.name) istatistiklerini aç")
            .help("\(goal.name) istatistikleri")
        } else {
            goalTotal(goal).frame(width: width, alignment: .leading)
        }
    }

    private func goalTotal(_ goal: Goal) -> some View {
        let entries = (0..<7).map { store.entry(week: week, day: $0, goal: goal.id) }
        let done = entries.filter { $0.state == .done }.count
        let tint = goal.displayColor.tint(scheme)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Text("\(done)/7")
                    .font(Theme.number(11, weight: .bold))
                    .foregroundStyle(tint)
                HStack(spacing: 3) {
                    ForEach(entries.indices, id: \.self) { index in
                        Circle()
                            .fill(entries[index].state == .done ? tint : tint.opacity(0.18))
                            .frame(width: 4, height: 4)
                    }
                }
                .accessibilityHidden(true)
            }
            time(entries.reduce(0) { $0 + $1.minutes }, size: 12, color: .primary)
        }
        .padding(.leading, 3)
    }

    private func time(_ minutes: Int, size: CGFloat, color: Color) -> some View {
        Text(minutes == 0 ? "–" : durationLabel(minutes))
            .font(Theme.number(size, weight: .bold))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
    }

    private var rule: some View { Rectangle().fill(Theme.separator(scheme)).frame(height: 1) }

    private func dayMinutes(_ day: Int, goals: [Goal]) -> Int {
        goals.reduce(0) { $0 + store.entry(week: week, day: day, goal: $1.id).minutes }
    }

    private func weeklyMinutes(_ goals: [Goal]) -> Int {
        (0..<7).reduce(0) { $0 + dayMinutes($1, goals: goals) }
    }

    private var emptyState: some View {
        let accent = Theme.accent(scheme)
        return VStack(spacing: 16) {
            ZStack(alignment: .bottomTrailing) {
                Image(systemName: "calendar")
                    .font(.system(size: 44, weight: .light))
                    .frame(width: 88, height: 88)
                    .background(accent.opacity(0.10), in: .rect(cornerRadius: 23))
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 30, height: 30)
                    .background(Theme.surface(scheme), in: Circle())
                    .overlay { Circle().strokeBorder(accent.opacity(0.22)) }
                    .offset(x: 5, y: 3)
            }
            .foregroundStyle(accent)
            .accessibilityHidden(true)
            Text("Haftana bir hedefle başla")
                .font(Theme.title(23, weight: .bold))
            if !exporting {
                Button("İlk hedefini ekle") { addingGoal = true }
                    .buttonStyle(PlannerButtonStyle(tint: accent, emphasized: true))
                HStack(spacing: Theme.gap) {
                    ForEach(["Spor", "İngilizce", "Yazılım"], id: \.self) { name in
                        Button {
                            withAnimation(.snappy) {
                                store.saveGoal(id: nil, name: name, target: nil, color: nil)
                            }
                        } label: { Label(name, systemImage: "plus") }
                        .buttonStyle(PlannerButtonStyle())
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: exporting ? 270 : 480)
    }
}

private struct CellView: View {
    @Environment(\.colorScheme) private var scheme
    let entry: DayEntry
    let goal: Goal
    let dayLabel: String
    let exporting: Bool
    let suggestion: PlannerEvent?
    let resolve: (PlannerEvent, CalendarEventDecision) -> Void
    let update: (DayEntry) -> Void
    @State private var editing = false
    @State private var hovered = false
    @State private var pulse = 0

    private var tint: Color { goal.displayColor.tint(scheme) }
    private var ink: Color { entry.state == .skipped ? Theme.muted(scheme) : tint }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.tileRadius)
        VStack(alignment: .leading, spacing: 0) {
            entryControls
            if let suggestion {
                CalendarSuggestionChip(event: suggestion, tint: tint) { resolve(suggestion, $0) }
                    .padding(.leading, 3)
                    .padding(.bottom, 5)
            }
        }
        .padding(.horizontal, 5)
        .background(fill, in: shape)
        .overlay {
            if entry.state == .empty {
                shape.strokeBorder(tint.opacity(hovered ? 0.38 : 0.21),
                                   style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .allowsHitTesting(false)
            }
        }
        .contentShape(shape)
        .onHover { hovered = !exporting && $0 }
        .offset(y: hovered ? -1 : 0)
        .animation(.snappy(duration: 0.2), value: hovered)
    }

    private var entryControls: some View {
        HStack(spacing: 0) {
            if exporting {
                marker
            } else {
                Button {
                    var next = entry
                    next.state = entry.state.next
                    withAnimation(.spring(response: 0.29, dampingFraction: 0.56)) {
                        update(next)
                        pulse += 1
                    }
                } label: { marker.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityLabel("\(dayLabel), \(goal.name)")
                .accessibilityValue(entry.state.title)
                .help("Durumu değiştir")
            }

            if exporting {
                details
            } else {
                Button { editing = true } label: { details.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(dayLabel), \(goal.name), süre ve not")
                    .accessibilityValue(durationLabel(entry.minutes))
                    .help(entry.note.isEmpty ? "Süre ve notu düzenle" : entry.note)
                    .popover(isPresented: $editing, arrowEdge: .bottom) {
                        EntryEditor(entry: entry, goal: goal) { newEntry in
                            withAnimation(.snappy) { update(newEntry) }
                            editing = false
                        }
                    }
            }
        }
    }

    private var fill: Color {
        switch entry.state {
        case .empty: tint.opacity(hovered ? 0.08 : 0.025)
        case .done: tint.opacity(hovered ? 0.22 : 0.15)
        case .skipped: .primary.opacity(hovered ? 0.095 : 0.055)
        }
    }

    private var marker: some View {
        let symbol: String = switch entry.state {
        case .empty: hovered ? "plus.circle" : "circle"
        case .done: "checkmark.circle.fill"
        case .skipped: "xmark.circle"
        }
        return Image(systemName: symbol)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(ink.opacity(entry.state == .empty ? (hovered ? 0.87 : 0.40) : 1))
            .symbolEffect(.bounce, value: pulse)
            .frame(width: 25, height: suggestion == nil ? 36 : 20)
    }

    private var details: some View {
        HStack(spacing: 3) {
            if entry.minutes > 0 {
                Text(durationLabel(entry.minutes))
                    .font(Theme.number(12, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.63)
            }
            if !entry.note.isEmpty {
                Circle().fill(ink).frame(width: 4, height: 4)
                    .accessibilityLabel("Not var")
            }
            Spacer(minLength: 0)
            if hovered {
                Image(systemName: "clock")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(ink)
                    .frame(width: 15)
                    .accessibilityHidden(true)
            } else if let target = goal.targetMinutes, target > 0, entry.state != .empty || entry.minutes > 0 {
                ProgressRing(fraction: Double(entry.minutes) / Double(target), tint: ink, size: 15)
            }
        }
        .foregroundStyle(ink)
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
