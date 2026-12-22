import SwiftUI

// MARK: - Расширенное планирование: реальные задачи с локальным сохранением

struct PlannerPlusTask: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var title: String
    var subject: String
    var dueDate: Date
    var minutes: Int
    var priority: Int
    var isDone = false
}

@MainActor
final class PlannerPlusStore: ObservableObject {
    static let shared = PlannerPlusStore()
    @Published private(set) var tasks: [PlannerPlusTask] = []
    private let key = "schoolplanner.plannerPlus.tasks.v1"

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([PlannerPlusTask].self, from: data) {
            var seen = Set<UUID>()
            tasks = decoded.compactMap { stored in
                guard let task = Self.normalized(stored), seen.insert(task.id).inserted else { return nil }
                return task
            }.prefix(500).map { $0 }
            save()
        }
    }

    private static func normalized(_ task: PlannerPlusTask) -> PlannerPlusTask? {
        var result = task
        result.title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.title.isEmpty else { return nil }
        result.subject = task.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        result.minutes = min(600, max(5, task.minutes))
        result.priority = min(3, max(1, task.priority))
        if !task.dueDate.timeIntervalSince1970.isFinite { result.dueDate = Date() }
        return result
    }

    var openTasks: [PlannerPlusTask] { tasks.filter { !$0.isDone }.sorted { a, b in
        if Calendar.current.isDate(a.dueDate, inSameDayAs: b.dueDate) { return a.priority > b.priority }
        return a.dueDate < b.dueDate
    }}
    var completedCount: Int { tasks.filter(\.isDone).count }
    var overdueCount: Int {
        openTasks.filter { $0.dueDate < Calendar.current.startOfDay(for: Date()) }.count
    }
    var dueTodayCount: Int {
        openTasks.filter { Calendar.current.isDateInToday($0.dueDate) }.count
    }
    var plannedMinutes: Int { openTasks.reduce(0) { $0 + $1.minutes } }

    func add(title: String, subject: String, dueDate: Date, minutes: Int, priority: Int) {
        guard tasks.count < 500 else { return }
        let candidate = PlannerPlusTask(title: title, subject: subject, dueDate: dueDate,
                                         minutes: minutes, priority: priority)
        guard let task = Self.normalized(candidate) else { return }
        tasks.append(task)
        save()
        Notifier.schedulePlannerTask(id: task.id, title: task.title, dueDate: task.dueDate, isDone: false)
    }

    func update(_ task: PlannerPlusTask, title: String, subject: String, dueDate: Date, minutes: Int, priority: Int) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        var candidate = tasks[index]
        candidate.title = title
        candidate.subject = subject
        candidate.dueDate = dueDate
        candidate.minutes = minutes
        candidate.priority = priority
        guard let normalized = Self.normalized(candidate) else { return }
        tasks[index] = normalized
        save()
        Notifier.schedulePlannerTask(id: tasks[index].id, title: tasks[index].title,
                                     dueDate: tasks[index].dueDate, isDone: tasks[index].isDone)
    }

    func toggle(_ task: PlannerPlusTask) {
        guard let i = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        tasks[i].isDone.toggle()
        save()
        Notifier.schedulePlannerTask(id: tasks[i].id, title: tasks[i].title,
                                     dueDate: tasks[i].dueDate, isDone: tasks[i].isDone)
    }

    func remove(_ task: PlannerPlusTask) {
        tasks.removeAll { $0.id == task.id }
        save()
        Notifier.cancelPlannerTask(id: task.id)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(tasks) { UserDefaults.standard.set(data, forKey: key) }
    }
}

struct PlannerPlusView: View {
    @StateObject private var store = PlannerPlusStore.shared
    @State private var showAdd = false
    @State private var editingTask: PlannerPlusTask?
    @State private var showCompleted = false
    @State private var searchText = ""

