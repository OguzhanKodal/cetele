import Foundation
import SwiftUI

@MainActor
final class PlannerStore: ObservableObject {
    @Published private(set) var data = AppData()
    @Published var storageError: String?

    private let url: URL
    private var canSave = true

    static var defaultDataURL: URL {
        if let path = ProcessInfo.processInfo.environment["CETELE_DATA"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        let url = URL.applicationSupportDirectory
            .appending(path: "Cetele", directoryHint: .isDirectory)
            .appending(path: "data.json")
        migrateLegacyData(to: url)
        return url
    }

    /// Uygulamanın eski adı "Haftalık Plan" iken veriler HaftalikPlan klasöründeydi.
    /// Yeni dosya yoksa eskisini kopyalar; eski dosyaya dokunmaz.
    private static func migrateLegacyData(to url: URL) {
        let files = FileManager.default
        let legacy = URL.applicationSupportDirectory
            .appending(path: "HaftalikPlan", directoryHint: .isDirectory)
            .appending(path: "data.json")
        guard !files.fileExists(atPath: url.path), files.fileExists(atPath: legacy.path) else { return }
        try? files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? files.copyItem(at: legacy, to: url)
    }

    init(url: URL? = nil) {
        let url = url ?? Self.defaultDataURL
        self.url = url
        do {
            if FileManager.default.fileExists(atPath: url.path) {
                data = try JSONDecoder().decode(AppData.self, from: Data(contentsOf: url))
            } else {
                try save()
            }
        } catch {
            canSave = !FileManager.default.fileExists(atPath: url.path)
            storageError = "Plan verileri açılamadı. \(error.localizedDescription)"
        }
    }

    var activeGoals: [Goal] { data.goals.filter { !$0.archived } }
    var timerGoal: Goal? { data.goals.first { $0.id == data.timer?.goalID } }

    func goalColumns(for week: PlannerWeek) -> [Goal] {
        let days = data.weeks[week.id]?.days ?? [:]
        return data.goals.filter { goal in
            !goal.archived || days.values.contains { $0[goal.id] != nil }
        }
    }

    func entry(week: PlannerWeek, day: Int, goal: UUID) -> DayEntry {
        data.weeks[week.id]?.days[day]?[goal] ?? DayEntry()
    }

    func setEntry(_ entry: DayEntry, week: PlannerWeek, day: Int, goal: UUID) {
        change { data in
            if entry.isEmpty {
                data.weeks[week.id]?.days[day]?.removeValue(forKey: goal)
                if data.weeks[week.id]?.days[day]?.isEmpty == true {
                    data.weeks[week.id]?.days.removeValue(forKey: day)
                }
            } else {
                data.weeks[week.id, default: WeekData()].days[day, default: [:]][goal] = entry
            }
        }
    }

    func setCalendar(_ id: String, enabled: Bool, availableIDs: [String]) {
        change { data in
            var selected = data.selectedCalendarIDs ?? Set(availableIDs)
            if enabled { selected.insert(id) } else { selected.remove(id) }
            data.selectedCalendarIDs = selected
        }
    }

    func isPending(_ event: PlannerEvent, in week: PlannerWeek) -> Bool {
        data.weeks[week.id]?.calendarEventDecisions?[event.occurrenceKey] == nil
            && (data.selectedCalendarIDs?.contains(event.calendar.id) ?? true)
    }

    func resolveCalendarEvent(_ event: PlannerEvent, as decision: CalendarEventDecision,
                              week: PlannerWeek, day: Int, goal id: UUID, now: Date = .now) {
        guard (0..<7).contains(day), isPending(event, in: week),
              let goal = activeGoals.first(where: { $0.id == id }),
              event.canSuggest(for: goal, on: week.day(day), now: now) else { return }
        change { data in
            var weekData = data.weeks[week.id] ?? WeekData()
            var decisions = weekData.calendarEventDecisions ?? [:]
            decisions[event.occurrenceKey] = decision
            weekData.calendarEventDecisions = decisions
            if decision == .imported {
                var entry = weekData.days[day]?[id] ?? DayEntry()
                entry.minutes += event.durationMinutes
                entry.state = .done
                weekData.days[day, default: [:]][id] = entry
            }
            data.weeks[week.id] = weekData
        }
    }

    func saveGoal(id: UUID?, name: String, target: Int?, color: GoalColor?, icon: String? = nil,
                  keywords: [String]? = nil) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        change { data in
            if let id, let index = data.goals.firstIndex(where: { $0.id == id }) {
                data.goals[index].name = trimmed
                data.goals[index].targetMinutes = target
                data.goals[index].color = color
                data.goals[index].icon = icon
                data.goals[index].keywords = keywords
            } else if id == nil {
                data.goals.append(Goal(name: trimmed, targetMinutes: target, color: color, icon: icon,
                                       keywords: keywords))
            }
        }
    }

