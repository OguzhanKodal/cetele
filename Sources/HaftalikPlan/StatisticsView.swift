import AppKit
import Charts
import SwiftUI
import UniformTypeIdentifiers

struct StatisticsView: View {
    @ObservedObject var store: PlannerStore
    @Binding var goalID: UUID?
    @State private var range: StatisticsRange = .week
    @State private var exportError: String?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let stats = Statistics(data: store.data, range: range, goalID: goalID, now: context.date)
            VStack(spacing: 0) {
                StatisticsHeader(stats: stats, range: $range, goalID: $goalID) { export(stats) }
                    .padding(.horizontal, Theme.margin)
                    .padding(.vertical, 17)
                ScrollView {
                    StatisticsReport(stats: stats)
                        .padding(.horizontal, Theme.margin)
                        .padding(.bottom, Theme.margin)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .frame(minWidth: 820, minHeight: 560)
        .background(Theme.canvas(scheme))
        .tint(Theme.accent(scheme))
        .alert("PNG kaydedilemedi", isPresented: Binding(
            get: { exportError != nil },
            set: { if !$0 { exportError = nil } }
        )) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(exportError ?? "")
        }
    }

    private func export(_ stats: Statistics) {
        guard let png = SnapshotImage.png(StatisticsExportView(stats: stats)
            .environment(\.colorScheme, .light)
            .environment(\.locale, Locale(identifier: "tr_TR")), scale: 2) else {
            exportError = "İstatistiklerin görseli oluşturulamadı."
            return
        }
        let panel = NSSavePanel()
        panel.title = "İstatistikleri PNG kaydet"
        panel.prompt = "Kaydet"
        panel.nameFieldLabel = "Dosya adı"
        panel.nameFieldStringValue = "Istatistik-\(stats.currentWeek.id).png"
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

struct StatisticsHeader: View {
    let stats: Statistics
    @Binding var range: StatisticsRange
    @Binding var goalID: UUID?
    let export: () -> Void
    @State private var showingGoals = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                StatisticsHeading(stats: stats)
                Spacer()
                Button(action: export) {
                    Label("İstatistikleri PNG kaydet", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(PlannerButtonStyle())
            }
            HStack(spacing: 9) {
                rangePicker
                goalPicker
                Spacer(minLength: 0)
            }
        }
    }

    private var rangePicker: some View {
        HStack(spacing: 2) {
            ForEach(StatisticsRange.allCases) { option in
                let selected = option == range
                Button {
                    range = option
                } label: {
                    Text(option.title)
                        .font(Theme.title(12, weight: selected ? .bold : .medium))
                        .foregroundStyle(selected ? Theme.accent(scheme) : Theme.muted(scheme))
                        .padding(.horizontal, 10)
                        .frame(height: 25)
                        .background(selected ? Theme.accent(scheme).opacity(0.14) : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.primary.opacity(0.055), in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tarih aralığı")
    }

    private var goalPicker: some View {
        Button {
            showingGoals.toggle()
        } label: {
            HStack(spacing: 6) {
                filterLabel(stats.selectedGoal)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(Theme.muted(scheme))
            }
            .padding(.horizontal, 8)
            .frame(height: 31)
        }
        .buttonStyle(StatisticsLinkStyle(tint: Theme.accent(scheme), emphasized: true))
        .accessibilityLabel("Hedef filtresi")
        .accessibilityValue(stats.selectedGoal?.name ?? "Tüm hedefler")
        .popover(isPresented: $showingGoals, arrowEdge: .bottom) {
            ScrollView {
                VStack(spacing: 3) {
                    goalOption(nil)
                    if !stats.availableGoals.isEmpty { Divider() }
                    ForEach(stats.availableGoals) { goalOption($0) }
                }
                .padding(8)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(width: 248, height: CGFloat(min(9, stats.availableGoals.count + 1)) * 34 + 20)
        }
    }

    private func goalOption(_ goal: Goal?) -> some View {
        Button {
            goalID = goal?.id
            showingGoals = false
        } label: {
            HStack {
                filterLabel(goal)
                Spacer(minLength: 4)
                if goalID == goal?.id {
                    Image(systemName: "checkmark")
                        .font(Theme.title(11, weight: .bold))
                        .foregroundStyle(Theme.accent(scheme))
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 7)
            .frame(height: 30)
        }
        .buttonStyle(StatisticsLinkStyle(tint: Theme.accent(scheme), emphasized: goalID == goal?.id))
        .accessibilityAddTraits(goalID == goal?.id ? .isSelected : [])
    }

    private func filterLabel(_ goal: Goal?) -> some View {
        HStack(spacing: 6) {
            if let goal {
                GoalBadge(goal: goal, size: 21).opacity(goal.archived ? 0.66 : 1)
            } else {
                Image(systemName: "scope").foregroundStyle(Theme.accent(scheme))
                    .frame(width: 21, height: 21)
                    .accessibilityHidden(true)
            }
            Text(goal?.name ?? "Tüm hedefler")
                .font(Theme.title(12))
                .foregroundStyle(goal?.archived == true ? Theme.muted(scheme) : .primary)
                .lineLimit(1)
                .frame(maxWidth: 200, alignment: .leading)
                .fixedSize(horizontal: true, vertical: false)
            if goal?.archived == true {
                Text("Arşivde").font(Theme.title(9)).foregroundStyle(Theme.muted(scheme))
            }
        }
    }
}

private struct StatisticsHeading: View {
    let stats: Statistics
    var exporting = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.accent(scheme))
                .frame(width: 41, height: 41)
                .background(Theme.accent(scheme).opacity(0.13), in: .rect(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("İstatistikler")
                    .font(Theme.title(26, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(Theme.number(12, weight: .medium))
                    .foregroundStyle(Theme.muted(scheme))
            }
        }
    }

    private var subtitle: String {
        let start = stats.firstWeek.start
        let first = statisticsDate(start, PlannerWeek.calendar.isDate(start, equalTo: stats.today, toGranularity: .year)
            ? "d MMMM" : "d MMMM yyyy")
        let last = statisticsDate(stats.today, "d MMMM yyyy")
        let interval = start == stats.today ? last : "\(first) – \(last)"
        guard exporting else { return interval }
        return "\(interval) · \(stats.range.title) · \(stats.selectedGoal?.name ?? "Tüm hedefler")"
    }
}

struct StatisticsExportView: View {
    let stats: Statistics
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            StatisticsHeading(stats: stats, exporting: true)
            StatisticsReport(stats: stats, interactive: false)
        }
        .padding(Theme.margin)
        .frame(width: 920)
        .fixedSize(horizontal: false, vertical: true)
        .background(Theme.canvas(scheme))
    }
}

struct StatisticsReport: View {
    let stats: Statistics
    var interactive = true
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 14) {
            if stats.hasData {
                summary
                StatisticsTrend(stats: stats, interactive: interactive)
                HStack(alignment: .top, spacing: 14) {
                    goalDistribution
                        .frame(maxWidth: .infinity)
                    weekdayDistribution
                        .frame(maxWidth: .infinity)
                }
                heatmap
                goalTable
            } else {
                emptyState
                if stats.heatmap.joined().contains(where: { !$0.entries.isEmpty }) {
                    heatmap
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var summary: some View {
        HStack(spacing: Theme.gap) {
            metric("Toplam süre", value: durationLabel(stats.totalMinutes), icon: "clock")
            metric("Günlük ortalama", value: durationLabel(Int(stats.dailyAverage.rounded())),
                   icon: "calendar", detail: "\(stats.elapsedDays) gün üzerinden")
            metric("Tamamlanma oranı", value: percent(stats.completionRate),
                   icon: "checkmark.circle")
            metric("En uzun seri", value: "\(stats.longestStreak) gün", icon: "flame")
            comparison
        }
    }

    private var comparison: some View {
        let title = stats.range == .all ? "Dönem karşılaştırması" : stats.range.comparisonTitle
        guard let change = stats.comparison else {
            return metric(title, value: "–", icon: "arrow.left.arrow.right", detail: "İlk kayıttan bugüne")
        }
        let difference = change.difference
        let sign = difference > 0 ? "+" : difference < 0 ? "−" : ""
        let color = difference > 0 ? GoalColor.green.tint(scheme)
            : difference < 0 ? GoalColor.red.tint(scheme) : Theme.muted(scheme)
        let icon = difference > 0 ? "arrow.up.right" : difference < 0 ? "arrow.down.right" : "minus"
        let detail = change.fractionalChange.map { percent(abs($0)) }
            ?? (difference == 0 ? "Süre değişmedi" : "Önceki süre 0 dk")
        return metric(title, value: "\(sign)\(durationLabel(abs(difference)))", icon: icon,
                      detail: detail, ink: color)
    }

    private func metric(_ title: String, value: String, icon: String, detail: String? = nil,
                        ink: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Image(systemName: icon).foregroundStyle(ink ?? Theme.accent(scheme))
                    .accessibilityHidden(true)
                Text(title)
                    .foregroundStyle(Theme.muted(scheme))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .font(Theme.title(11))
            Text(value)
                .font(Theme.number(22, weight: .bold))
                .foregroundStyle(ink ?? .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Text(detail ?? " ")
                .font(Theme.number(10, weight: .medium))
                .foregroundStyle(ink ?? Theme.muted(scheme))
                .lineLimit(1)
                .accessibilityHidden(detail == nil)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
        .plannerCard()
        .accessibilityElement(children: .combine)
    }

    private var goalDistribution: some View {
        StatisticsCard("Hedef dağılımı", icon: "chart.bar") {
            VStack(spacing: 10) {
                ForEach(stats.goals.sorted { $0.minutes > $1.minutes }) { item in
                    let tint = goalTint(item.goal, scheme)
                    let share = stats.totalMinutes > 0 ? Double(item.minutes) / Double(stats.totalMinutes) : 0
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            goalLabel(item.goal, size: 21)
                            Spacer(minLength: 4)
                            Text(durationLabel(item.minutes))
                                .font(Theme.number(11, weight: .bold))
                            Text(percent(share))
                                .font(Theme.number(10, weight: .medium))
                                .foregroundStyle(Theme.muted(scheme))
                                .frame(minWidth: 32, alignment: .trailing)
                        }
                        GeometryReader { geometry in
                            Capsule().fill(tint.opacity(0.13))
                                .overlay(alignment: .leading) {
                                    Capsule().fill(tint).frame(width: geometry.size.width * share)
                                }
                        }
                        .frame(height: 4)
                        .accessibilityHidden(true)
                        Text(goalDetail(item))
                            .font(Theme.number(10, weight: .medium))
                            .foregroundStyle(Theme.muted(scheme))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(minHeight: distributionHeight, alignment: .top)
        }
    }

    private func goalDetail(_ item: Statistics.GoalSummary) -> String {
        let done = "\(item.done) gün tamamlandı"
        guard item.hitRate != nil else { return done }
        return "\(done) · Hedefe ulaşılan gün \(item.hits)/\(item.eligibleDays)"
    }

    private var weekdayTicks: [Double] { niceMinuteTicks(upTo: stats.weekdayAverages.max() ?? 0) }

    private var distributionHeight: CGFloat { max(171, CGFloat(stats.goals.count) * 43) }

    private var weekdayDistribution: some View {
        StatisticsCard("Gün dağılımı", icon: "calendar", detail: "Ortalama süre") {
            let weekdays = (0..<7).map { stats.currentWeek.dayName($0) }
            Chart(weekdays.indices, id: \.self) { day in
                BarMark(x: .value("Ortalama süre", stats.weekdayAverages[day]),
                        y: .value("Gün", weekdays[day]), height: .fixed(11))
                    .foregroundStyle(fillTint.opacity(stats.weekdayAverages[day] > 0
                        && stats.weekdayAverages[day] == stats.weekdayAverages.max() ? 1 : 0.60))
                    .cornerRadius(3)
                    .accessibilityValue(durationLabel(Int(stats.weekdayAverages[day].rounded())))
            }
            .chartYScale(domain: weekdays)
            .chartYAxis {
                AxisMarks(position: .leading, values: weekdays) { value in
                    AxisValueLabel(centered: true, anchor: .trailing, horizontalSpacing: 7) {
                        if let weekday = value.as(String.self) {
                            Text(weekday)
                                .font(Theme.title(10))
                                .foregroundStyle(Theme.muted(scheme))
                                .fixedSize()
                        }
                    }
                }
            }
            .chartXScale(domain: 0...(weekdayTicks.last ?? 60))
            .chartXAxis {
                AxisMarks(values: weekdayTicks) { value in
                    AxisGridLine().foregroundStyle(Theme.separator(scheme))
                    AxisValueLabel {
                        if let minutes = value.as(Double.self) {
                            Text(axisDuration(minutes)).font(Theme.number(10))
                                .foregroundStyle(Theme.muted(scheme))
                        }
                    }
                }
            }
            .frame(height: distributionHeight)
            .padding(.leading, 62)
        }
    }

    private var fillTint: Color {
        stats.selectedGoal.map { goalTint($0, scheme) } ?? Theme.accent(scheme)
    }

    private var heatmap: some View {
        let peak = max(1, stats.heatmap.joined().map(\.minutes).max() ?? 0)
        return StatisticsCard("Isı haritası", icon: "square.grid.3x3", detail: "Son 12 hafta") {
            Grid(horizontalSpacing: 5, verticalSpacing: 5) {
                GridRow {
                    Text("Gün").hidden().frame(width: 27)
                    ForEach(stats.heatmap.indices, id: \.self) { week in
                        Text([0, 3, 7, 11].contains(week) ? statisticsDate(stats.heatmap[week][0].date, "d MMM") : " ")
                            .font(Theme.number(10))
                            .foregroundStyle(Theme.muted(scheme))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                .accessibilityHidden(true)
                ForEach(0..<7) { day in
                    GridRow {
                        Text(shortWeekdays[day])
                            .font(Theme.title(10))
                            .foregroundStyle(Theme.muted(scheme))
                            .frame(width: 27, alignment: .leading)
                        ForEach(stats.heatmap.indices, id: \.self) { week in
                            let entry = stats.heatmap[week][day]
                            let label = "\(statisticsDate(entry.date, "d MMMM yyyy, EEEE")) · \(entry.elapsed ? durationLabel(entry.minutes) : "Gelecek gün")"
                            RoundedRectangle(cornerRadius: 4)
                                .fill(entry.minutes > 0
                                      ? fillTint.opacity(0.23 + 0.77 * Double(entry.minutes) / Double(peak))
                                      : Theme.separator(scheme).opacity(entry.elapsed ? 0.80 : 0.35))
                                .frame(maxWidth: .infinity, minHeight: 14, maxHeight: 14)
                                .help(label)
                                .accessibilityLabel(label)
                        }
                    }
                }
            }
            HStack(spacing: 4) {
                Spacer()
                Text("Az")
                ForEach([0.23, 0.48, 0.74, 1.0], id: \.self) { intensity in
                    RoundedRectangle(cornerRadius: 3).fill(fillTint.opacity(intensity))
                        .frame(width: 13, height: 9)
                        .accessibilityHidden(true)
                }
                Text("Çok")
            }
            .font(Theme.title(10))
            .foregroundStyle(Theme.muted(scheme))
        }
    }

    private var goalTable: some View {
        StatisticsCard("Hedef tablosu", icon: "list.bullet.rectangle") {
            Grid(alignment: .leading, horizontalSpacing: 9, verticalSpacing: 0) {
                GridRow {
                    tableHeading("Hedef")
                    tableHeading("Toplam")
                    tableHeading("Gün ort.")
                    tableHeading("Tamamlanan gün")
                    tableHeading("Atlanan")
                    tableHeading("Hedef %")
                    tableHeading("Seri")
                }
                ForEach(stats.goals) { item in
                    Divider().overlay(Theme.separator(scheme)).gridCellUnsizedAxes(.horizontal)
                    GridRow {
                        goalLabel(item.goal, size: 22)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        tableValue(durationLabel(item.minutes))
                        tableValue(durationLabel(Int(item.dailyAverage.rounded())))
                        tableValue("\(item.done)")
                        tableValue("\(item.skipped)")
                        tableValue(item.hitRate.map(percent) ?? "–")
                        tableValue("\(item.longestStreak) gün")
                    }
                    .padding(.vertical, 5)
                }
            }
        }
    }

    private func tableHeading(_ label: String) -> some View {
        Text(label)
            .font(Theme.title(11))
            .foregroundStyle(Theme.muted(scheme))
            .padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
    }

    private func tableValue(_ label: String) -> some View {
        Text(label)
            .font(Theme.number(12, weight: .medium))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func goalLabel(_ goal: Goal, size: CGFloat) -> some View {
        HStack(spacing: 6) {
            GoalBadge(goal: goal, size: size).opacity(goal.archived ? 0.66 : 1)
            Text(goal.name)
                .font(Theme.title(12, weight: .bold))
                .foregroundStyle(goal.archived ? Theme.muted(scheme) : .primary)
                .lineLimit(1)
            if goal.archived {
                Text("Arşivde")
                    .font(Theme.title(9))
                    .foregroundStyle(Theme.muted(scheme))
                    .fixedSize()
            }
        }
        .help(goal.name)
    }

    private var emptyState: some View {
        VStack(spacing: 9) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Theme.accent(scheme))
                .frame(width: 66, height: 66)
                .background(Theme.accent(scheme).opacity(0.10), in: .rect(cornerRadius: 17))
                .accessibilityHidden(true)
            Text("Bu aralıkta henüz kayıt yok")
                .font(Theme.title(21, weight: .bold))
            Text("Başka bir aralık seçebilir veya haftalık plana süre ve durum ekleyebilirsin.")
                .font(Theme.title(12, weight: .medium))
                .foregroundStyle(Theme.muted(scheme))
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, minHeight: 252)
        .plannerCard()
    }
}

struct StatisticsCard<Content: View>: View {
    let title: String
    let icon: String
    let detail: String?
    @ViewBuilder let content: Content
    @Environment(\.colorScheme) private var scheme

    init(_ title: String, icon: String, detail: String? = nil,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.detail = detail
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.accent(scheme))
                    .accessibilityHidden(true)
                Text(title)
                    .font(Theme.title(17, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 5)
                if let detail {
                    Text(detail).font(Theme.title(11)).foregroundStyle(Theme.muted(scheme))
                }
            }
            content
        }
        .padding(Theme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plannerCard()
    }
}

let shortWeekdays = ["Pzt", "Sal", "Çar", "Per", "Cum", "Cmt", "Paz"]

func goalTint(_ goal: Goal, _ scheme: ColorScheme) -> Color {
    let color = goal.displayColor.tint(scheme)
    return goal.archived ? color.opacity(0.55) : color
}

func statisticsDate(_ date: Date, _ pattern: String) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "tr_TR")
    formatter.calendar = PlannerWeek.calendar
    formatter.dateFormat = pattern
    return formatter.string(from: date)
}

func percent(_ fraction: Double) -> String { "%\(Int((fraction * 100).rounded()))" }

/// Eksen için okunaklı dakika adımları (15 dk, 30 dk, 1 sa, 2 sa, 5 sa …).
func niceMinuteTicks(upTo highest: Double, desired: Int = 4) -> [Double] {
    let steps: [Double] = [5, 10, 15, 30, 60, 120, 180, 240, 300, 600, 900, 1200, 1800, 3000, 6000, 12000]
    let top = max(highest, 1)
    let step = steps.first { top / $0 <= Double(desired) } ?? (top / Double(desired)).rounded(.up)
    let last = (top / step).rounded(.up) * step
    return Array(stride(from: 0, through: last, by: step))
}

func axisDuration(_ minutes: Double) -> String {
    guard minutes > 0 else { return "0" }
    if minutes < 60 { return "\(Int(minutes.rounded())) dk" }
    return (minutes / 60).formatted(.number.precision(.fractionLength(0...1)).locale(.init(identifier: "tr_TR"))) + " sa"
}