    private var visible: [PlannerPlusTask] {
        let source = showCompleted ? store.tasks.filter(\.isDone) : store.openTasks
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return source }
        return source.filter {
            $0.title.localizedCaseInsensitiveContains(query) ||
            $0.subject.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        metric("Активные", "\(store.openTasks.count)", "list.bullet")
                        metric("Выполнено", "\(store.completedCount)", "checkmark.circle")
                        metric("Просрочено", "\(store.overdueCount)", "exclamationmark.clock")
                        metric("Сегодня", "\(store.dueTodayCount)", "calendar")
                    }
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Поиск по задаче или предмету", text: $searchText)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        if !searchText.isEmpty {
                            Button { searchText = "" } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            }.buttonStyle(.plain)
                        }
                    }
                    .padding(12)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 13))
                    Picker("Фильтр", selection: $showCompleted) {
                        Text("К выполнению").tag(false)
                        Text("Завершённые").tag(true)
                    }.pickerStyle(.segmented)
                    if visible.isEmpty {
                        ContentUnavailableView(showCompleted ? "Пока нет завершённых задач" : "Список свободен",
                                               systemImage: "checklist",
                                               description: Text("Добавь домашнее задание, подготовку к контрольной или личную учебную цель."))
                            .padding(.top, 20)
                    } else {
                        ForEach(visible) { task in
                            HStack(spacing: 12) {
                                Button { store.toggle(task) } label: {
                                    Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                                        .font(.title2).foregroundStyle(task.isDone ? .green : .cyan)
                                }.buttonStyle(.plain)
                                Button {
                                    editingTask = task
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(task.title).font(.headline)
                                            .strikethrough(task.isDone)
                                        HStack(spacing: 5) {
                                        Text("\(task.subject) · \(task.minutes) мин · \(task.dueDate.formatted(date: .abbreviated, time: .omitted))")
                                        if !task.isDone && task.dueDate < Calendar.current.startOfDay(for: Date()) {
                                            Text("Просрочено").foregroundStyle(.orange).fontWeight(.semibold)
                                        }
                                        }
                                        .font(.caption).foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                Spacer()
                                Text(task.priority == 3 ? "Высокий" : task.priority == 2 ? "Средний" : "Обычный")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(task.priority == 3 ? .orange : .secondary)
                                Button(role: .destructive) { store.remove(task) } label: {
                                    Image(systemName: "trash").font(.caption)
                                }.buttonStyle(.plain)
                            }
                            .padding(13)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                        }
                    }
                    if !store.openTasks.isEmpty {
                        VStack(alignment: .leading, spacing: 7) {
                            Label("Планирование нагрузки", systemImage: "chart.bar.xaxis").font(.headline)
                            let minutes = store.plannedMinutes
                            Text("Открытые задачи занимают примерно \(minutes / 60) ч \(minutes % 60) мин. На сегодня запланировано: \(store.dueTodayCount).")
                                .font(.subheadline).foregroundStyle(.secondary)
                            ProgressView(value: min(Double(minutes), 600), total: 600).tint(.cyan)
                            Text("Разбей крупную задачу на несколько коротких блоков и оставь время на повторение.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(14).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                    }
                }.padding(16)
            }
            .background(BackgroundView())
            .navigationTitle("Планировщик задач")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showAdd) {
                PlannerPlusComposer { title, subject, date, minutes, priority in
                    store.add(title: title, subject: subject, dueDate: date, minutes: minutes, priority: priority)
                }
            }
            .sheet(item: $editingTask) { task in
                PlannerPlusEditSheet(task: task) { title, subject, date, minutes, priority in
                    store.update(task, title: title, subject: subject, dueDate: date, minutes: minutes, priority: priority)
                }
            }
        }
    }

    private func metric(_ title: String, _ value: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(systemName: icon).foregroundStyle(.cyan)
            Text(value).font(.title2.bold().monospacedDigit())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(11)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 15))
    }
}

private struct PlannerPlusComposer: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var subject = "Домашнее задание"
    @State private var date = Date()
    @State private var minutes = 30
    @State private var priority = 2
    let onSave: (String, String, Date, Int, Int) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("Задача") {
                    TextField("Например, повторить параграф 4", text: $title)
                    Picker("Предмет / категория", selection: $subject) {
                        ForEach(["Домашнее задание", "Математика", "Физика", "История", "Английский", "Подготовка к экзамену", "Личное"], id: \.self) { Text($0) }
                    }
                }
                Section("План") {
                    DatePicker("Срок", selection: $date, displayedComponents: .date)
                    Stepper("Длительность: \(minutes) мин", value: $minutes, in: 5...300, step: 5)
                    Picker("Приоритет", selection: $priority) {
                        Text("Обычный").tag(1); Text("Средний").tag(2); Text("Высокий").tag(3)
                    }
                }
            }
            .navigationTitle("Новая задача")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") { onSave(title, subject, date, minutes, priority); dismiss() }
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

private struct PlannerPlusEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    let task: PlannerPlusTask
    let onSave: (String, String, Date, Int, Int) -> Void
    @State private var title: String
    @State private var subject: String
    @State private var date: Date
    @State private var minutes: Int
    @State private var priority: Int

    init(task: PlannerPlusTask, onSave: @escaping (String, String, Date, Int, Int) -> Void) {
        self.task = task
        self.onSave = onSave
        _title = State(initialValue: task.title)
        _subject = State(initialValue: task.subject)
        _date = State(initialValue: task.dueDate)
        _minutes = State(initialValue: task.minutes)
        _priority = State(initialValue: task.priority)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Задача") {
                    TextField("Название", text: $title)
                    Picker("Предмет / категория", selection: $subject) {
                        ForEach(["Домашнее задание", "Математика", "Физика", "История", "Английский", "Подготовка к экзамену", "Личное"], id: \.self) { Text($0) }
                    }
                }
                Section("План") {
                    DatePicker("Срок", selection: $date, displayedComponents: .date)
                    Stepper("Длительность: \(minutes) мин", value: $minutes, in: 5...300, step: 5)
                    Picker("Приоритет", selection: $priority) {
                        Text("Обычный").tag(1)
                        Text("Средний").tag(2)
                        Text("Высокий").tag(3)
                    }
                }
            }
            .navigationTitle("Изменить задачу")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        onSave(title, subject, date, minutes, priority)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

