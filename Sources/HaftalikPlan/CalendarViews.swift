import SwiftUI

struct CalendarToolbar: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    @ObservedObject var calendars: PlannerCalendarStore
    @ObservedObject var store: PlannerStore
    let week: PlannerWeek
    @State private var showingCalendars = false

    var body: some View {
        switch calendars.access {
        case .connect:
            Button {
                Task { await calendars.connect(on: week) }
            } label: {
                Label(calendars.isConnecting ? "İzin bekleniyor" : "Takvimi bağla", systemImage: "calendar")
            }
            .buttonStyle(PlannerButtonStyle(tint: Theme.accent(scheme)))
            .disabled(calendars.isConnecting)
            .help("Haftanın etkinliklerini macOS Takvim’den göster")
        case .blocked:
            HStack(spacing: Theme.gap) {
                Text("Takvim izni kapalı")
                    .font(Theme.title(11, weight: .medium))
                    .foregroundStyle(Theme.muted(scheme))
                Button("Sistem Ayarları") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                        openURL(url)
                    }
                }
                .buttonStyle(PlannerButtonStyle())
            }
        case .ready:
            Button {
                showingCalendars.toggle()
            } label: {
                Label("Takvimler", systemImage: "calendar")
            }
            .buttonStyle(PlannerButtonStyle(tint: showingCalendars ? Theme.accent(scheme) : nil,
                                            emphasized: showingCalendars))
            .popover(isPresented: $showingCalendars, arrowEdge: .bottom) {
                CalendarSettingsView(calendars: calendars.calendars, store: store)
            }
        }
    }
}

struct CalendarSettingsView: View {
    @Environment(\.colorScheme) private var scheme
    let calendars: [PlannerCalendar]
    @ObservedObject var store: PlannerStore

    private struct SourceGroup: Identifiable {
        let id: String
        let title: String
        let calendars: [PlannerCalendar]
    }

