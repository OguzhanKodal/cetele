import AppKit
import Combine
import SwiftUI

@MainActor
final class TimerClock: ObservableObject {
    @Published private(set) var now = Date.now
    private var ticker: AnyCancellable?

    init(store: PlannerStore) {
        ticker = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self, weak store] date in
                if store?.data.timer?.startedAt != nil { self?.now = date }
            }
    }
}

@MainActor
final class MiniTimerPanel: NSObject, ObservableObject, NSWindowDelegate {
    static let size = CGSize(width: 326, height: 70)
    @Published private(set) var visible = false
    @Published var selectedGoalID: UUID?

    private let store: PlannerStore
    private var panel: NSPanel?
    private var positionSave: Task<Void, Never>?

    init(store: PlannerStore) { self.store = store }

    var goalID: UUID? {
        let goals = store.activeGoals
        if goals.contains(where: { $0.id == selectedGoalID }) { return selectedGoalID }
        return goals.first?.id
    }

    func toggle() {
        if let panel, panel.isVisible {
            panel.close()
            return
        }
        let panel = panel ?? makePanel()
        panel.orderFrontRegardless()
        visible = true
    }

    func windowWillClose(_ notification: Notification) {
        if let panel, positionSave != nil { store.rememberPanel(at: panel.frame.origin) }
        positionSave?.cancel()
        positionSave = nil
        visible = false
    }

    func windowDidMove(_ notification: Notification) {
        guard let panel, visible else { return }
        let origin = panel.frame.origin
        positionSave?.cancel()
        positionSave = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            self?.store.rememberPanel(at: origin)
            self?.positionSave = nil
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: CGRect(origin: .zero, size: Self.size),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.title = "Mini sayaç"
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.contentView = NSHostingView(rootView: MiniTimerView(store: store, controller: self))
        panel.setContentSize(Self.size)
        if let position = store.data.miniTimerPosition,
           let screen = NSScreen.screens.first(where: { $0.visibleFrame.contains(
               CGPoint(x: position.x + Self.size.width / 2, y: position.y + Self.size.height / 2)
           ) }) {
            let bounds = screen.visibleFrame
            panel.setFrameOrigin(CGPoint(x: min(max(position.x, bounds.minX), bounds.maxX - Self.size.width),
                                         y: min(max(position.y, bounds.minY), bounds.maxY - Self.size.height)))
        } else if let frame = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(CGPoint(x: frame.maxX - Self.size.width - 24,
                                         y: frame.maxY - Self.size.height - 24))
        } else {
            panel.center()
        }
        panel.delegate = self
        self.panel = panel
        return panel
    }
}

