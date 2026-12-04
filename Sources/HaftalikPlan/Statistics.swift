import Foundation

enum StatisticsRange: String, CaseIterable, Identifiable {
    case week, fourWeeks, twelveWeeks, all

    var id: Self { self }

    var title: String {
        switch self {
        case .week: "Bu hafta"
        case .fourWeeks: "Son 4 hafta"
        case .twelveWeeks: "Son 12 hafta"
        case .all: "Tümü"
        }
    }

    var weekCount: Int? {
        switch self {
        case .week: 1
        case .fourWeeks: 4
        case .twelveWeeks: 12
        case .all: nil
        }
    }

    var comparisonTitle: String {
        switch self {
        case .week: "Geçen haftaya göre"
        case .fourWeeks: "Önceki 4 haftaya göre"
        case .twelveWeeks: "Önceki 12 haftaya göre"
        case .all: "Önceki eş süreye göre"
        }
    }
}

struct Statistics {
    struct Day: Identifiable {
        let date: Date
        let weekday: Int
        let elapsed: Bool
        let entries: [UUID: DayEntry]

        var id: Date { date }
        var minutes: Int { entries.values.reduce(0) { $0 + max(0, $1.minutes) } }
        var hasDone: Bool { entries.values.contains { $0.state == .done } }
    }

    struct Bucket: Identifiable {
        let date: Date
        let minutesByGoal: [UUID: Int]
        var id: Date { date }
        var minutes: Int { minutesByGoal.values.reduce(0, +) }

        func stackedMinutes(for goals: [GoalSummary]) -> [ClosedRange<Int>] {
            var runningTotal = 0
            return goals.map { goal in
                let start = runningTotal
                runningTotal += minutesByGoal[goal.id, default: 0]
                return start...runningTotal
            }
        }
    }

    struct GoalSummary: Identifiable {
        let goal: Goal
        var minutes = 0
        var eligibleDays = 0
        var done = 0
        var skipped = 0
        var hits = 0
        var longestStreak = 0

        var id: UUID { goal.id }
        var dailyAverage: Double { Statistics.ratio(minutes, eligibleDays) }
        var hitRate: Double? {
            guard let target = goal.targetMinutes, target > 0 else { return nil }
            return Statistics.ratio(hits, eligibleDays)
        }
    }

    struct Comparison {
        let previousMinutes: Int
        let minutes: Int
        var difference: Int { minutes - previousMinutes }
        var fractionalChange: Double? {
            previousMinutes > 0 ? Double(difference) / Double(previousMinutes) : nil
        }
    }

    let range: StatisticsRange
    let currentWeek: PlannerWeek
    let firstWeek: PlannerWeek
    let today: Date
    let availableGoals: [Goal]
    let selectedGoal: Goal?
    let goals: [GoalSummary]
    let trend: [Bucket]
    let heatmap: [[Day]]
    let weekdayAverages: [Double]
    let totalMinutes: Int
    let elapsedDays: Int
    let longestStreak: Int
    let hasData: Bool
    let comparison: Comparison?

    var dailyAverage: Double { Self.ratio(totalMinutes, elapsedDays) }
    var completionRate: Double {
        Self.ratio(goals.reduce(0) { $0 + $1.done }, goals.reduce(0) { $0 + $1.eligibleDays })
    }

    init(data: AppData, range: StatisticsRange, goalID: UUID? = nil, now: Date = .now) {
        let calendar = PlannerWeek.calendar
        let today = calendar.startOfDay(for: now)
        let current = PlannerWeek(containing: today)
        let history = History(data: data, today: today)
        let first = range.weekCount.map { current.moved(by: 1 - $0) } ?? history.firstWeek ?? current
        let weekCount = range.weekCount
            ?? (calendar.dateComponents([.weekOfYear], from: first.start, to: current.start).weekOfYear ?? 0) + 1
        let available = data.goals.filter { !$0.archived || history.loggedGoalIDs.contains($0.id) }
        let selected = available.first { $0.id == goalID }
        let visible = selected.map { [$0] } ?? available
        let goalIDs = Set(visible.map(\.id))
        let weeks = (0..<weekCount).map { history.days(in: first.moved(by: $0), goals: goalIDs) }
        let elapsed = weeks.joined().filter(\.elapsed)

        self.range = range
        currentWeek = current
        firstWeek = first
        self.today = today
        availableGoals = available
        selectedGoal = selected
        goals = visible.compactMap { Self.summarize($0, weeks: weeks) }
        trend = range == .week
            ? weeks[0].map { Self.bucket(at: $0.date, days: [$0]) }
            : weeks.map { Self.bucket(at: $0[0].date, days: $0) }
        heatmap = (-11...0).map { history.days(in: current.moved(by: $0), goals: goalIDs) }
        let weekdays = Dictionary(grouping: elapsed, by: \.weekday)
        weekdayAverages = (0..<7).map { weekday in
            let days = weekdays[weekday] ?? []
            return Self.ratio(days.reduce(0) { $0 + $1.minutes }, days.count)
        }
        totalMinutes = elapsed.reduce(0) { $0 + $1.minutes }
        elapsedDays = elapsed.count
        longestStreak = Self.streak(elapsed, where: \.hasDone)
        hasData = elapsed.contains { !$0.entries.isEmpty }

        // Shift whole weeks, so partial periods compare the same elapsed weekdays.
        // An all-time comparison is unavailable because the period begins with the first record.
        if range.weekCount != nil {
            let previousStart = first.moved(by: -weekCount)
            let previousDays = (0..<weekCount).flatMap {
                history.days(in: previousStart.moved(by: $0), goals: goalIDs)
            }.prefix(elapsedDays)
            comparison = Comparison(previousMinutes: previousDays.reduce(0) { $0 + $1.minutes },
                                    minutes: totalMinutes)
        } else {
            comparison = nil
        }
    }

