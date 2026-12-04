import Foundation

@main
struct CalendarChecks {
    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    @MainActor
    static func main() throws {
        try check("Türkçe ad ve anahtar kelime eşleşmesi") {
            try require(Goal(name: "ingilizce").matchesCalendarTitle("İngilizce dersi"), "Noktalı İ")
            try require(Goal(name: "Spor").matchesCalendarTitle("Spor salonu"), "Hedef adı")
            try require(Goal(name: "Spor", keywords: ["gym"]).matchesCalendarTitle("GYM antrenmanı"), "gym")
            try require(Goal(name: "yazılım").matchesCalendarTitle("YAZILIM dersi"), "Noktasız ı")
            try require(Goal(name: "cagri").matchesCalendarTitle("Çağrı"), "Türkçe aksanlar")
            try require(!Goal(name: "Spor", keywords: [" "]).matchesCalendarTitle("İngilizce dersi"), "Boş kelime")
        }

        let clock = PlannerWeek.calendar
        let monday = clock.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 10))!
        let week = PlannerWeek(containing: monday)
        let calendar = PlannerCalendar(id: "spor", title: "Kişisel", sourceID: "local",
                                       sourceTitle: "Diğer", color: 0x237346)

        func event(offset: TimeInterval = 0, seconds: TimeInterval = 60, allDay: Bool = false) -> PlannerEvent {
            let start = monday.addingTimeInterval(offset)
            return PlannerEvent(externalID: "spor-serisi", title: "Spor salonu", start: start,
                                end: start.addingTimeInterval(seconds), allDay: allDay, calendar: calendar)
        }
        try check("Süre yuvarlama, bitiş koşulları ve tekrarlayan etkinlik kimliği") {
            try require(event(seconds: 1).durationMinutes == 1, "En kısa süre")
            try require(event(seconds: 89).durationMinutes == 1, "Aşağı yuvarlama")
            try require(event(seconds: 90).durationMinutes == 2, "Yukarı yuvarlama")
            try require(event(seconds: 0).durationMinutes == 0, "Sıfır süre")
            let timed = event(seconds: 3600)
            let goal = Goal(name: "Spor")
            try require(timed.canSuggest(for: goal, on: week.start, now: timed.end), "Tam bitiş anı")
            try require(!timed.canSuggest(for: goal, on: week.start, now: timed.end.addingTimeInterval(-1)),
                        "Henüz bitmemiş")
            let allDay = event(allDay: true)
            try require(!allDay.canSuggest(for: goal, on: week.start, now: allDay.end), "Tüm gün")
            try require(timed.occurrenceKey != event(offset: 86_400).occurrenceKey, "Bir serinin iki oturumu")
        }

        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: scratch) }

        try check("Takvim seçimi, ekleme ve gizleme kararları diskte kalıyor") {
            let url = scratch.appendingPathComponent("data.json")
            let store = PlannerStore(url: url)
            store.saveGoal(id: nil, name: "Spor", target: nil, color: nil, keywords: ["gym"])
            guard let goal = store.activeGoals.first else { throw Failure(description: "Hedef eklenemedi.") }
            let imported = event(seconds: 90)
            let dismissed = event(offset: 3600)
            let day = week.dayIndex(for: monday)
            store.setEntry(DayEntry(state: .skipped, minutes: 5, note: "not"), week: week, day: day, goal: goal.id)
            store.resolveCalendarEvent(imported, as: .imported, week: week, day: day, goal: goal.id, now: dismissed.end)
            store.resolveCalendarEvent(imported, as: .imported, week: week, day: day, goal: goal.id, now: dismissed.end)
            store.resolveCalendarEvent(dismissed, as: .dismissed, week: week, day: day, goal: goal.id, now: dismissed.end)
            store.setCalendar("is", enabled: false, availableIDs: ["spor", "is"])

            let reopened = PlannerStore(url: url)
            try require(reopened.storageError == nil, "Veri yeniden okunabilmeli")
            try require(reopened.activeGoals.first?.keywords == ["gym"], "Anahtar kelimeler")
            try require(reopened.data.selectedCalendarIDs == ["spor"], "Takvim seçimi")
            try require(reopened.entry(week: week, day: day, goal: goal.id)
                        == DayEntry(state: .done, minutes: 7, note: "not"), "Bir kez toplama, işaret ve not")
            let decisions = reopened.data.weeks[week.id]?.calendarEventDecisions
            try require(decisions?[imported.occurrenceKey] == .imported, "Eklenen etkinlik")
            try require(decisions?[dismissed.occurrenceKey] == .dismissed, "Gizlenen etkinlik")
            try require(!reopened.isPending(imported, in: week) && !reopened.isPending(dismissed, in: week),
                        "Kararı verilen etkinlik yeniden önerilmemeli")
        }

        try check("Örnek sağlayıcıda tüm gün sırası, gün sınırları, filtre ve hafta değişimi") {
            let url = scratch.appendingPathComponent("events.json")
            let encoder = ISO8601DateFormatter()
            let records: [[String: Any]] = [
                ["title": "Spor", "start": encoder.string(from: monday),
                 "end": encoder.string(from: monday.addingTimeInterval(3600)), "allDay": false,
                 "calendarTitle": "Canlı", "colorHex": "#237346", "id": "spor"],
                ["title": "Tatil", "start": encoder.string(from: week.start),
                 "end": encoder.string(from: week.day(1)), "allDay": true,
                 "calendarTitle": "Tatiller", "colorHex": "#9A6D30", "id": "tatil"]
            ]
            try JSONSerialization.data(withJSONObject: records).write(to: url)
            let service = PlannerCalendarStore(environment: ["HAFTALIK_PLAN_MOCK_EVENTS": url.path])
            service.refresh(week)
            try require(service.access == .ready && service.calendars.count == 2, "Örnek takvimler")
            let days = service.days(in: week, selected: nil)
            try require(days.first?.map(\.title) == ["Tatil", "Spor"] && days.dropFirst().allSatisfy(\.isEmpty),
                        "Tüm gün etkinliği sonraki güne taşmamalı")
            try require(service.days(in: week, selected: []).allSatisfy(\.isEmpty), "Tümü kapalı")
            let next = week.moved(by: 1)
            service.refresh(next)
            try require(service.days(in: week, selected: nil).isEmpty, "Önceki hafta gösterilmemeli")
            try require(service.days(in: next, selected: nil).allSatisfy(\.isEmpty), "Yeni hafta boş olmalı")
        }

        try check("Eski JSON kopyası yeni alanlar olmadan açılıyor") {
            let store = PlannerStore()
            try require(store.storageError == nil, "Eski veri açılamadı")
            try require(store.data.selectedCalendarIDs == nil, "Varsayılan takvim seçimi")
            try require(store.data.goals.allSatisfy { $0.keywords == nil }, "Varsayılan anahtar kelimeler")
            try require(store.data.weeks.values.allSatisfy { $0.calendarEventDecisions == nil }, "Varsayılan kararlar")
        }
    }

    private static func check(_ label: String, _ run: () throws -> Void) throws {
        try run()
        print("✓ \(label)")
    }

    private static func require(_ condition: @autoclosure () -> Bool, _ label: String) throws {
        if !condition() { throw Failure(description: label) }
    }
}
