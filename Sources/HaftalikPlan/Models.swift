import Foundation

enum GoalColor: String, Codable, CaseIterable, Identifiable {
    case blue, indigo, purple, pink, red, orange, amber, green, teal, mint

    var id: Self { self }

    var title: String {
        switch self {
        case .blue: "Mavi"
        case .indigo: "Çivit"
        case .red: "Kırmızı"
        case .amber: "Kehribar"
        case .mint: "Nane"
        case .green: "Yeşil"
        case .orange: "Turuncu"
        case .purple: "Mor"
        case .pink: "Pembe"
        case .teal: "Turkuaz"
        }
    }
}

struct Goal: Codable, Identifiable {
    var id = UUID()
    var name: String
    var targetMinutes: Int?
    var color: GoalColor?
    var icon: String? = nil
    var archived = false
    var keywords: [String]? = nil

    func matchesCalendarTitle(_ title: String) -> Bool {
        let locale = Locale(identifier: "tr_TR")
        func normalize(_ value: String) -> String {
            value.trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased(with: locale)
                .folding(options: .diacriticInsensitive, locale: locale)
                .replacingOccurrences(of: "ı", with: "i")
        }
        let normalizedTitle = normalize(title)
        return ([name] + (keywords ?? [])).contains {
            let word = normalize($0)
            return !word.isEmpty && normalizedTitle.contains(word)
        }
    }

    private var normalizedName: String {
        name.lowercased(with: Locale(identifier: "tr_TR"))
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "tr_TR"))
    }

    var displayIcon: String {
        if let icon { return icon }
        let name = normalizedName
        if name.contains("mobility") { return "figure.flexibility" }
        if name.contains("spor") { return "figure.run" }
        if name.contains("ingilizce") || name.contains("kitap") { return "book.closed" }
        if ["yazılım", "yazilim", "gpt", "kod"].contains(where: { name.contains($0) }) { return "laptopcomputer" }
        return "circle.grid.2x2"
    }

    var displayColor: GoalColor {
        if let color { return color }
        switch displayIcon {
        case "figure.run", "dumbbell": return .green
        case "figure.flexibility": return .teal
        case "book.closed": return .blue
        case "laptopcomputer", "chevron.left.forwardslash.chevron.right": return .purple
        default: return .indigo
        }
    }
}

enum CheckState: String, Codable {
    case empty, done, skipped

    var next: Self {
        switch self {
        case .empty: .done
        case .done: .skipped
        case .skipped: .empty
        }
    }

    var title: String {
        switch self {
        case .empty: "Boş"
        case .done: "Yapıldı"
        case .skipped: "Atlandı"
        }
    }
}

struct DayEntry: Codable, Equatable {
    var state: CheckState = .empty
    var minutes = 0
    var note = ""

    var isEmpty: Bool { self == DayEntry() }
}

struct TodoItem: Codable, Identifiable {
    var id = UUID()
    var title: String
    var done = false
}

enum CalendarEventDecision: String, Codable {
    case imported, dismissed
}

struct WeekData: Codable {
    var calendarEventDecisions: [String: CalendarEventDecision]? = nil
    var days: [Int: [UUID: DayEntry]] = [:]
    var todos: [TodoItem] = []
}

struct TimerState: Codable {
    var goalID: UUID
    var startedAt: Date?
    var accumulated: TimeInterval = 0

    func elapsed(at date: Date = .now) -> TimeInterval {
        accumulated + (startedAt.map { max(0, date.timeIntervalSince($0)) } ?? 0)
    }

    func display(at date: Date = .now) -> String {
        let seconds = Int(elapsed(at: date))
        let hours = seconds / 3600
        let remainder = String(format: "%02d:%02d", seconds / 60 % 60, seconds % 60)
        return hours > 0 ? "\(hours):\(remainder)" : remainder
    }
}

struct PanelPosition: Codable {
    var x: Double
    var y: Double
}

struct AppData: Codable {
    var goals: [Goal] = []
    var weeks: [String: WeekData] = [:]
    var timer: TimerState?
    var miniTimerPosition: PanelPosition?
    var selectedCalendarIDs: Set<String>? = nil
}

struct PlannerWeek: Identifiable {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.locale = Locale(identifier: "tr_TR")
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }

    let start: Date

    init(containing date: Date = .now) {
        let calendar = Self.calendar
        start = calendar.dateInterval(of: .weekOfYear, for: date)!.start
    }

    var id: String { String(format: "%04d-W%02d", year, number) }
    var year: Int { Self.calendar.component(.yearForWeekOfYear, from: start) }
    var number: Int { Self.calendar.component(.weekOfYear, from: start) }
    var pngName: String { String(format: "Hafta-%04d-%02d.png", year, number) }

    var title: String {
        let end = day(6)
        let calendar = Self.calendar
        let last = format(end, "d MMMM")
        if calendar.isDate(start, equalTo: end, toGranularity: .month) {
            return "\(format(start, "d"))–\(last)"
        }
        let first = calendar.isDate(start, equalTo: end, toGranularity: .year)
            ? format(start, "d MMMM") : format(start, "d MMMM yyyy")
        return "\(first) – \(last)"
    }

    func day(_ offset: Int) -> Date {
        Self.calendar.date(byAdding: .day, value: offset, to: start)!
    }

    var subtitle: String { "\(number). hafta · \(year)" }

    func dayName(_ offset: Int) -> String { format(day(offset), "EEEE") }
    func dayDate(_ offset: Int) -> String { format(day(offset), "d MMM") }
    func dayLabel(_ offset: Int) -> String { "\(dayName(offset)) \(dayDate(offset))" }

    func dayIndex(for date: Date) -> Int {
        Self.calendar.dateComponents([.day], from: start, to: Self.calendar.startOfDay(for: date)).day!
    }

    func moved(by amount: Int) -> Self {
        Self(containing: Self.calendar.date(byAdding: .weekOfYear, value: amount, to: start)!)
    }

    private func format(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.calendar = Self.calendar
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}

func durationLabel(_ minutes: Int) -> String {
    let hours = minutes / 60
    let remainder = minutes % 60
    guard hours > 0 else { return "\(minutes) dk" }
    return remainder == 0 ? "\(hours) sa" : "\(hours) sa \(remainder) dk"
}
