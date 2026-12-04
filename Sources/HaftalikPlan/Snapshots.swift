import AppKit
import SwiftUI

@MainActor
enum SnapshotImage {
    static func png<Content: View>(_ content: Content, scale: CGFloat) -> Data? {
        let renderer = ImageRenderer(content: content)
        renderer.scale = scale
        guard let image = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }
}

struct PlannerSnapshot {
    let destination: URL
    let scheme: ColorScheme
    let mini: Bool
    let export: Bool
    let calendarSettings: Bool
    let date: Date?
    let statsRange: StatisticsRange?
    let statsGoalName: String?

    init?(arguments: [String]) {
        guard let index = arguments.firstIndex(of: "--snapshot"),
              arguments.indices.contains(index + 1),
              let path = ProcessInfo.processInfo.environment["HAFTALIK_PLAN_DATA"],
              !path.isEmpty else { return nil }
        destination = URL(fileURLWithPath: arguments[index + 1])
        if let appearance = arguments.firstIndex(of: "--appearance"),
           arguments.indices.contains(appearance + 1), arguments[appearance + 1] == "dark" {
            scheme = .dark
        } else {
            scheme = .light
        }
        statsRange = Self.option("--statistics", in: arguments).flatMap(StatisticsRange.init(rawValue:))
        statsGoalName = Self.option("--statistics-goal", in: arguments)
        mini = arguments.contains("--mini")
        export = arguments.contains("--export")
        calendarSettings = arguments.contains("--calendar-settings")
        if let index = arguments.firstIndex(of: "--date"), arguments.indices.contains(index + 1) {
            let formatter = DateFormatter()
            formatter.calendar = PlannerWeek.calendar
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd"
            date = formatter.date(from: arguments[index + 1])
        } else {
            date = nil
        }
    }

    private static func option(_ name: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: name), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    @MainActor
    func capture(store: PlannerStore, miniTimer: MiniTimerPanel, calendars: PlannerCalendarStore) {
        do {
            if let error = store.storageError { throw NSError(domain: error, code: 1) }
            let png: Data?
            if let statsRange {
                let goalID = store.data.goals.first { $0.name == statsGoalName }?.id
                let stats = Statistics(data: store.data, range: statsRange, goalID: goalID, now: date ?? .now)
                if export {
                    png = SnapshotImage.png(StatisticsExportView(stats: stats)
                        .environment(\.colorScheme, .light)
                        .environment(\.locale, Locale(identifier: "tr_TR")), scale: 2)
                } else {
                    png = captureWindow(
                        VStack(spacing: 0) {
                            StatisticsHeader(stats: stats, range: .constant(statsRange), goalID: .constant(goalID)) {}
                                .padding(.horizontal, Theme.margin)
                                .padding(.vertical, 17)
                            StatisticsReport(stats: stats, interactive: false)
                                .padding(.horizontal, Theme.margin)
                                .padding(.bottom, Theme.margin)
                        }
                        .frame(width: 900)
                        .fixedSize(horizontal: false, vertical: true)
                        .background(Theme.canvas(scheme))
                        .tint(Theme.accent(scheme)), size: nil)
                }
            } else if export {
                png = SnapshotImage.png(
                    WeekExportView(store: store, week: PlannerWeek(containing: date ?? .now), today: date ?? .now)
                        .environment(\.colorScheme, .light), scale: 2)
            } else if mini {
                png = captureWindow(MiniTimerView(store: store, controller: miniTimer),
                                    size: MiniTimerPanel.size)
            } else if calendarSettings {
                calendars.refresh(PlannerWeek(containing: date ?? .now))
                if let error = calendars.error { throw NSError(domain: error, code: 1) }
                png = captureWindow(CalendarSettingsView(calendars: calendars.calendars, store: store)
                    .fixedSize(horizontal: false, vertical: true), size: nil)
            } else {
                calendars.refresh(PlannerWeek(containing: date ?? .now))
                if let error = calendars.error { throw NSError(domain: error, code: 1) }
                png = captureWindow(PlannerView(store: store, miniTimer: miniTimer, calendars: calendars,
                                                snapshotDate: date),
                                    size: CGSize(width: 1280, height: 780))
            }
            guard let png else { throw CocoaError(.fileWriteUnknown) }
            try png.write(to: destination, options: .atomic)
            exit(EXIT_SUCCESS)
        } catch {
            fputs("Görsel kaydedilemedi: \(error)\n", stderr)
            exit(EXIT_FAILURE)
        }
    }

    @MainActor
    private func captureWindow<Content: View>(_ content: Content, size requestedSize: CGSize?) -> Data? {
        let view = NSHostingView(rootView: content
            .environment(\.colorScheme, scheme)
            .environment(\.locale, Locale(identifier: "tr_TR")))
        let size = requestedSize ?? view.fittingSize
        let rect = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.contentView = view
        view.frame = rect
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        bitmap.size = size
        view.cacheDisplay(in: rect, to: bitmap)
        return bitmap.representation(using: .png, properties: [:])
    }
}
