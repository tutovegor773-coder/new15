import SwiftUI

private struct FocusTimerPreset: Identifiable {
    let id: Int
    let title: String
    let seconds: Int
    let subtitle: String
}

struct FocusTimerView: View {
    @State private var selectedPreset = 0
    @State private var deadline: Date?
    @State private var pausedSeconds = 25 * 60

    private let presets = [
        FocusTimerPreset(id: 0, title: "25 минут", seconds: 25 * 60, subtitle: "Короткий фокус"),
        FocusTimerPreset(id: 1, title: "50 минут", seconds: 50 * 60, subtitle: "Длинная сессия"),
        FocusTimerPreset(id: 2, title: "5 минут", seconds: 5 * 60, subtitle: "Перерыв")
    ]

    private var preset: FocusTimerPreset { presets[selectedPreset] }

    private func remaining(at date: Date) -> Int {
        guard let deadline else { return pausedSeconds }
        return max(0, Int(ceil(deadline.timeIntervalSince(date))))
    }

    private func formatted(_ seconds: Int) -> String {
        String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private func reset() {
        deadline = nil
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
            deadline = nil
        } else {
            deadline = date.addingTimeInterval(TimeInterval(left))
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
        }
        .background(BackgroundView())
        .navigationTitle("Таймер концентрации")
        .navigationBarTitleDisplayMode(.inline)
    }
}