    private var groups: [SourceGroup] {
        let sorted = calendars.sorted {
            let sourceOrder = $0.sourceTitle.localizedStandardCompare($1.sourceTitle)
            if sourceOrder != .orderedSame { return sourceOrder == .orderedAscending }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
        var seen = Set<String>()
        let bySource = Dictionary(grouping: sorted, by: \.sourceID)
        return sorted.filter { seen.insert($0.sourceID).inserted }.map { calendar in
            SourceGroup(id: calendar.sourceID, title: calendar.sourceTitle,
                        calendars: bySource[calendar.sourceID] ?? [])
        }
    }

    var body: some View {
        let sources = groups
        VStack(alignment: .leading, spacing: 12) {
            Label("Takvimler", systemImage: "calendar")
                .font(Theme.title(19, weight: .bold))
                .foregroundStyle(Theme.accent(scheme))
                .accessibilityAddTraits(.isHeader)
            Text(calendars.isEmpty ? "macOS Takvim’de gösterilecek takvim bulunamadı."
                 : "Haftalık tabloda görmek istediğin takvimleri seç.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.muted(scheme))
                .fixedSize(horizontal: false, vertical: true)
            if !calendars.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(sources) { group in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(group.title)
                                    .font(Theme.title(11, weight: .bold))
                                    .foregroundStyle(Theme.muted(scheme))
                                    .accessibilityAddTraits(.isHeader)
                                ForEach(group.calendars) { calendar in
                                    Toggle(isOn: selection(for: calendar)) {
                                        HStack(spacing: 8) {
                                            CalendarDot(color: calendar.color)
                                            Text(calendar.title)
                                                .font(Theme.title(13, weight: .medium))
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .toggleStyle(CalendarToggleStyle())
                                    .frame(minHeight: 24)
                                }
                            }
                            .padding(.vertical, 8)
                            .padding(.horizontal, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.canvas(scheme), in: .rect(cornerRadius: Theme.tileRadius))
                        }
                    }
                }
                .frame(maxHeight: 340)
                .fixedSize(horizontal: false, vertical: sources.count * 44 + calendars.count * 28 <= 340)
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .padding(Theme.cardPadding)
        .frame(width: 340, alignment: .leading)
        .background(Theme.surface(scheme))
        .tint(Theme.accent(scheme))
    }

    private func selection(for calendar: PlannerCalendar) -> Binding<Bool> {
        Binding(get: { store.data.selectedCalendarIDs?.contains(calendar.id) ?? true },
                set: { store.setCalendar(calendar.id, enabled: $0, availableIDs: calendars.map(\.id)) })
    }
}

private struct CalendarToggleStyle: ToggleStyle {
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack {
                configuration.label
                Capsule()
                    .fill(configuration.isOn ? Theme.accent(scheme) : Theme.muted(scheme).opacity(0.30))
                    .frame(width: 29, height: 16)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle()
                            .fill(configuration.isOn && scheme == .dark ? Theme.surface(scheme) : .white)
                            .frame(width: 12, height: 12)
                            .padding(2)
                    }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}

struct CalendarDayEvents: View {
    @Environment(\.colorScheme) private var scheme
    let events: [PlannerEvent]
    let dayLabel: String
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(events.prefix(3)) { event in
                HStack(spacing: 5) {
                    CalendarDot(color: event.calendar.color)
                    Text(event.shortTime).font(Theme.number(10, weight: .medium))
                        .foregroundStyle(Theme.muted(scheme))
                        .fixedSize()
                    Text(event.title).font(Theme.title(11, weight: .medium))
                        .lineLimit(1)
                }
                .frame(height: 13)
                .help(event.tooltip)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(event.tooltip)
            }
            if events.count > 3 {
                Button("+\(events.count - 3) daha") { expanded.toggle() }
                    .font(Theme.title(10, weight: .bold))
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent(scheme))
                    .frame(height: 13)
                    .popover(isPresented: $expanded, arrowEdge: .trailing) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(dayLabel).font(Theme.title(16, weight: .bold))
                                .accessibilityAddTraits(.isHeader)
                            ViewThatFits(in: .vertical) {
                                eventList.fixedSize(horizontal: false, vertical: true)
                                ScrollView { eventList }.scrollBounceBehavior(.basedOnSize)
                            }
                            .frame(maxHeight: 320)
                        }
                        .padding(Theme.cardPadding)
                        .frame(width: 290)
                        .background(Theme.surface(scheme))
                    }
            }
        }
    }

    private var eventList: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(events) { event in
                HStack(alignment: .top, spacing: 7) {
                    CalendarDot(color: event.calendar.color).padding(.top, 4)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(event.title).font(Theme.title(13))
                        Text("\(event.timeRange) · \(event.calendar.title)")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.muted(scheme))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .help(event.tooltip)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CalendarSuggestionChip: View {
    let event: PlannerEvent
    let tint: Color
    let resolve: (CalendarEventDecision) -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button {
                resolve(.imported)
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "plus").font(.system(size: 8, weight: .bold))
                    Text("Takvimden \(durationLabel(event.durationMinutes))")
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.leading, 6)
                .padding(.trailing, 2)
                .frame(height: 18)
                .contentShape(Rectangle())
            }
            .help("Süreyi ekle · \(event.tooltip)")
            Button {
                resolve(.dismissed)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 7, weight: .bold))
                    .frame(width: 15, height: 18)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Takvim önerisini gizle")
            .help("Öneriyi gizle")
        }
        .font(Theme.number(10, weight: .bold))
        .buttonStyle(.plain)
        .foregroundStyle(tint)
        .background(tint.opacity(0.11), in: Capsule())
        .contextMenu { Button("Öneriyi gizle") { resolve(.dismissed) } }
    }
}

private struct CalendarDot: View {
    let color: UInt32

    var body: some View {
        Circle().fill(Color(hex: color))
            .overlay { Circle().strokeBorder(.primary.opacity(0.16), lineWidth: 0.5) }
            .frame(width: 6, height: 6)
            .accessibilityHidden(true)
    }
}
