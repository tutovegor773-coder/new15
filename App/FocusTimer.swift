import SwiftUI

private struct FocusTimerPreset: Identifiable {
    let id: Int
    let title: String
    let seconds: Int
    let subtitle: String
}

struct FocusTimerView: View {
    @AppStorage("schoolplanner.focusTimer.preset.v1") private var selectedPreset = 0
    @AppStorage("schoolplanner.focusTimer.deadline.v1") private var deadlineTimestamp = 0.0
    @AppStorage("schoolplanner.focusTimer.pausedSeconds.v1") private var pausedSeconds = 25 * 60
    @AppStorage("schoolplanner.focusTimer.task.v1") private var focusTask = ""
    @AppStorage("schoolplanner.focusTimer.completedCount.v1") private var completedCount = 0
    @AppStorage("schoolplanner.focusTimer.lastCompletedDeadline.v1") private var lastCompletedDeadline = 0.0

    private var deadline: Date? {
        guard deadlineTimestamp.isFinite, deadlineTimestamp > 0 else { return nil }
        return Date(timeIntervalSince1970: deadlineTimestamp)
    }

    private let presets = [
        FocusTimerPreset(id: 0, title: "25 минут", seconds: 25 * 60, subtitle: "Короткий фокус"),
        FocusTimerPreset(id: 1, title: "50 минут", seconds: 50 * 60, subtitle: "Длинная сессия"),
        FocusTimerPreset(id: 2, title: "5 минут", seconds: 5 * 60, subtitle: "Перерыв")
    ]

    private var preset: FocusTimerPreset { presets[min(max(selectedPreset, 0), presets.count - 1)] }

    private func remaining(at date: Date) -> Int {
        guard let deadline else { return min(max(0, pausedSeconds), preset.seconds) }
        let interval = deadline.timeIntervalSince(date)
        guard interval.isFinite else { return 0 }
        return min(preset.seconds, max(0, Int(ceil(interval))))
    }

    private func formatted(_ seconds: Int) -> String {
        String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private func recordCompletionIfNeeded(at date: Date) {
        guard let finishedDeadline = deadline,
              remaining(at: date) == 0,
              lastCompletedDeadline != finishedDeadline.timeIntervalSince1970 else { return }
        lastCompletedDeadline = finishedDeadline.timeIntervalSince1970
        completedCount += 1
    }

    private func reset() {
        deadlineTimestamp = 0
        pausedSeconds = preset.seconds
    }

    private func toggle(at date: Date) {
        let left = remaining(at: date)
        guard left > 0 else {
            reset()
            return
        }
        if deadline != nil {
            pausedSeconds = left
            deadlineTimestamp = 0
        } else {
            deadlineTimestamp = date.addingTimeInterval(TimeInterval(left)).timeIntervalSince1970
        }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = remaining(at: context.date)
            let progress = Double(preset.seconds - left) / Double(preset.seconds)
            let isFinished = deadline != nil && left == 0
            let isRunning = deadline != nil && left > 0

            ScrollView {
                VStack(spacing: 18) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Время для учёбы").font(.title2.bold())
                        Text("Выбери длительность, начни работу и не переключайся между задачами до окончания сессии.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        TextField("Над чем работаешь?", text: $focusTask)
                            .textFieldStyle(.roundedBorder)
                        Text("Завершено фокус-сессий: \(completedCount)")
                            .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .formulaCard()

                    Picker("Длительность", selection: $selectedPreset) {
                        ForEach(presets) { item in
                            Text(item.title).tag(item.id)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: selectedPreset) { _, _ in reset() }

                    ZStack {
                        Circle()
                            .stroke(Color.primary.opacity(0.08), lineWidth: 14)
                        Circle()
                            .trim(from: 0, to: min(1, max(0, progress)))
                            .stroke(
                                LinearGradient(
                                    colors: [Color.cyan, Color.blue, Color.purple],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                style: StrokeStyle(lineWidth: 14, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 0.8), value: left)
                        VStack(spacing: 8) {
                            Text(formatted(left))
                                .font(.system(size: 54, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                            Text(isFinished ? "Время вышло" : isRunning ? "Сосредоточься" : preset.subtitle)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(isFinished ? Color.green : Color.secondary)
                        }
                    }
                    .frame(width: 260, height: 260)
                    .padding(.vertical, 8)
                    .formulaCard()

                    HStack(spacing: 10) {
                        Button { reset() } label: {
                            Label("Сбросить", systemImage: "arrow.counterclockwise")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)

                        Button { toggle(at: context.date) } label: {
                            Label(
                                isFinished ? "Заново" : isRunning ? "Пауза" : "Старт",
                                systemImage: isFinished ? "arrow.clockwise" : isRunning ? "pause.fill" : "play.fill"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Label("Небольшой совет", systemImage: "lightbulb")
                            .font(.headline)
                        Text(selectedPreset == 2
                             ? "Отойди от конспекта, отдохни и вернись к занятиям после короткой паузы."
                             : "Перед стартом выбери одну конкретную задачу. Когда таймер закончится, отметь, что удалось сделать.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    .formulaCard()
                }
                .padding()
            }
            .onAppear {
                if !presets.indices.contains(selectedPreset) { selectedPreset = 0 }
                if pausedSeconds < 0 || pausedSeconds > presets.map(\.seconds).max() ?? 3_000 {
                    pausedSeconds = preset.seconds
                }
                if !deadlineTimestamp.isFinite || deadlineTimestamp < 0 { deadlineTimestamp = 0 }
                if completedCount < 0 { completedCount = 0 }
                if !lastCompletedDeadline.isFinite { lastCompletedDeadline = 0 }
                recordCompletionIfNeeded(at: context.date)
            }
            .onChange(of: left) { _, newValue in
                guard newValue == 0 else { return }
                recordCompletionIfNeeded(at: context.date)
            }
        }
        .background(BackgroundView())
        .navigationTitle("Таймер концентрации")
        .navigationBarTitleDisplayMode(.inline)
    }
}
