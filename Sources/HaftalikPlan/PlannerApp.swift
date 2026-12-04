import AppKit
import EventKit
import SwiftUI
import UniformTypeIdentifiers

@main
struct PlannerApp: App {
    @StateObject private var store: PlannerStore
    @StateObject private var miniTimer: MiniTimerPanel
    @StateObject private var clock: TimerClock
    @StateObject private var calendars = PlannerCalendarStore()
    @State private var statisticsGoalID: UUID?

    init() {
        let store = PlannerStore()
        _store = StateObject(wrappedValue: store)
        _miniTimer = StateObject(wrappedValue: MiniTimerPanel(store: store))
        _clock = StateObject(wrappedValue: TimerClock(store: store))
    }

    var body: some Scene {
        Window("Haftalık Plan", id: "planner") {
            PlannerView(store: store, miniTimer: miniTimer, calendars: calendars,
                        statisticsGoalID: $statisticsGoalID)
                .environment(\.locale, Locale(identifier: "tr_TR"))
                .task {
                    if let request = PlannerSnapshot(arguments: ProcessInfo.processInfo.arguments) {
                        request.capture(store: store, miniTimer: miniTimer, calendars: calendars)
                    }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 780)
        .windowResizability(.contentMinSize)
        .commands {
            StatisticsCommands(goalID: $statisticsGoalID)
            CommandGroup(replacing: .appInfo) {
                SettingsLink { Text("Haftalık Plan Hakkında") }
            }
            CommandGroup(replacing: .windowSize) {
                Button("Küçült") { NSApp.keyWindow?.miniaturize(nil) }
                Button("Büyüt") { NSApp.keyWindow?.zoom(nil) }
            }
        }

        Window("İstatistikler", id: "statistics") {
            StatisticsView(store: store, goalID: $statisticsGoalID)
                .environment(\.locale, Locale(identifier: "tr_TR"))
        }
        .defaultSize(width: 900, height: 680)
        .windowResizability(.contentMinSize)

        MenuBarExtra {
            TimerMenuView(store: store, controller: miniTimer)
                .environment(\.locale, Locale(identifier: "tr_TR"))
        } label: {
            if let timer = store.data.timer, let goal = store.timerGoal {
                Label("\(goal.name) \(timer.display(at: clock.now))", systemImage: "clock")
            } else {
                Image(systemName: "clock").accessibilityLabel("Haftalık Plan sayacı")
            }
        }
        .menuBarExtraStyle(.window)

        Settings {
            VStack(spacing: 9) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 66, height: 66)
                    .accessibilityHidden(true)
                Text("Haftalık Plan").font(Theme.title(22, weight: .bold))
                Text("Sürüm 1.0").foregroundStyle(.secondary)
                Link("Powered by Nüve Dijital", destination: URL(string: "https://nuvedigital.com")!)
                    .padding(.top, 5)
            }
            .padding(28)
            .frame(width: 320)
        }
    }
}

private struct StatisticsCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    @Binding var goalID: UUID?

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Button("İstatistikler") {
                goalID = nil
                openWindow(id: "statistics")
            }
            .keyboardShortcut("i", modifiers: .command)
        }
    }
}