    private static func summarize(_ goal: Goal, weeks: [[Day]]) -> GoalSummary? {
        var summary = GoalSummary(goal: goal)
        let days = weeks.joined().filter(\.elapsed)
        let loggedWeeks = weeks.filter { $0.contains { $0.entries[goal.id] != nil } }
        if goal.archived && loggedWeeks.isEmpty { return nil }
        let eligible = goal.archived ? loggedWeeks.joined().filter(\.elapsed) : days
        summary.eligibleDays = eligible.count
        for day in eligible {
            guard let entry = day.entries[goal.id] else { continue }
            let minutes = max(0, entry.minutes)
            summary.minutes += minutes
            if entry.state == .done { summary.done += 1 }
            if entry.state == .skipped { summary.skipped += 1 }
            if let target = goal.targetMinutes, target > 0, minutes >= target { summary.hits += 1 }
        }
        summary.longestStreak = streak(days) { $0.entries[goal.id]?.state == .done }
        return summary
    }

    private static func bucket(at date: Date, days: [Day]) -> Bucket {
        var totals: [UUID: Int] = [:]
        for day in days {
            for (id, entry) in day.entries {
                totals[id, default: 0] += max(0, entry.minutes)
            }
        }
        return Bucket(date: date, minutesByGoal: totals)
    }

    private static func streak(_ days: [Day], where qualifying: (Day) -> Bool) -> Int {
        var current = 0
        var longest = 0
        for day in days {
            current = qualifying(day) ? current + 1 : 0
            longest = max(longest, current)
        }
        return longest
    }

    private static func ratio(_ numerator: Int, _ denominator: Int) -> Double {
        denominator > 0 ? Double(numerator) / Double(denominator) : 0
    }

    private struct History {
        let data: AppData
        let today: Date
        let firstWeek: PlannerWeek?
        let loggedGoalIDs: Set<UUID>

        init(data: AppData, today: Date) {
            self.data = data
            self.today = today
            let known = Set(data.goals.map(\.id))
            let calendar = PlannerWeek.calendar
            var earliest: Date?
            var logged: Set<UUID> = []
            for (key, weekData) in data.weeks {
                let parts = key.split(separator: "-W")
                guard parts.count == 2, let year = Int(parts[0]), let number = Int(parts[1]),
                      (1...9999).contains(year), (1...53).contains(number),
                      let start = calendar.date(from: DateComponents(weekday: 2, weekOfYear: number,
                                                                     yearForWeekOfYear: year)) else { continue }
                let week = PlannerWeek(containing: start)
                guard week.id == key, start <= today else { continue }
                for (offset, entries) in weekData.days where (0..<7).contains(offset) && week.day(offset) <= today {
                    for (id, entry) in entries where known.contains(id) && Self.hasActivity(entry) {
                        logged.insert(id)
                        earliest = min(earliest ?? start, start)
                    }
                }
            }
            firstWeek = earliest.map { PlannerWeek(containing: $0) }
            loggedGoalIDs = logged
        }

        private static func hasActivity(_ entry: DayEntry) -> Bool {
            entry.minutes > 0 || entry.state != .empty
        }

        func days(in week: PlannerWeek, goals: Set<UUID>) -> [Day] {
            let stored = data.weeks[week.id]?.days ?? [:]
            return (0..<7).map { offset in
                let date = week.day(offset)
                let elapsed = date <= today
                let entries = elapsed ? (stored[offset] ?? [:]).filter { goals.contains($0.key) && Self.hasActivity($0.value) } : [:]
                return Day(date: date, weekday: offset, elapsed: elapsed, entries: entries)
            }
        }
    }
}
