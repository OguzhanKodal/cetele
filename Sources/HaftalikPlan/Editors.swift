import SwiftUI

struct EntryEditor: View {
    @Environment(\.colorScheme) private var scheme
    let goal: Goal
    let apply: (DayEntry) -> Void
    @State private var hours: String
    @State private var minutes: String
    @State private var note: String
    @State private var state: CheckState

    init(entry: DayEntry, goal: Goal, apply: @escaping (DayEntry) -> Void) {
        self.goal = goal
        self.apply = apply
        _hours = State(initialValue: String(entry.minutes / 60))
        _minutes = State(initialValue: String(entry.minutes % 60))
        _note = State(initialValue: entry.note)
        _state = State(initialValue: entry.state)
    }

    var body: some View {
        let tint = goal.displayColor.tint(scheme)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: Theme.gap) {
                GoalBadge(goal: goal)
                Text(goal.name).font(Theme.title(17, weight: .bold))
            }
            Text(total.map(durationLabel) ?? "–")
                .font(Theme.number(29, weight: .bold))
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.numericText())

            HStack(spacing: Theme.gap) {
                timeField("Saat", unit: "sa", text: $hours, step: 60)
                timeField("Dakika", unit: "dk", text: $minutes, step: 1)
            }
            HStack(spacing: 5) {
                Button("+15 dk") { add(15) }
                Button("+30 dk") { add(30) }
                Button("+1 sa") { add(60) }
                Spacer(minLength: 3)
                Button("Sıfırla") { setTime(0) }
                    .buttonStyle(.plain)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(GoalColor.red.tint(scheme))
                    .help("Süreyi sıfırla")
            }
            .buttonStyle(PlannerButtonStyle(tint: tint))

            Picker("Durum", selection: $state) {
                ForEach([CheckState.empty, .done, .skipped], id: \.self) { value in
                    Text(value.title).tag(value)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)

            TextField("Kısa not (isteğe bağlı)", text: $note, axis: .vertical)
                .lineLimit(2...3)

            Button("Kaydet") {
                guard let total else { return }
                apply(DayEntry(state: state, minutes: total,
                               note: note.trimmingCharacters(in: .whitespacesAndNewlines)))
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .disabled(total == nil)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .textFieldStyle(.roundedBorder)
        .padding(Theme.cardPadding)
        .frame(width: 324)
    }

    private func timeField(_ label: String, unit: String, text: Binding<String>, step: Int) -> some View {
        HStack(spacing: 4) {
            TextField(label, text: text)
                .font(Theme.number(13))
                .accessibilityLabel(label)
                .onChange(of: text.wrappedValue) { _, _ in markIfTimed() }
            Text(unit).font(.caption).foregroundStyle(.secondary)
            Stepper(label, onIncrement: { add(step) }, onDecrement: { add(-step) })
                .labelsHidden()
        }
    }

    private var total: Int? {
        guard let h = Int(hours.isEmpty ? "0" : hours),
              let m = Int(minutes.isEmpty ? "0" : minutes),
              (0...999_999).contains(h), (0...999_999).contains(m) else { return nil }
        return h * 60 + m
    }

    private func add(_ amount: Int) { setTime(max(0, (total ?? 0) + amount)) }

    private func setTime(_ total: Int) {
        withAnimation(.snappy(duration: 0.2)) {
            hours = String(total / 60)
            minutes = String(total % 60)
            markIfTimed()
        }
    }

    private func markIfTimed() {
        if let total, total > 0, state == .empty { state = .done }
    }
}

struct GoalEditor: View {
    @ObservedObject var store: PlannerStore
    var goal: Goal?
    var initialName = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @FocusState private var focusName: Bool
    @State private var name = ""
    @State private var target = ""
    @State private var calendarKeywords = ""
    @State private var color: GoalColor?
    @State private var icon: String?

    private let symbols = [
        ("figure.run", "Koşu"), ("dumbbell", "Ağırlık"), ("figure.flexibility", "Esneklik"),
        ("book.closed", "Kitap"), ("text.book.closed", "Dil"), ("laptopcomputer", "Bilgisayar"),
        ("chevron.left.forwardslash.chevron.right", "Kod"), ("brain.head.profile", "Öğrenme"),
        ("pencil", "Yazı"), ("music.note", "Müzik"), ("leaf", "Doğa"), ("drop", "Su"),
        ("bed.double", "Uyku"), ("moon", "Gece"), ("sparkles", "Yaratıcılık"),
        ("globe", "Dünya"), ("heart", "Sağlık")
    ]

    var body: some View {
        let preview = Goal(name: name, targetMinutes: targetMinutes, color: color, icon: icon)
        let tint = preview.displayColor.tint(scheme)
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: Theme.gap) {
                GoalBadge(goal: preview, size: 40)
                Text(goal == nil ? "Hedef ekle" : "Hedefi düzenle")
                    .font(Theme.title(22, weight: .bold))
            }
            TextField("Hedef adı", text: $name).focused($focusName)
            TextField("Günlük hedef (dakika, isteğe bağlı)", text: $target)
                .monospacedDigit()
            VStack(alignment: .leading, spacing: 5) {
                Text("Takvim anahtar kelimeleri").font(.callout.weight(.semibold))
                TextField("antrenman, gym", text: $calendarKeywords)
                    .accessibilityLabel("Takvim anahtar kelimeleri")
                    .help("Birden fazla kelimeyi virgülle ayır.")
            }
            Picker("Renk", selection: $color) {
                Text("Otomatik").tag(nil as GoalColor?)
                ForEach(GoalColor.allCases) { option in
                    Label { Text(option.title) } icon: {
                        Image(systemName: "circle.fill").foregroundStyle(option.tint(scheme))
                    }
                    .tag(Optional(option))
                }
            }
            VStack(alignment: .leading, spacing: Theme.gap) {
                Text("Simge").font(.callout.weight(.semibold))
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(33), spacing: 5), count: 9), spacing: 5) {
                    symbolButton(nil, image: "wand.and.stars", title: "Otomatik", tint: tint)
                    ForEach(symbols, id: \.0) { symbol, title in
                        symbolButton(symbol, image: symbol, title: title, tint: tint)
                    }
                }
            }
            HStack {
                Spacer()
                Button("Vazgeç") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Kaydet") {
                    let keywords = calendarKeywords.split(separator: ",")
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                    store.saveGoal(id: goal?.id, name: name, target: targetMinutes, color: color,
                                   icon: icon, keywords: keywords.isEmpty ? nil : keywords)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                          || (!target.isEmpty && targetMinutes == nil))
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(Theme.margin)
        .frame(width: 395)
        .onAppear {
            name = goal?.name ?? initialName
            target = goal?.targetMinutes.map(String.init) ?? ""
            color = goal?.color
            icon = goal?.icon
            calendarKeywords = goal?.keywords?.joined(separator: ", ") ?? ""
            focusName = true
        }
    }

    private func symbolButton(_ value: String?, image: String, title: String, tint: Color) -> some View {
        Button { icon = value } label: {
            Image(systemName: image)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 33, height: 32)
                .foregroundStyle(value == icon ? tint : .secondary)
                .background(value == icon ? tint.opacity(0.15) : .primary.opacity(0.04),
                            in: .rect(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(value == icon ? .isSelected : [])
    }

    private var targetMinutes: Int? {
        guard let value = Int(target), value > 0 else { return nil }
        return value
    }
}