    func moveGoal(_ id: UUID, beside neighbor: UUID) {
        change { data in
            guard let from = data.goals.firstIndex(where: { $0.id == id }),
                  let to = data.goals.firstIndex(where: { $0.id == neighbor }) else { return }
            data.goals.swapAt(from, to)
        }
    }

    func archiveGoal(_ id: UUID) {
        change { data in
            guard let index = data.goals.firstIndex(where: { $0.id == id }) else { return }
            data.goals[index].archived = true
        }
    }

    func todos(in week: PlannerWeek) -> [TodoItem] {
        data.weeks[week.id]?.todos ?? []
    }

    func addTodo(_ title: String, in week: PlannerWeek) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        change { $0.weeks[week.id, default: WeekData()].todos.append(TodoItem(title: trimmed)) }
    }

    func toggleTodo(_ id: UUID, in week: PlannerWeek) {
        change { data in
            guard let index = data.weeks[week.id]?.todos.firstIndex(where: { $0.id == id }) else { return }
            data.weeks[week.id]?.todos[index].done.toggle()
        }
    }

    func deleteTodo(_ id: UUID, in week: PlannerWeek) {
        change { $0.weeks[week.id]?.todos.removeAll { $0.id == id } }
    }

    func moveTodo(_ id: UUID, onto target: UUID, in week: PlannerWeek) -> Bool {
        let items = todos(in: week)
        guard let source = items.firstIndex(where: { $0.id == id }),
              let destination = items.firstIndex(where: { $0.id == target }),
              source != destination else { return false }
        change { data in
            var items = items
            items.insert(items.remove(at: source), at: destination)
            data.weeks[week.id]?.todos = items
        }
        return true
    }

    func carryTodos(into week: PlannerWeek) {
        guard todos(in: week).isEmpty else { return }
        let unfinished = todos(in: week.moved(by: -1)).filter { !$0.done }
        guard !unfinished.isEmpty else { return }
        change { $0.weeks[week.id, default: WeekData()].todos = unfinished.map { TodoItem(title: $0.title) } }
    }

    func startTimer(for id: UUID, at date: Date = .now) {
        guard data.timer == nil, activeGoals.contains(where: { $0.id == id }) else { return }
        change { $0.timer = TimerState(goalID: id, startedAt: date) }
    }

    func toggleTimer(at date: Date = .now) {
        guard var timer = data.timer else { return }
        if timer.startedAt != nil {
            timer.accumulated = timer.elapsed(at: date)
            timer.startedAt = nil
        } else {
            timer.startedAt = date
        }
        change { $0.timer = timer }
    }

    func stopTimer(at date: Date = .now) {
        guard let timer = data.timer else { return }
        let week = PlannerWeek(containing: date)
        let day = week.dayIndex(for: date)
        let minutes = max(1, Int((timer.elapsed(at: date) / 60).rounded()))
        change { data in
            var entry = data.weeks[week.id]?.days[day]?[timer.goalID] ?? DayEntry()
            entry.minutes += minutes
            entry.state = .done
            data.weeks[week.id, default: WeekData()].days[day, default: [:]][timer.goalID] = entry
            data.timer = nil
        }
    }

    func cancelTimer() { change { $0.timer = nil } }

    func rememberPanel(at point: CGPoint) {
        change { $0.miniTimerPosition = PanelPosition(x: point.x, y: point.y) }
    }

    private func change(_ edit: (inout AppData) -> Void) {
        var updated = data
        edit(&updated)
        data = updated
        guard canSave else {
            storageError = "Veri dosyası okunamadığı için değişiklikler kaydedilemiyor."
            return
        }
        do {
            try save()
        } catch {
            storageError = "Değişiklikler kaydedilemedi. \(error.localizedDescription)"
        }
    }

    private func save() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(data).write(to: url, options: .atomic)
    }
}