// MARK: - Лаборатория с визуальными моделями

private enum ScienceModel: String, CaseIterable, Identifiable {
    case projectile = "Движение тела"
    case wave = "Волны"
    case circuit = "Электрическая цепь"
    case optics = "Оптика"
    case spring = "Пружинный маятник"
    case thermal = "Нагревание"
    case freefall = "Свободное падение"
    case newton = "Второй закон Ньютона"
    case pressure = "Давление"
    case magnetism = "Магнитное поле"
    var id: String { rawValue }
}

struct ScienceSimulationCenterView: View {
    @AppStorage("schoolplanner.science.model.v2") private var modelRaw = ScienceModel.projectile.rawValue
    @AppStorage("schoolplanner.science.first.v2") private var first = 12.0
    @AppStorage("schoolplanner.science.second.v2") private var second = 45.0
    @AppStorage("schoolplanner.science.third.v2") private var third = 2.0

    private var model: ScienceModel { ScienceModel(rawValue: modelRaw) ?? .projectile }

    private var output: (String, String) {
        switch model {
        case .projectile:
            let v = first, angle = second * .pi / 180
            let range = v * v * sin(2 * angle) / 9.81
            let height = v * v * pow(sin(angle), 2) / (2 * 9.81)
            return ("Дальность: \(range.formatted(.number.precision(.fractionLength(2)))) м",
                    "Максимальная высота: \(height.formatted(.number.precision(.fractionLength(2)))) м · без сопротивления воздуха")
        case .wave:
            return ("Частота: \(first.formatted(.number.precision(.fractionLength(1)))) Гц",
                    "Период: \((1 / max(first, 0.01)).formatted(.number.precision(.fractionLength(3)))) с · длина волны при скорости \(second.formatted(.number.precision(.fractionLength(1)))) м/с: \((second / max(first, 0.01)).formatted(.number.precision(.fractionLength(2)))) м")
        case .circuit:
            let current = first / max(second, 0.1)
            return ("Ток: \(current.formatted(.number.precision(.fractionLength(3)))) А",
                    "Мощность: \((first * current).formatted(.number.precision(.fractionLength(2)))) Вт · закон Ома I = U/R")
        case .optics:
            let f = max(first, 0.1), d = max(second, f + 0.1)
            let image = 1 / (1 / f - 1 / d)
            return ("Фокусное расстояние: \(f.formatted(.number.precision(.fractionLength(2)))) см",
                    "Расстояние до изображения: \(image.formatted(.number.precision(.fractionLength(2)))) см · тонкая линза")
        case .spring:
            let period = 2 * Double.pi * sqrt(first / max(second, 0.01))
            return ("Период: \(period.formatted(.number.precision(.fractionLength(3)))) с",
                    "Частота: \((1 / period).formatted(.number.precision(.fractionLength(3)))) Гц · T = 2π√(m/k)")
        case .thermal:
            let energy = first * second * third
            return ("Количество теплоты: \(energy.formatted(.number.precision(.fractionLength(1)))) Дж",
                    "Q = cmΔT · масса \(first) кг, c = \(second) Дж/(кг·°C), ΔT = \(third) °C")
        case .freefall:
            let velocity = 9.81 * first
            let distance = 0.5 * 9.81 * first * first
            return ("Скорость: \(velocity.formatted(.number.precision(.fractionLength(2)))) м/с", "Путь: \(distance.formatted(.number.precision(.fractionLength(2)))) м · v = gt, h = gt²/2")
        case .newton:
            return ("Сила: \((first * second).formatted(.number.precision(.fractionLength(2)))) Н", "F = ma · масса \(first) кг, ускорение \(second) м/с²")
        case .pressure:
            return ("Давление: \((first / max(second, 0.001)).formatted(.number.precision(.fractionLength(2)))) Па", "p = F/S · сила \(first) Н, площадь \(second) м²")
        case .magnetism:
            return ("Сила Ампера: \((0.2 * first * second).formatted(.number.precision(.fractionLength(3)))) Н", "F = BIl · B = \(first) Тл, I = \(second) А, l = 0,2 м")
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    HStack {
                        Picker("Модель", selection: $modelRaw) {
                            ForEach(ScienceModel.allCases) { Text($0.rawValue).tag($0.rawValue) }
                        }.pickerStyle(.menu)
                        Spacer()
                        Button("Сбросить") { resetParameters() }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.cyan)
                    }
                    .padding(13)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 15))
                    simulationVisual
                        .frame(height: 190)
                        .frame(maxWidth: .infinity)
                        .padding(12)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                    controls
                    VStack(alignment: .leading, spacing: 7) {
                        Label("Результат модели", systemImage: "function").font(.headline)
                        Text(output.0).font(.title2.bold()).foregroundStyle(.cyan)
                        Text(output.1).font(.subheadline).foregroundStyle(.secondary)
                    }.padding(15).frame(maxWidth: .infinity, alignment: .leading)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                    VStack(alignment: .leading, spacing: 9) {
                        Label("Полная лаборатория", systemImage: "atom")
                            .font(.headline)
                        Text("Дополнительные эксперименты по механике, электричеству, тепловым явлениям, оптике, магнитному полю и химии.")
                            .font(.caption).foregroundStyle(.secondary)
                        NavigationLink {
                            PhysicsLabView()
                        } label: {
                            Label("Все эксперименты по физике", systemImage: "waveform.path.ecg")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent).tint(.cyan)
                        NavigationLink {
                            ChemistrySimulationView()
                        } label: {
                            Label("Химическая лаборатория", systemImage: "testtube.2")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(14)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                    Text("Модель учебная: она показывает зависимость величин и не заменяет экспериментальные измерения. Изменяй параметры и наблюдай, как меняется результат.")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(16)
            }
            .background(BackgroundView())
            .navigationTitle("Интерактивная лаборатория")
            .onChange(of: modelRaw) { _, _ in resetParameters() }
        }
    }

    @ViewBuilder private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch model {
            case .projectile:
                slider("Начальная скорость", value: $first, range: 1...40, unit: "м/с")
                slider("Угол", value: $second, range: 5...85, unit: "°")
            case .wave:
                slider("Частота", value: $first, range: 0.5...20, unit: "Гц")
                slider("Скорость волны", value: $second, range: 1...100, unit: "м/с")
            case .circuit:
                slider("Напряжение", value: $first, range: 1...24, unit: "В")
                slider("Сопротивление", value: $second, range: 1...100, unit: "Ом")
            case .optics:
                slider("Фокусное расстояние", value: $first, range: 2...30, unit: "см")
                slider("Расстояние до предмета", value: $second, range: 3...100, unit: "см")
            case .spring:
                slider("Масса", value: $first, range: 0.1...5, unit: "кг")
                slider("Жёсткость", value: $second, range: 1...100, unit: "Н/м")
            case .thermal:
                slider("Масса", value: $first, range: 0.1...5, unit: "кг")
                slider("Удельная теплоёмкость", value: $second, range: 100...5000, unit: "Дж/(кг·°C)")
                slider("Изменение температуры", value: $third, range: 1...100, unit: "°C")
            case .freefall:
                slider("Время падения", value: $first, range: 0.1...10, unit: "с")
            case .newton:
                slider("Масса", value: $first, range: 0.1...100, unit: "кг")
                slider("Ускорение", value: $second, range: 0.1...20, unit: "м/с²")
            case .pressure:
                slider("Сила давления", value: $first, range: 1...1000, unit: "Н")
                slider("Площадь", value: $second, range: 0.001...2, unit: "м²")
            case .magnetism:
                slider("Магнитная индукция", value: $first, range: 0.01...2, unit: "Тл")
                slider("Сила тока", value: $second, range: 0.1...20, unit: "А")
            }
        }.padding(14).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
    }

    private func resetParameters() {
        switch model {
        case .projectile: first = 12; second = 45; third = 2
        case .wave: first = 5; second = 30; third = 2
        case .circuit: first = 12; second = 10; third = 2
        case .optics: first = 10; second = 30; third = 2
        case .spring: first = 1; second = 20; third = 2
        case .thermal: first = 1; second = 4200; third = 20
        case .freefall: first = 2; second = 45; third = 2
        case .newton: first = 5; second = 2; third = 2
        case .pressure: first = 100; second = 0.1; third = 2
        case .magnetism: first = 0.5; second = 2; third = 2
        }
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { Text(title).font(.subheadline.weight(.medium)); Spacer(); Text("\(value.wrappedValue.formatted(.number.precision(.fractionLength(1)))) \(unit)").font(.caption.monospacedDigit()).foregroundStyle(.cyan) }
            Slider(value: value, in: range)
        }
    }

    @ViewBuilder private var simulationVisual: some View {
        switch model {
        case .wave:
            GeometryReader { geo in
                Path { p in
                    for x in stride(from: 0.0, through: Double(geo.size.width), by: 2) {
                        let y = Double(geo.size.height / 2) + sin(x / 22 * first / 4) * 42
                        if x == 0 { p.move(to: CGPoint(x: CGFloat(x), y: CGFloat(y))) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                    }
                }.stroke(.cyan, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
        case .circuit:
            VStack(spacing: 8) {
                HStack { Image(systemName: "battery.100"); Rectangle().frame(height: 2); Image(systemName: "resistor"); Rectangle().frame(height: 2); Image(systemName: "lightbulb.fill") }
                Text("\(first.formatted(.number.precision(.fractionLength(1)))) В → \((first / max(second, 0.1)).formatted(.number.precision(.fractionLength(2)))) А")
                    .font(.headline.monospacedDigit()).foregroundStyle(.cyan)
            }.padding()
        case .freefall:
            GeometryReader { geo in
                ZStack(alignment: .bottom) {
                    Rectangle().fill(.secondary.opacity(0.18)).frame(height: 2)
                    Circle().fill(.orange).frame(width: 24, height: 24)
                        .offset(y: -min(geo.size.height - 30, CGFloat(4.905 * first * first) * 2))
                    Image(systemName: "arrow.down").font(.title2.bold()).foregroundStyle(.cyan).offset(x: geo.size.width * 0.28, y: -12)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case .newton:
            HStack(spacing: 18) {
                Image(systemName: "shippingbox.fill").font(.system(size: 46)).foregroundStyle(.cyan)
                Image(systemName: "arrow.right").font(.system(size: 30, weight: .bold)).foregroundStyle(.orange)
                Text("\(Int(first)) кг").font(.headline.monospacedDigit())
            }
        case .pressure:
            VStack(spacing: 8) {
                Image(systemName: "arrow.down.to.line").font(.system(size: 42, weight: .bold)).foregroundStyle(.orange)
                RoundedRectangle(cornerRadius: 8).fill(.cyan.gradient).frame(width: 110, height: 35)
                Text("Сила распределяется по площади опоры").font(.caption).foregroundStyle(.secondary)
            }
        case .magnetism:
            HStack(spacing: 14) {
                Image(systemName: "magnet.fill").font(.system(size: 42)).foregroundStyle(.pink)
                Image(systemName: "arrow.left.arrow.right").font(.title2).foregroundStyle(.cyan)
                Image(systemName: "bolt.fill").font(.system(size: 38)).foregroundStyle(.orange)
            }
        case .optics:
            GeometryReader { geo in
                ZStack {
                    Rectangle().fill(.secondary.opacity(0.25)).frame(height: 1)
                    Circle().fill(.cyan).frame(width: 8, height: 8).offset(x: -geo.size.width * 0.3)
                    Ellipse().stroke(.cyan, lineWidth: 3).frame(width: 18, height: 100)
                    Image(systemName: "arrow.up").font(.title).foregroundStyle(.orange).offset(x: geo.size.width * 0.3, y: -25)
                }
            }
        default:
            GeometryReader { geo in
                Path { p in
                    p.move(to: CGPoint(x: 12, y: geo.size.height - 15))
                    p.addQuadCurve(to: CGPoint(x: geo.size.width - 12, y: geo.size.height - 15),
                                   control: CGPoint(x: geo.size.width * 0.5, y: 8))
                }.stroke(.cyan, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: model == .projectile ? [] : [7, 5]))
                Circle().fill(.orange).frame(width: 12, height: 12).offset(x: -geo.size.width * 0.25, y: -geo.size.height * 0.18)
            }
        }
    }
}

// MARK: - Исследователь космоса: сравнение планет и миссии

private struct KeplerOrbitSimulatorView: View {
    @Binding var radiusAU: Double
    @Binding var centralMassSolar: Double
    @Binding var isRunning: Bool

    private var safeRadiusAU: Double {
        radiusAU.isFinite ? min(8.0, max(0.4, radiusAU)) : 1.0
    }

    private var safeCentralMass: Double {
        centralMassSolar.isFinite ? min(2.0, max(0.5, centralMassSolar)) : 1.0
    }

    private var periodYears: Double {
        sqrt(pow(safeRadiusAU, 3) / safeCentralMass)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Симулятор орбиты: третий закон Кеплера", systemImage: "globe")
                .font(.headline)
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isRunning)) { timeline in
                let phase = timeline.date.timeIntervalSinceReferenceDate * (0.55 / max(periodYears, 0.15))
                GeometryReader { proxy in
                    let side = min(proxy.size.width, 250)
                    let orbit = side * CGFloat(0.16 + 0.03 * safeRadiusAU)
                    let angle = phase.truncatingRemainder(dividingBy: 2 * Double.pi)
                    ZStack {
                        Circle().stroke(Color.cyan.opacity(0.38), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
                            .frame(width: orbit * 2, height: orbit * 2)
                        Circle().fill(Color.orange).frame(width: 28, height: 28)
                            .shadow(color: .orange.opacity(0.65), radius: 12)
                        Circle().fill(Color.cyan).frame(width: 13, height: 13)
                            .offset(x: orbit * CGFloat(cos(angle)), y: orbit * CGFloat(sin(angle)))
                            .shadow(color: .cyan.opacity(0.8), radius: 8)
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }
                .frame(height: 230)
            }
            HStack {
                Text("Орбитальный радиус")
                Spacer()
                Text("\(safeRadiusAU.formatted(.number.precision(.fractionLength(2)))) а.е.")
                    .monospacedDigit().foregroundStyle(.cyan)
            }.font(.caption.weight(.medium))
            Slider(value: Binding(get: { safeRadiusAU }, set: { radiusAU = $0 }), in: 0.4...8, step: 0.1).tint(.cyan)
            HStack {
                Text("Масса центральной звезды")
                Spacer()
                Text("\(safeCentralMass.formatted(.number.precision(.fractionLength(2)))) M☉")
                    .monospacedDigit().foregroundStyle(.cyan)
            }.font(.caption.weight(.medium))
            Slider(value: Binding(get: { safeCentralMass }, set: { centralMassSolar = $0 }), in: 0.5...2.0, step: 0.05).tint(.orange)
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Орбитальный период").font(.caption).foregroundStyle(.secondary)
                    Text("\(periodYears.formatted(.number.precision(.fractionLength(2)))) земных лет")
                        .font(.title3.bold().monospacedDigit())
                }
                Spacer()
                Button {
                    isRunning.toggle()
                } label: {
                    Label(isRunning ? "Пауза" : "Пуск", systemImage: isRunning ? "pause.fill" : "play.fill")
                }.buttonStyle(.bordered)
            }
            Text("T² = a³ / M. Здесь T — период в земных годах, a — большая полуось в астрономических единицах, M — масса звезды в массах Солнца. Круговая орбита показана для наглядности.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(15)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
    }
}


private struct SpaceBody: Identifiable {
    let name: String
    let type: String
    let diameter: Double
    let gravity: Double
    let dayHours: Double
    let yearDays: Double
    let temperature: String
    var id: String { name }
}

struct SpaceMissionCenterView: View {
    @State private var selected = 2
    @State private var compare = 3
    @AppStorage("schoolplanner.space.orbit.radiusAU.v1") private var orbitRadius = 1.0
    @AppStorage("schoolplanner.space.orbit.centralMass.v1") private var centralMass = 1.0
    @AppStorage("schoolplanner.space.orbit.running.v1") private var orbitRunning = true
    private let bodies = [
        SpaceBody(name: "Меркурий", type: "Каменистая планета", diameter: 4879, gravity: 3.70, dayHours: 1407.6, yearDays: 88, temperature: "−180…430 °C"),
        SpaceBody(name: "Венера", type: "Каменистая планета", diameter: 12104, gravity: 8.87, dayHours: 5832.5, yearDays: 224.7, temperature: "около 465 °C"),
        SpaceBody(name: "Земля", type: "Каменистая планета", diameter: 12742, gravity: 9.81, dayHours: 24, yearDays: 365.25, temperature: "средняя около 15 °C"),
        SpaceBody(name: "Марс", type: "Каменистая планета", diameter: 6779, gravity: 3.71, dayHours: 24.6, yearDays: 687, temperature: "средняя около −63 °C"),
        SpaceBody(name: "Юпитер", type: "Газовый гигант", diameter: 139820, gravity: 24.79, dayHours: 9.9, yearDays: 4333, temperature: "облака около −110 °C"),
        SpaceBody(name: "Сатурн", type: "Газовый гигант", diameter: 116460, gravity: 10.44, dayHours: 10.7, yearDays: 10759, temperature: "облака около −140 °C"),
        SpaceBody(name: "Уран", type: "Ледяной гигант", diameter: 50724, gravity: 8.69, dayHours: 17.2, yearDays: 30687, temperature: "около −195 °C"),
        SpaceBody(name: "Нептун", type: "Ледяной гигант", diameter: 49244, gravity: 11.15, dayHours: 16.1, yearDays: 60190, temperature: "около −200 °C")
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    Text("Сравнивай параметры планет и смотри, как отличаются условия на их поверхности.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Picker("Планета", selection: $selected) {
                        ForEach(bodies.indices, id: \.self) { i in Text(bodies[i].name).tag(i) }
                    }.pickerStyle(.menu)
                    planetCard(bodies[selected])
                    VStack(alignment: .leading, spacing: 9) {
                        Label("Сравнение двух миров", systemImage: "arrow.left.arrow.right").font(.headline)
                        Picker("Сравнить с", selection: $compare) {
                            ForEach(bodies.indices, id: \.self) { i in Text(bodies[i].name).tag(i) }
                        }.pickerStyle(.menu)
                        comparison("Диаметр", bodies[selected].diameter, bodies[compare].diameter, "км")
                        comparison("Ускорение свободного падения", bodies[selected].gravity, bodies[compare].gravity, "м/с²")
                        comparison("Длительность года", bodies[selected].yearDays, bodies[compare].yearDays, "сут.")
                        comparison("Продолжительность суток", bodies[selected].dayHours, bodies[compare].dayHours, "ч")
                    }.padding(15).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                    KeplerOrbitSimulatorView(
                        radiusAU: $orbitRadius,
                        centralMassSolar: $centralMass,
                        isRunning: $orbitRunning
                    )
                    VStack(alignment: .leading, spacing: 9) {
                        Label("Исследовательские миссии", systemImage: "antenna.radiowaves.left.and.right").font(.headline)
                        mission("Voyager 1", "Исследует межзвёздное пространство после пролёта внешних планет.")
                        mission("Juno", "Изучает атмосферу, магнитное поле и внутреннее строение Юпитера.")
                        mission("Perseverance", "Исследует Марс и собирает образцы для будущих программ доставки.")
                        mission("DART", "Проверил возможность изменения орбиты небольшого астероида.")
                        mission("Cassini–Huygens", "Исследовал Сатурн, его кольца и спутники; аппарат Huygens совершил посадку на Титан.")
                        mission("New Horizons", "Впервые подробно исследовал Плутон и продолжил изучение объектов пояса Койпера.")
                        mission("OSIRIS-REx", "Доставил на Землю образец вещества астероида Бенну для лабораторного исследования.")
                    }.padding(15).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                }.padding(16)
            }
            .background(BackgroundView())
            .navigationTitle("Космос и миссии")
        }
    }

    private func planetCard(_ p: SpaceBody) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Circle().fill(p.name == "Марс" ? .orange : p.name == "Земля" ? .cyan : .indigo)
                    .frame(width: 44, height: 44).overlay(Image(systemName: "globe.americas.fill").foregroundStyle(.white))
                VStack(alignment: .leading) { Text(p.name).font(.title2.bold()); Text(p.type).font(.caption).foregroundStyle(.secondary) }
                Spacer()
            }
            Divider()
            row("Диаметр", "\(Int(p.diameter)) км")
            row("Гравитация", "\(p.gravity.formatted(.number.precision(.fractionLength(2)))) м/с²")
            row("Солнечные сутки", "\(p.dayHours.formatted(.number.precision(.fractionLength(1)))) ч")
            row("Орбитальный период", "\(p.yearDays.formatted(.number.precision(.fractionLength(1)))) суток")
            row("Температура", p.temperature)
        }.padding(16).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack { Text(title).foregroundStyle(.secondary); Spacer(); Text(value).fontWeight(.semibold).multilineTextAlignment(.trailing) }
            .font(.subheadline)
    }

    private func comparison(_ title: String, _ a: Double, _ b: Double, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            HStack { Text("\(bodies[selected].name): \(a.formatted(.number.precision(.fractionLength(2))))"); Spacer(); Text("\(bodies[compare].name): \(b.formatted(.number.precision(.fractionLength(2))))") }
                .font(.caption.weight(.medium).monospacedDigit())
            GeometryReader { geo in
                HStack(spacing: 2) {
                    RoundedRectangle(cornerRadius: 4).fill(.cyan).frame(width: geo.size.width * a / max(max(a, b), 0.0001))
                    RoundedRectangle(cornerRadius: 4).fill(.orange).frame(width: geo.size.width * b / max(max(a, b), 0.0001))
                }
            }.frame(height: 8)
            Text(unit).font(.caption2).foregroundStyle(.tertiary)
        }
    }

    private func mission(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.subheadline.bold())
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Центр повторения ошибок и аналитики

