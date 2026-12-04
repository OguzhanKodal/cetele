import Foundation

@main
struct StatisticsChecks {
    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    static func main() throws {
        let current = PlannerWeek(containing: PlannerWeek.calendar.date(from:
            DateComponents(year: 2026, month: 12, day: 2, hour: 12))!)
        let previous = current.moved(by: -1)
        let earlier = current.moved(by: -3)
        let run = Goal(name: "Spor", targetMinutes: 30)
        let read = Goal(name: "Okuma", targetMinutes: nil)
        let archived = Goal(name: "Yüzme", targetMinutes: 45, archived: true)
        let emptyArchive = Goal(name: "Bisiklet", targetMinutes: nil, archived: true)
        var data = AppData(goals: [run, read, archived, emptyArchive])
        func log(_ goal: Goal, _ week: PlannerWeek, _ day: Int, _ state: CheckState, _ minutes: Int) {
            data.weeks[week.id, default: WeekData()].days[day, default: [:]][goal.id] =
                DayEntry(state: state, minutes: minutes)
        }

        log(run, current, 0, .done, 45)
        log(run, current, 1, .done, 30)
        log(run, current, 2, .skipped, 10)
        log(read, current, 1, .empty, 25)
        log(read, current, 4, .done, 600)
        log(run, previous, 0, .done, 20)
        log(run, previous, 1, .skipped, 0)
        log(run, previous, 5, .done, 30)
        log(run, previous, 6, .done, 30)
        log(archived, previous, 6, .done, 55)
        log(read, earlier, 0, .done, 25)
        data.weeks[current.moved(by: -5).id] = WeekData(todos: [TodoItem(title: "Alışveriş")])

        let noteOnlyWeek = current.moved(by: -6)
        data.weeks[noteOnlyWeek.id] = WeekData(days: [0: [run.id: DayEntry(note: "Plan")]])

        let now = current.day(2)
        let week = Statistics(data: data, range: .week, now: now)
        try require(week.totalMinutes == 110 && week.trend.map(\.minutes) == [45, 55, 10, 0, 0, 0, 0],
                    "Toplam süre ve günlere göre yığınlar")
        try require(week.elapsedDays == 3 && close(week.dailyAverage, 110.0 / 3),
                    "Günlük ortalamada gelecek günler hariç")
        try require(close(week.completionRate, 2.0 / 6) && week.goals.map(\.skipped) == [1, 0],
                    "Tamamlanma oranında tamamlanan, atlanan ve boş hedef-günleri")
        try require(week.comparison?.previousMinutes == 20 && week.comparison?.difference == 90
                    && week.comparison?.fractionalChange == 4.5,
                    "Önceki haftanın aynı günleriyle karşılaştırma")
        try require(week.availableGoals.map(\.id) == [run.id, read.id, archived.id]
                    && week.goals.map(\.id) == [run.id, read.id], "Arşivdeki hedefler yalnız kayıt olan aralıklarda")

        let four = Statistics(data: data, range: .fourWeeks, now: now)
        try require(four.trend.map(\.minutes) == [25, 0, 135, 110] && four.elapsedDays == 24,
                    "Haftalık süreler boş haftalarla birlikte")
        try require(four.longestStreak == 4 && four.goals.first?.longestStreak == 4,
                    "Hafta sınırını geçen en uzun seri")
        try require(four.weekdayAverages == [22.5, 13.75, 2.5, 0, 0, 10, 85.0 / 3],
                    "Haftanın günlerine göre ortalamalar")
        try require(four.goals.last?.eligibleDays == 7 && four.goals.last?.hits == 1,
                    "Arşivdeki hedefin kayıtlı haftasındaki hedef oranı")
        try require(four.heatmap.count == 12 && four.heatmap.last?[1].minutes == 55
                    && four.heatmap.last?[4].elapsed == false, "12 haftalık ısı haritası")

        let filtered = Statistics(data: data, range: .week, goalID: run.id, now: now)
        try require(filtered.totalMinutes == 85 && filtered.goals.count == 1
                    && filtered.longestStreak == 2 && filtered.goals.first?.hits == 2
                    && close(filtered.completionRate, 2.0 / 3)
                    && close(filtered.goals[0].hitRate ?? 0, 2.0 / 3), "Hedef filtresi")

        let all = Statistics(data: data, range: .all, now: now)
        try require(all.firstWeek.id == earlier.id && all.totalMinutes == 270 && all.comparison == nil,
                    "Tümü ilk hedef kaydının haftasında başlar")

        let empty = Statistics(data: AppData(goals: [run]), range: .twelveWeeks, now: now)
        try require(!empty.hasData && empty.totalMinutes == 0 && empty.dailyAverage == 0
                    && empty.completionRate == 0 && empty.longestStreak == 0
                    && empty.trend.count == 12 && empty.weekdayAverages == Array(repeating: 0, count: 7)
                    && empty.comparison?.fractionalChange == nil, "Boş aralık")

        let stateOnly = Statistics(data: data, range: .week, goalID: archived.id, now: now)
        try require(!stateOnly.hasData && stateOnly.goals.isEmpty, "Arşivde ve aralıkta kaydı olmayan hedef")
        let next = PlannerWeek(containing: current.day(6)).moved(by: 1)
        log(run, next, 0, .skipped, 0)
        let skippedOnly = Statistics(data: data, range: .week, goalID: run.id, now: next.start)
        try require(skippedOnly.hasData && skippedOnly.totalMinutes == 0, "Yalnız durum içeren kayıt")
    }

    private static func close(_ actual: Double, _ expected: Double) -> Bool {
        abs(actual - expected) < 0.000001
    }

    private static func require(_ condition: @autoclosure () -> Bool, _ label: String) throws {
        guard condition() else { throw Failure(description: label) }
        print("✓ \(label)")
    }
}