struct PlannerView: View {
    @ObservedObject var store: PlannerStore
    @ObservedObject var miniTimer: MiniTimerPanel
    @ObservedObject var calendars: PlannerCalendarStore
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openWindow) private var openWindow
    @State private var week: PlannerWeek
    @State private var exportError: String?
    private let snapshotDate: Date?
    private let statisticsGoalID: Binding<UUID?>?

    init(store: PlannerStore, miniTimer: MiniTimerPanel, calendars: PlannerCalendarStore,
         snapshotDate: Date? = nil, statisticsGoalID: Binding<UUID?>? = nil) {
        self.store = store
        self.miniTimer = miniTimer
        self.calendars = calendars
        self.snapshotDate = snapshotDate
        self.statisticsGoalID = statisticsGoalID
        _week = State(initialValue: PlannerWeek(containing: snapshotDate ?? .now))
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let today = snapshotDate ?? context.date
            let events = calendars.days(in: week, selected: store.data.selectedCalendarIDs)
            VStack(alignment: .leading, spacing: 18) {
                header(today: today)
                GeometryReader { viewport in
                    let width = viewport.size.width - Theme.sideWidth - 16
                    let dayHeight = baseDayHeight(for: events, available: viewport.size.height - 196)
                    HStack(alignment: .top, spacing: 16) {
                        ScrollView(.vertical) {
                            WeekTableView(store: store, week: week, today: today,
                                          width: width, dayHeight: dayHeight, events: events,
                                          calendarToolbar: CalendarToolbar(calendars: calendars, store: store, week: week),
                                          openStatistics: { showStatistics(goalID: $0) })
                                .padding(.bottom, 5)
                        }
                        .frame(width: width)
                        ScrollView(.vertical) {
                            SidePanel(store: store, week: week, today: today)
                                .padding(.bottom, 5)
                        }
                        .frame(width: Theme.sideWidth)
                    }
                    .scrollBounceBehavior(.basedOnSize, axes: .vertical)
                    .id(week.id)
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, 32)
            .padding(.bottom, 15)
        }
        .frame(minWidth: 1000, minHeight: 640)
        .background(Theme.canvas(scheme).ignoresSafeArea())
        .tint(Theme.accent(scheme))
        .onAppear { calendars.refresh(week) }
        .onChange(of: week.id) { _, _ in calendars.refresh(week) }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged).receive(on: RunLoop.main)) { _ in
            calendars.refresh(week)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            calendars.refresh(week)
        }
        .alert("Takvim", isPresented: Binding(
            get: { calendars.error != nil },
            set: { if !$0 { calendars.error = nil } }
        )) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(calendars.error ?? "")
        }
        .alert("Veri dosyası", isPresented: Binding(
            get: { store.storageError != nil },
            set: { if !$0 { store.storageError = nil } }
        )) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(store.storageError ?? "")
        }
        .alert("PNG kaydedilemedi", isPresented: Binding(
            get: { exportError != nil },
            set: { if !$0 { exportError = nil } }
        )) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(exportError ?? "")
        }
    }

    private func baseDayHeight(for events: [[PlannerEvent]], available: CGFloat) -> CGFloat {
        let needs = events.map { WeekTableView.eventRowHeight($0.count) }
        let suggested = min(68, max(44, floor(available / 7)))
        guard needs.contains(where: { $0 > suggested }) else { return suggested }
        for height in stride(from: Int(suggested), through: 44, by: -1) {
            let row = CGFloat(height)
            if needs.reduce(CGFloat.zero, { $0 + max($1, row) }) <= available { return row }
        }
        return 44
    }

    private func header(today: Date) -> some View {
        let accent = Theme.accent(scheme)
        return HStack(spacing: 14) {
            WeekLabel(week: week)
                .layoutPriority(1)
            HStack(spacing: 5) {
                weekButton("chevron.left", label: "Önceki hafta", shift: -1, key: .leftArrow)
                weekButton("chevron.right", label: "Sonraki hafta", shift: 1, key: .rightArrow)
                Button("Bugün") { navigate(to: PlannerWeek()) }
                    .buttonStyle(PlannerButtonStyle(tint: accent, emphasized: true))
                    .keyboardShortcut("t", modifiers: .command)
                    .help("Bu haftaya dön (⌘T)")
            }
            Spacer(minLength: 0)
            Button {
                showStatistics(goalID: nil)
            } label: {
                WeeklySummary(store: store, week: week)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
            }
            .buttonStyle(StatisticsLinkStyle(tint: accent, emphasized: true))
            .help("İstatistikler")
            .accessibilityHint("İstatistikleri aç")
            Rectangle().fill(Theme.separator(scheme)).frame(width: 1, height: 30)
            HStack(spacing: Theme.gap) {
                Button {
                    miniTimer.toggle()
                } label: {
                    Label("Mini sayaç", systemImage: miniTimer.visible ? "timer.circle.fill" : "timer")
                }
                .buttonStyle(PlannerButtonStyle(tint: miniTimer.visible ? accent : nil,
                                                emphasized: miniTimer.visible))
                .keyboardShortcut("m", modifiers: .command)
                .help("Mini sayacı göster veya gizle (⌘M)")
                Button {
                    exportWeek(today: today)
                } label: {
                    Label("PNG", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(PlannerButtonStyle())
                .keyboardShortcut("e", modifiers: .command)
                .help("Haftayı PNG olarak kaydet (⌘E)")
            }
        }
        .frame(height: 62)
    }

    private func weekButton(_ icon: String, label: String, shift: Int, key: KeyEquivalent) -> some View {
        Button { navigate(to: week.moved(by: shift)) } label: { Image(systemName: icon) }
            .buttonStyle(PlannerButtonStyle(circle: true))
            .keyboardShortcut(key, modifiers: .command)
            .help(label)
            .accessibilityLabel(label)
    }

    private func showStatistics(goalID: UUID?) {
        statisticsGoalID?.wrappedValue = goalID
        openWindow(id: "statistics")
    }

    private func navigate(to next: PlannerWeek) {
        guard next.id != week.id else { return }
        withAnimation(.easeOut(duration: 0.16)) { week = next }
    }

    private func exportWeek(today: Date) {
        let content = WeekExportView(store: store, week: week, today: today)
            .environment(\.colorScheme, .light)
            .environment(\.locale, Locale(identifier: "tr_TR"))
        guard let png = SnapshotImage.png(content, scale: 2) else {
            exportError = "Haftanın görseli oluşturulamadı."
            return
        }
        let panel = NSSavePanel()
        panel.title = "Haftayı PNG kaydet"
        panel.prompt = "Kaydet"
        panel.nameFieldLabel = "Dosya adı"
        panel.nameFieldStringValue = week.pngName
        panel.directoryURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try png.write(to: url, options: .atomic)
        } catch {
            exportError = error.localizedDescription
        }
    }
}

