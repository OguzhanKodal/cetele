import AppKit
import EventKit
import SwiftUI

struct PlannerCalendar: Identifiable, Equatable {
    let id: String
    let title: String
    let sourceID: String
    let sourceTitle: String
    let color: UInt32
}

struct PlannerEvent: Identifiable {
    let externalID: String
    let title: String
    let start: Date
    let end: Date
    let allDay: Bool
    let calendar: PlannerCalendar

    var occurrenceKey: String { "\(start.timeIntervalSinceReferenceDate)|\(externalID)" }
    var id: String { "\(calendar.id)|\(occurrenceKey)" }

    var durationMinutes: Int {
        let seconds = end.timeIntervalSince(start)
        return seconds > 0 ? max(1, Int((seconds / 60).rounded())) : 0
    }

    func overlaps(from first: Date, to last: Date) -> Bool {
        start < last && (end > first || start >= first)
    }

    func canSuggest(for goal: Goal, on day: Date, now: Date) -> Bool {
        !goal.archived && !allDay && end <= now && end > start
            && PlannerWeek.calendar.isDate(start, inSameDayAs: day)
            && goal.matchesCalendarTitle(title)
    }

    var timeRange: String {
        if allDay { return "Tüm gün" }
        let calendar = PlannerWeek.calendar
        let pattern = calendar.isDate(start, inSameDayAs: end) ? "HH:mm" : "d MMM HH:mm"
        return "\(format(start, pattern))–\(format(end, pattern))"
    }

    var shortTime: String { allDay ? "Tüm gün ·" : format(start, "HH:mm") }
    var tooltip: String { "\(title)\n\(timeRange) · \(calendar.title)" }

    private func format(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.calendar = PlannerWeek.calendar
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}

enum CalendarAccess {
    case connect, blocked, ready
}

@MainActor
protocol CalendarProvider {
    var access: CalendarAccess { get }
    func requestAccess() async throws
    func calendars() throws -> [PlannerCalendar]
    func events(in range: DateInterval) throws -> [PlannerEvent]
}

@MainActor
private final class EventKitCalendarProvider: CalendarProvider {
    private let store = EKEventStore()

    var access: CalendarAccess {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .ready
        case .notDetermined, .writeOnly: .connect
        default: .blocked
        }
    }

    func requestAccess() async throws {
        _ = try await store.requestFullAccessToEvents()
    }

    func calendars() -> [PlannerCalendar] {
        store.calendars(for: .event).map(describe)
    }

    func events(in range: DateInterval) -> [PlannerEvent] {
        let predicate = store.predicateForEvents(withStart: range.start, end: range.end, calendars: nil)
        return store.events(matching: predicate).map { event in
            PlannerEvent(externalID: event.calendarItemExternalIdentifier ?? event.calendarItemIdentifier,
                         title: event.title ?? "Başlıksız etkinlik", start: event.startDate, end: event.endDate,
                         allDay: event.isAllDay, calendar: describe(event.calendar))
        }
    }

    private func describe(_ calendar: EKCalendar) -> PlannerCalendar {
        let source = calendar.source
        let sourceTitle = source?.sourceType == .local ? "Diğer" : source?.title
        let rgb = calendar.cgColor.flatMap(NSColor.init(cgColor:))?.usingColorSpace(.sRGB)
        func byte(_ value: CGFloat) -> UInt32 { UInt32((min(1, max(0, value)) * 255).rounded()) }
        let color = rgb.map { byte($0.redComponent) << 16 | byte($0.greenComponent) << 8 | byte($0.blueComponent) }
        return PlannerCalendar(id: calendar.calendarIdentifier, title: calendar.title,
                               sourceID: source?.sourceIdentifier ?? "other",
                               sourceTitle: sourceTitle ?? "Diğer", color: color ?? 0x7869C4)
    }
}

@MainActor
private struct MockCalendarProvider: CalendarProvider {
    private struct Record: Decodable {
        let title: String
        let start: Date
        let end: Date
        let allDay: Bool
        let calendarTitle: String
        let colorHex: String
        let id: String
        var sourceTitle: String? = nil

        var event: PlannerEvent {
            let source = sourceTitle ?? "Örnek takvimler"
            let color = UInt32(colorHex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16)
            let calendar = PlannerCalendar(id: "\(source)|\(calendarTitle)", title: calendarTitle,
                                           sourceID: source, sourceTitle: source, color: color ?? 0x7869C4)
            return PlannerEvent(externalID: id, title: title, start: start, end: end,
                                allDay: allDay, calendar: calendar)
        }
    }

    let url: URL
    var access: CalendarAccess { .ready }
    func requestAccess() async throws {}

    func calendars() throws -> [PlannerCalendar] {
        var seen = Set<String>()
        return try load().map(\.calendar).filter { seen.insert($0.id).inserted }
    }

    func events(in range: DateInterval) throws -> [PlannerEvent] {
        try load().filter { $0.overlaps(from: range.start, to: range.end) }
    }

    private func load() throws -> [PlannerEvent] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([Record].self, from: Data(contentsOf: url)).map(\.event)
    }
}

@MainActor
final class PlannerCalendarStore: ObservableObject {
    private let provider: any CalendarProvider
    private var currentWeek: PlannerWeek?
    @Published private var events: [PlannerEvent] = []
    @Published private(set) var calendars: [PlannerCalendar] = []
    @Published private(set) var access: CalendarAccess
    @Published private(set) var isConnecting = false
    @Published var error: String?

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        if let path = environment["HAFTALIK_PLAN_MOCK_EVENTS"], !path.isEmpty {
            provider = MockCalendarProvider(url: URL(fileURLWithPath: path))
        } else {
            provider = EventKitCalendarProvider()
        }
        access = provider.access
    }

    func connect(on week: PlannerWeek) async {
        guard access == .connect, !isConnecting else { return }
        isConnecting = true
        defer { isConnecting = false }
        do {
            try await provider.requestAccess()
            // Refresh the week the user is viewing when the system prompt closes.
            refresh(currentWeek ?? week)
        } catch {
            refresh(currentWeek ?? week)
            if access == .connect { self.error = "Takvim izni istenemedi." }
        }
    }

    func refresh(_ week: PlannerWeek) {
        currentWeek = week
        access = provider.access
        if access == .ready {
            do {
                let nextCalendars = try provider.calendars()
                let nextEvents = try provider.events(in: DateInterval(start: week.start, end: week.day(7)))
                var seen = Set<String>()
                events = nextEvents.filter { seen.insert($0.id).inserted }.sorted {
                    if $0.allDay != $1.allDay { return $0.allDay }
                    if $0.start != $1.start { return $0.start < $1.start }
                    return $0.id < $1.id
                }
                calendars = nextCalendars
            } catch {
                events = []
                calendars = []
                self.error = "Takvim etkinlikleri okunamadı."
            }
        } else {
            events = []
            calendars = []
        }
    }

    func days(in week: PlannerWeek, selected: Set<String>?) -> [[PlannerEvent]] {
        guard currentWeek?.id == week.id else { return [] }
        let visible = events.filter { selected?.contains($0.calendar.id) ?? true }
        return (0..<7).map { day in
            visible.filter { $0.overlaps(from: week.day(day), to: week.day(day + 1)) }
        }
    }
}