private struct ReviewTopic: Codable, Identifiable {
    var id: UUID
    var title: String
    var nextReviewDate: Date
    var intervalIndex: Int

    init(title: String) {
        id = UUID()
        self.title = title
        nextReviewDate = Calendar.current.startOfDay(for: Date())
        intervalIndex = 0
    }

    mutating func markReviewed() {
        let intervals = [1, 3, 7, 14, 30]
        let safeIndex = min(max(intervalIndex, 0), intervals.count - 1)
        let days = intervals[safeIndex]
        nextReviewDate = Calendar.current.date(byAdding: .day, value: days, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        intervalIndex = min(safeIndex + 1, intervals.count - 1)
    }
}

struct StudyReviewCenterView: View {
    @State private var topics: [ReviewTopic] = Self.loadTopics()
    @State private var draft = ""

    private var dueTopics: [ReviewTopic] {
        topics.filter { $0.nextReviewDate <= Calendar.current.startOfDay(for: Date()) }
    }

    private var upcomingTopics: [ReviewTopic] {
        topics.filter { $0.nextReviewDate > Calendar.current.startOfDay(for: Date()) }
            .sorted { $0.nextReviewDate < $1.nextReviewDate }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        reviewMetric("Всего тем", "\(topics.count)", "books.vertical")
                        reviewMetric("Пора повторить", "\(dueTopics.count)", "clock.badge.exclamationmark")
                    }
                    Text("После отметки о повторении следующая дата автоматически переносится по интервалам: 1, 3, 7, 14 и 30 дней.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Как работать с ошибкой") {
                    Text("1. Запиши тему или правило, в котором возникла ошибка.")
                    Text("2. Укажи, какое действие было пропущено.")
                    Text("3. Реши похожий пример без подсказки.")
                    Text("4. Повторяй тему по предложенному расписанию.")
                }
                Section("Пора повторить") {
                    if dueTopics.isEmpty {
                        ContentUnavailableView("На сегодня всё повторено", systemImage: "checkmark.seal", description: Text("Добавленные темы появятся здесь в день повторения."))
                    } else {
                        ForEach(dueTopics) { topic in
                            reviewTopicRow(topic, due: true)
                        }
                    }
                }
                Section("Следующие повторения") {
                    if upcomingTopics.isEmpty {
                        Text("Будущих повторений пока нет.").foregroundStyle(.secondary)
                    } else {
                        ForEach(upcomingTopics) { topic in
                            reviewTopicRow(topic, due: false)
                        }
                    }
                }
                Section("Добавить сложную тему") {
                    HStack {
                        TextField("Например: квадратные уравнения", text: $draft)
                        Button("Добавить") {
                            let clean = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty else { return }
                            topics.insert(ReviewTopic(title: clean), at: 0)
                            draft = ""
                            save()
                        }
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(BackgroundView())
            .navigationTitle("Повторение ошибок")
        }
    }

