import Charts
import SwiftUI

struct StatisticsTrend: View {
    let stats: Statistics
    let interactive: Bool
    @State private var hovered: Int?
    @Environment(\.colorScheme) private var scheme

    private var isDaily: Bool { stats.range == .week }
    private var target: Int? {
        guard let target = stats.selectedGoal?.targetMinutes, target > 0 else { return nil }
        return isDaily ? target : target * 7
    }

    var body: some View {
        StatisticsCard(isDaily ? "Günlük trend" : "Haftalık trend", icon: "chart.bar.xaxis",
                       detail: target.map { "\(isDaily ? "Günlük" : "Haftalık") hedef · \(durationLabel($0))" }) {
            chart
            if stats.goals.count > 1 { legend }
        }
        .onChange(of: stats.range) { _, _ in hovered = nil }
        .onChange(of: stats.selectedGoal?.id) { _, _ in hovered = nil }
    }

    private var chart: some View {
        let positions = stats.trend.indices
        let tint = stats.selectedGoal.map { goalTint($0, scheme) } ?? Theme.accent(scheme)
        return Chart {
            ForEach(positions, id: \.self) { index in
                let bucket = stats.trend[index]
                let segments = bucket.stackedMinutes(for: stats.goals)
                ForEach(stats.goals.indices, id: \.self) { goalIndex in
                    let item = stats.goals[goalIndex]
                    let segment = segments[goalIndex]
                    if segment.lowerBound < segment.upperBound {
                        RectangleMark(xStart: .value("Başlangıç", Double(index) - 0.33),
                                      xEnd: .value("Bitiş", Double(index) + 0.33),
                                      yStart: .value("Birikimli süre", segment.lowerBound),
                                      yEnd: .value("Birikimli süre", segment.upperBound))
                            .foregroundStyle(goalTint(item.goal, scheme))
                            .accessibilityLabel("\(bucketLabel(index)), \(item.goal.name)")
                            .accessibilityValue(durationLabel(segment.upperBound - segment.lowerBound))
                    }
                }
            }
            if let target {
                RuleMark(y: .value("Hedef", target))
                    .foregroundStyle(tint.opacity(0.82))
                    .lineStyle(StrokeStyle(lineWidth: 1.4, dash: [5, 4]))
                    .accessibilityLabel("Hedef: \(durationLabel(target))")
            }
            if let hovered, positions.contains(hovered) {
                RuleMark(x: .value("Seçili tarih", Double(hovered)))
                    .foregroundStyle(Theme.accent(scheme).opacity(0.36))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .accessibilityHidden(true)
            }
        }
        .chartXScale(domain: -0.5...(Double(positions.count) - 0.5))
        .chartYScale(domain: 0...yLimit)
        .chartXAxis {
            AxisMarks(values: ticks) { value in
                AxisValueLabel(centered: false, anchor: .top, collisionResolution: .disabled) {
                    if let index = value.as(Double.self).map(Int.init), positions.contains(index) {
                        Text(tickLabel(index))
                            .fixedSize()
                            .font(Theme.number(10))
                            .foregroundStyle(Theme.muted(scheme))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: yTicks) { value in
                AxisGridLine().foregroundStyle(Theme.separator(scheme))
                AxisValueLabel {
                    if let minutes = value.as(Double.self) {
                        Text(axisDuration(minutes))
                            .font(Theme.number(10))
                            .foregroundStyle(Theme.muted(scheme))
                    }
                }
            }
        }
        .chartOverlay { proxy in
            if interactive {
                GeometryReader { geometry in
                    if let frame = proxy.plotFrame.map({ geometry[$0] }) {
                        Rectangle().fill(.clear)
                            .contentShape(Rectangle())
                            .onContinuousHover { phase in
                                switch phase {
                                case .active(let location):
                                    hovered = frame.contains(location)
                                        ? proxy.value(atX: location.x - frame.minX, as: Double.self).map { Int($0.rounded()) }
                                        : nil
                                case .ended: hovered = nil
                                }
                            }
                            .overlay(alignment: .topLeading) {
                                if let hovered, positions.contains(hovered),
                                   let x = proxy.position(forX: Double(hovered)) {
                                    tooltip(hovered)
                                        .frame(width: 172)
                                        .offset(x: min(frame.maxX - 172, max(frame.minX, frame.minX + x - 86)),
                                                y: frame.minY + 3)
                                        .allowsHitTesting(false)
                                }
                            }
                    }
                }
            }
        }
        .frame(height: 186)
    }

    private var yTicks: [Double] {
        let highest = max(target ?? 0, stats.trend.map(\.minutes).max() ?? 0)
        return niceMinuteTicks(upTo: highest <= 0 ? 60 : Double(highest) * 1.04)
    }

    private var yLimit: Double { yTicks.last ?? 60 }

    private var ticks: [Double] {
        let last = stats.trend.count - 1
        let step = last <= 11 ? 1 : max(2, (last + 7) / 8)
        var indices = Array(stride(from: 0, through: last, by: step))
        if indices.last != last {
            if let end = indices.last, last - end < step / 2 + 1, indices.count > 1 {
                indices.removeLast()
            }
            indices.append(last)
        }
        return indices.map(Double.init)
    }

    private func tickLabel(_ index: Int) -> String {
        if isDaily { return shortWeekdays[index] }
        return statisticsDate(stats.trend[index].date, stats.trend.count > 26 ? "d MMM yy" : "d MMM")
    }

    private func bucketLabel(_ index: Int) -> String {
        let date = stats.trend[index].date
        if isDaily { return statisticsDate(date, "d MMMM EEEE") }
        let week = PlannerWeek(containing: date)
        return "\(week.number). hafta · \(week.title)"
    }

    private var legend: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 126), alignment: .leading)],
                  alignment: .leading, spacing: 5) {
            ForEach(stats.goals) { item in
                HStack(spacing: 5) {
                    GoalBadge(goal: item.goal, size: 16).opacity(item.goal.archived ? 0.66 : 1)
                    Text(item.goal.name)
                        .font(Theme.title(10))
                        .foregroundStyle(Theme.muted(scheme))
                        .lineLimit(1)
                }
                .help(item.goal.archived ? "\(item.goal.name) · Arşivde" : item.goal.name)
            }
        }
    }

    private func tooltip(_ index: Int) -> some View {
        let bucket = stats.trend[index]
        return VStack(alignment: .leading, spacing: 5) {
            Text(bucketLabel(index)).font(Theme.title(11, weight: .bold))
            ForEach(stats.goals.filter { bucket.minutesByGoal[$0.id, default: 0] > 0 }) { item in
                HStack(spacing: 5) {
                    Circle().fill(goalTint(item.goal, scheme)).frame(width: 6, height: 6)
                    Text(item.goal.name).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(durationLabel(bucket.minutesByGoal[item.id, default: 0]))
                        .fixedSize()
                }
                .font(Theme.number(10))
            }
            Text("Toplam · \(durationLabel(bucket.minutes))")
                .font(Theme.number(11, weight: .bold))
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plannerCard()
    }
}