struct NowCard: View {
    @ObservedObject var store: PlannerStore
    let timer: TimerState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let goal = store.timerGoal
        let tint = goal?.displayColor.tint(scheme) ?? Theme.accent(scheme)
        VStack(alignment: .leading, spacing: Theme.gap) {
            HStack(spacing: 5) {
                Circle().fill(tint).frame(width: 6, height: 6)
                Text(timer.startedAt == nil ? "Duraklatıldı" : "Şimdi")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(tint)
            }
            HStack(spacing: Theme.gap) {
                if let goal { GoalBadge(goal: goal, size: 26) }
                Text(goal?.name ?? "Sayaç")
                    .font(Theme.title(16, weight: .bold))
                    .lineLimit(1)
            }
            HStack(spacing: 6) {
                TimerReadout(timer: timer, size: 34)
                    .foregroundStyle(tint)
                    .frame(maxWidth: .infinity, alignment: .leading)
                TimerControls(store: store, timer: timer, goal: goal, tint: tint)
            }
        }
        .padding(Theme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: Theme.cardRadius)
                .fill(LinearGradient(colors: [tint.opacity(0.19), tint.opacity(0.04)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .plannerCard()
    }
}

struct TimerMenuView: View {
    @ObservedObject var store: PlannerStore
    @ObservedObject var controller: MiniTimerPanel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let accent = Theme.accent(scheme)
        VStack(alignment: .leading, spacing: 12) {
            if let timer = store.data.timer {
                NowCard(store: store, timer: timer)
                Button("Sayacı iptal et") { store.cancelTimer() }
                    .buttonStyle(.link)
                    .help("Sayacı kaydetmeden kapat")
            } else if !store.activeGoals.isEmpty {
                Text("Sayaç").font(Theme.title(20, weight: .bold))
                Picker("Hedef", selection: Binding(get: { controller.goalID }, set: { controller.selectedGoalID = $0 })) {
                    ForEach(store.activeGoals) { goal in
                        Label(goal.name, systemImage: goal.displayIcon).tag(Optional(goal.id))
                    }
                }
                Button {
                    if let id = controller.goalID { store.startTimer(for: id) }
                } label: { Label("Başlat", systemImage: "play.fill") }
                .buttonStyle(PlannerButtonStyle(tint: accent, emphasized: true))
            } else {
                Text("Sayacı kullanmak için bir hedef ekle.").foregroundStyle(.secondary)
            }

            Divider()
            HStack(spacing: Theme.gap) {
                Button { controller.toggle() } label: {
                    Label(controller.visible ? "Mini sayacı gizle" : "Mini sayaç", systemImage: "timer")
                }
                Button {
                    openWindow(id: "planner")
                    NSApp.activate(ignoringOtherApps: true)
                } label: { Label("Planı aç", systemImage: "calendar") }
            }
            .buttonStyle(PlannerButtonStyle())
            if let message = store.storageError {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(Theme.cardPadding)
        .frame(width: 300, alignment: .leading)
        .background(Theme.canvas(scheme))
    }
}

struct MiniTimerView: View {
    @ObservedObject var store: PlannerStore
    @ObservedObject var controller: MiniTimerPanel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let timer = store.data.timer
        let goal = store.timerGoal ?? store.activeGoals.first { $0.id == controller.goalID }
        let tint = goal?.displayColor.tint(scheme) ?? Theme.accent(scheme)
        HStack(spacing: Theme.gap) {
            HStack(spacing: Theme.gap) {
                if let goal { GoalBadge(goal: goal, size: 37) }
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Circle().fill(tint).frame(width: 5, height: 5)
                        Text(goal?.name ?? "Hedef ekle")
                            .font(Theme.title(12, weight: .bold))
                            .lineLimit(1)
                    }
                    TimerReadout(timer: timer, size: 27).foregroundStyle(tint)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .overlay { PanelDragArea().accessibilityHidden(true) }
            TimerControls(store: store, timer: timer, goal: goal, tint: tint)
            Button { controller.toggle() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .frame(width: 21, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.muted(scheme))
            .keyboardShortcut(.cancelAction)
            .help("Mini sayacı gizle")
            .accessibilityLabel("Mini sayacı gizle")
        }
        .padding(.horizontal, 16)
        .frame(width: MiniTimerPanel.size.width, height: MiniTimerPanel.size.height)
        .background(.ultraThinMaterial, in: Capsule())
        .background(Theme.surface(scheme).opacity(0.78), in: Capsule())
        .overlay { Capsule().strokeBorder(Theme.separator(scheme)).allowsHitTesting(false) }
        .clipShape(Capsule())
    }
}

private struct PanelDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragView: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}

private struct TimerControls: View {
    @ObservedObject var store: PlannerStore
    let timer: TimerState?
    let goal: Goal?
    let tint: Color

    var body: some View {
        let action = timer == nil ? "Başlat" : (timer?.startedAt == nil ? "Devam et" : "Duraklat")
        HStack(spacing: 5) {
            Button {
                withAnimation(.snappy) {
                    if timer != nil { store.toggleTimer() }
                    else if let goal { store.startTimer(for: goal.id) }
                }
            } label: {
                Image(systemName: timer?.startedAt == nil ? "play.fill" : "pause.fill")
                    .contentTransition(.symbolEffect(.replace))
            }
            .disabled(goal == nil && timer == nil)
            .help(action)
            .accessibilityLabel(action)
            Button {
                withAnimation(.snappy) { store.stopTimer() }
            } label: { Image(systemName: "stop.fill") }
                .disabled(timer == nil)
                .help("Durdur ve kaydet")
                .accessibilityLabel("Durdur ve kaydet")
        }
        .buttonStyle(PlannerButtonStyle(tint: tint, circle: true, emphasized: true))
    }
}

private struct TimerReadout: View {
    let timer: TimerState?
    let size: CGFloat

    var body: some View {
        TimelineView(.periodic(from: .now, by: timer?.startedAt == nil ? 3600 : 1)) { context in
            let time = timer?.display(at: context.date) ?? "00:00"
            Text(time)
                .font(Theme.number(size, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .accessibilityLabel("Geçen süre")
                .accessibilityValue(time)
        }
    }
}