    private func reviewTopicRow(_ topic: ReviewTopic, due: Bool) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(topic.title).font(.headline)
            Text(due ? "Срок повторения наступил" : "Следующий раз: \(topic.nextReviewDate.formatted(date: .abbreviated, time: .omitted))")
                .font(.caption).foregroundStyle(due ? Color.orange : Color.secondary)
            HStack {
                if due {
                    Button {
                        guard let index = topics.firstIndex(where: { $0.id == topic.id }) else { return }
                        topics[index].markReviewed()
                        save()
                    } label: {
                        Label("Повторил", systemImage: "checkmark")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.cyan)
                }
                Spacer()
                Button(role: .destructive) {
                    topics.removeAll { $0.id == topic.id }
                    save()
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 3)
    }

    private func reviewMetric(_ title: String, _ value: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(title, systemImage: symbol).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title2.bold().monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 13))
    }

    private static func loadTopics() -> [ReviewTopic] {
        let key = "schoolplanner.reviewTopics.v2"
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([ReviewTopic].self, from: data) {
            return saved.compactMap { stored in
                let title = stored.title.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty else { return nil }
                var topic = stored
                topic.title = title
                topic.intervalIndex = min(max(topic.intervalIndex, 0), 4)
                if !topic.nextReviewDate.timeIntervalSince1970.isFinite {
                    topic.nextReviewDate = Calendar.current.startOfDay(for: Date())
                }
                return topic
            }
        }
        let legacy = UserDefaults.standard.stringArray(forKey: "schoolplanner.reviewNotes.v1") ?? []
        let migrated = legacy.map { ReviewTopic(title: $0) }
        if !migrated.isEmpty, let data = try? JSONEncoder().encode(migrated) {
            UserDefaults.standard.set(data, forKey: key)
        }
        return migrated
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(topics) else { return }
        UserDefaults.standard.set(data, forKey: "schoolplanner.reviewTopics.v2")
    }
}


struct TodayPlannerPlusCard: View {
    @ObservedObject private var store = PlannerPlusStore.shared

    var body: some View {
        NavigationLink { PlannerPlusView() } label: {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Label("План задач", systemImage: "checklist").font(.headline)
                    Spacer()
                    Text("\(store.openTasks.count) активных").font(.caption).foregroundStyle(.secondary)
                }
                if store.openTasks.isEmpty {
                    Text("Нет активных задач. Можно добавить подготовку к уроку или домашнее задание.")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else {
                    ForEach(Array(store.openTasks.prefix(3))) { task in
                        HStack(spacing: 8) {
                            Circle().fill(task.priority == 3 ? .orange : .cyan).frame(width: 7, height: 7)
                            Text(task.title).font(.subheadline).lineLimit(1)
                            Spacer()
                            Text(task.dueDate.formatted(date: .abbreviated, time: .omitted))
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(15)
            .liquidGlassSurface(cornerRadius: 18, tint: .cyan)
        }
        .buttonStyle(PressScaleButtonStyle())
    }
}