private struct WeekLabel: View {
    @Environment(\.colorScheme) private var scheme
    let week: PlannerWeek

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(week.title)
                .font(Theme.number(34, weight: .bold))
                .tracking(-0.85)
                .lineLimit(1)
                .minimumScaleFactor(0.67)
                .accessibilityAddTraits(.isHeader)
            Text(week.subtitle)
                .font(Theme.number(13, weight: .medium))
                .foregroundStyle(Theme.muted(scheme))
        }
    }
}

private struct WeeklySummary: View {
    @ObservedObject var store: PlannerStore
    let week: PlannerWeek
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let goals = store.goalColumns(for: week)
        let entries = goals.map { goal in (0..<7).map { store.entry(week: week, day: $0, goal: goal.id) } }
        let total = entries.joined().reduce(0) { $0 + $1.minutes }
        let completed = entries.joined().filter { $0.state == .done }.count
        let count = goals.count * 7
        let targets = zip(goals, entries).compactMap { goal, days -> (Int, Double)? in
            guard let target = goal.targetMinutes, target > 0 else { return nil }
            return (days.reduce(0) { $0 + $1.minutes }, Double(target) * 7)
        }
        let plannedMinutes = targets.reduce(0) { $0 + $1.1 }
        let targetMinutes = targets.reduce(0) { $0 + $1.0 }
        let fraction = plannedMinutes > 0 ? Double(targetMinutes) / plannedMinutes
            : count > 0 ? Double(completed) / Double(count) : 0
        let plannedDuration = durationLabel(Int(exactly: plannedMinutes) ?? Int.max)
        let accent = Theme.accent(scheme)
        HStack(spacing: 9) {
            ZStack {
                ProgressRing(fraction: fraction, tint: accent, size: 38, width: 3)
                Image(systemName: "chart.bar.xaxis")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(accent)
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Haftalık ilerleme")
            .accessibilityValue(plannedMinutes > 0
                ? "\(durationLabel(targetMinutes)) / \(plannedDuration)"
                : "\(completed) / \(count)")
            VStack(alignment: .leading, spacing: 3) {
                Text("Bu hafta").font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.muted(scheme))
                Text(durationLabel(total)).font(Theme.number(19, weight: .bold))
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }
}

struct WeekExportView: View {
    let store: PlannerStore
    let week: PlannerWeek
    let today: Date

    var body: some View {
        let width = max(900, 230 + CGFloat(store.goalColumns(for: week).count) * 118)
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                WeekLabel(week: week)
                Spacer()
                WeeklySummary(store: store, week: week)
            }
            HStack(alignment: .top, spacing: 16) {
                WeekTableView(store: store, week: week, today: today, width: width, exporting: true)
                SidePanel(store: store, week: week, today: today, exporting: true)
            }
        }
        .frame(width: width + 16 + Theme.sideWidth)
        .padding(Theme.margin)
        .fixedSize(horizontal: true, vertical: true)
        .background(Theme.canvas(.light))
    }
}
