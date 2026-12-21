import SwiftUI

// A searchable, persistent library of 150 distinct study and planning workflows.
private struct SP150Feature: Identifiable, Hashable {
    let id: Int
    let group: String
    let title: String
    let summary: String
    let icon: String
}

private enum SP150Catalog {
    static let groups: [(String, String, [String])] = [
        ("Учёба", "book.fill", [
            "План занятия на 25 минут","Разбор сложной темы","Карточки активного вспоминания","Повторение по интервалам","Проверка понимания темы",
            "Конспект по структуре Cornell","Карта понятий","Список ключевых терминов","Объясни тему простыми словами","Самопроверка без подсказок",
            "Подготовка вопросов учителю","Разбор типичной ошибки","Сравнение двух понятий","Мини-экзамен по теме","Итог занятия"
        ]),
        ("Экзамены", "graduationcap.fill", [
            "План подготовки к ОГЭ","План подготовки к ЕГЭ","Разбор демоверсии","Тренировка по таймеру","Журнал ошибок экзамена",
            "Повторение трудных заданий","Проверка распределения времени","Тренировка краткого ответа","План развёрнутого ответа","Подготовка к устной части",
            "Список тем для повторения","Контроль готовности по предмету","Разбор критериев оценивания","Тренировка без подсказок","Итоги пробного экзамена"
        ]),
        ("Математика", "function", [
            "Тренажёр вычислений","Проверка порядка действий","Разбор уравнения по шагам","Тренировка дробей","Тренировка процентов",
            "Геометрический чертёж-план","Справочник формул","Таблица значений функции","Исследование графика","Тригонометрическая шпаргалка",
            "Тренировка преобразований","Проверка единиц измерения","Задача обратным ходом","Оценка правдоподобия ответа","Коллекция типовых методов"
        ]),
        ("Естественные науки", "atom", [
            "Физический разбор задачи","Таблица физических величин","Перевод в СИ","Проверка размерности","План лабораторной работы",
            "Гипотеза и эксперимент","Таблица наблюдений","Разбор графика","Схема биологического процесса","Карточки по химическим элементам",
            "Тренировка химических формул","Балансировка уравнений","Причина и следствие","Научный словарь","Объяснение явления на примере"
        ]),
        ("Языки", "character.book.closed.fill", [
            "Словарь новых слов","Повторение слов по карточкам","Тренировка неправильных глаголов","Конструктор предложений","Практика времён",
            "Мини-диктант","Проверка орфографии","План устного ответа","Тренировка аудирования","Тренировка чтения",
            "Шаблон письма","Тренировка связок в эссе","Синонимы и антонимы","Разбор грамматической ошибки","Ежедневная языковая заметка"
        ]),
        ("История и общество", "globe.europe.africa.fill", [
            "Хронологическая лента","Карточки исторических дат","Причины и последствия события","Сравнение исторических эпох","Портрет исторической личности",
            "Разбор исторического источника","Историческая карта понятий","Термины обществознания","Сравнение социальных институтов","Экономические понятия",
            "Правовые понятия","Аргумент и пример","План ответа по обществознанию","Проверка хронологии","Связь события с контекстом"
        ]),
        ("Планирование", "calendar", [
            "План дня по приоритетам","План недели","Матрица срочности и важности","Разделение большой задачи","Оценка времени на задачу",
            "Буфер между занятиями","Подготовка к завтрашнему дню","Список дел на выходные","Контроль дедлайнов","План свободного времени",
            "Перенос незавершённых дел","Цель недели","Цель месяца","Итоги дня","Еженедельный обзор"
        ]),
        ("Память и концентрация", "brain.head.profile", [
            "Фокус-сессия","Тихий режим занятия","Пауза для перезагрузки","Техника одного дела","Устранение отвлечений",
            "Повторение перед сном","Утреннее вспоминание","Тренировка концентрации","Метод Фейнмана","Проверка долговременной памяти",
            "Сессия без переключений","План короткого перерыва","Разминка перед учёбой","Рефлексия после занятия","Личный набор подсказок"
        ]),
        ("Шахматы", "chess.king.fill", [
            "Разбор последней партии","Дневник шахматных ошибок","Тренировка тактики","Поиск лучшего хода","Проверка безопасности короля",
            "Контроль центра","Развитие фигур","Тренировка эндшпиля","Повторение дебюта","План на партию",
            "Анализ упущенной возможности","Тактический мотив дня","Тренировка расчёта вариантов","Оценка позиции","Итог шахматной сессии"
        ]),
        ("Личное пространство", "sparkles", [
            "Банк идей","Лист достижений","Дневник благодарности","Коллекция полезных ссылок","Список вопросов на потом",
            "Личный глоссарий","Цифровая уборка заметок","Архив завершённых целей","Мои учебные открытия","Список книг и материалов",
            "План полезной привычки","Отслеживание привычки","Маленькая победа дня","Идеи для проекта","Месячная рефлексия"
        ])
    ]

    static func summary(for group: String, title: String) -> String {
        switch group {
        case "Учёба": return "Разбери тему «\(title)»: сформулируй главную мысль, проверь понимание и сохрани собственное объяснение."
        case "Экзамены": return "Используй «\(title)» для подготовки: зафиксируй предмет, трудные задания, срок и следующий шаг."
        case "Математика": return "Практика «\(title)»: запиши условие, выбери математический метод, проверь вычисления и сохрани решение."
        case "Естественные науки": return "Научный инструмент «\(title)»: укажи величины, единицы, формулу или наблюдение и сформулируй вывод."
        case "Языки": return "Языковая практика «\(title)»: добавь слово или конструкцию, перевод, пример и собственный вариант."
        case "История и общество": return "Разбор «\(title)»: свяжи событие или понятие с датой, причинами, последствиями и аргументом."
        case "Планирование": return "Организуй «\(title)»: запиши задачу, срок, приоритет, длительность и конкретный следующий шаг."
        case "Память и концентрация": return "Инструмент «\(title)»: выбери длительность, цель занятия и способ проверить результат."
        case "Шахматы": return "Шахматная работа «\(title)»: зафиксируй позицию, план, ключевой ход и вывод для следующей партии."
        default: return "Личное пространство «\(title)»: запиши идею, привычку или наблюдение и определи небольшой следующий шаг."
        }
    }

    static let all: [SP150Feature] = {
        var result: [SP150Feature] = []
        for (group, icon, titles) in groups {
            for title in titles {
                let id = result.count + 1
                result.append(SP150Feature(id: id, group: group, title: title,
                    summary: summary(for: group, title: title),
                    icon: icon))
            }
        }
        return result
    }()
}

struct FeatureCenter150View: View {
    @AppStorage("sp150.favorites") private var favoritesRaw = ""
    @AppStorage("sp150.completed") private var completedRaw = ""
    @State private var search = ""
    @State private var selectedGroup: String

    init(initialGroup: String? = nil) {
        _selectedGroup = State(initialValue: initialGroup ?? "Все")
    }
    @State private var selected: SP150Feature?
    @State private var showOnlyFavorites = false

    private var favorites: Set<Int> { Set(favoritesRaw.split(separator: ",").compactMap { Int($0) }) }
    private var completed: Set<Int> { Set(completedRaw.split(separator: ",").compactMap { Int($0) }) }
    private var filtered: [SP150Feature] {
        SP150Catalog.all.filter { item in
            (selectedGroup == "Все" || item.group == selectedGroup) &&
            (!showOnlyFavorites || favorites.contains(item.id)) &&
            (search.isEmpty || item.title.localizedCaseInsensitiveContains(search) || item.group.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("150 возможностей").font(.largeTitle.bold())
                    Text("Практические сценарии для учёбы, экзаменов, планирования и шахмат.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    ProgressView(value: Double(completed.count), total: 150)
                    Text("\(completed.count) из 150 отмечено выполненными · \(favorites.count) в избранном")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(16).liquidGlassSurface(cornerRadius: 20, tint: Color(red: 0.48, green: 0.68, blue: 1.0))

                TextField("Найти инструмент…", text: $search)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .liquidGlassSurface(cornerRadius: 14)
                Toggle("Только избранное", isOn: $showOnlyFavorites)
                    .font(.subheadline)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        groupChip("Все")
                        ForEach(SP150Catalog.groups.map { $0.0 }, id: \.self) { groupChip($0) }
                    }
                }
                LazyVStack(spacing: 10) {
                    ForEach(filtered) { item in
                        Button { selected = item } label: {
                            HStack(spacing: 12) {
                                Image(systemName: item.icon).font(.title3).foregroundStyle(.tint)
                                    .frame(width: 42, height: 42).background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.title).font(.headline).foregroundStyle(.primary)
                                    Text(item.group).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if completed.contains(item.id) { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                                if favorites.contains(item.id) { Image(systemName: "star.fill").foregroundStyle(.yellow) }
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }
                            .padding(12).liquidGlassSurface(cornerRadius: 16, tint: Color.accentColor)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
        }
        .background(BackgroundView())
        .navigationTitle(selectedGroup == "Все" ? "150 возможностей" : selectedGroup)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selected) { item in
            SP150DetailView(item: item, isFavorite: favorites.contains(item.id), isCompleted: completed.contains(item.id),
                toggleFavorite: { toggle(item.id, in: favorites, key: true) },
                toggleCompleted: { toggle(item.id, in: completed, key: false) })
        }
    }

    @ViewBuilder private func groupChip(_ name: String) -> some View {
        Button { selectedGroup = name } label: {
            Text(name).font(.caption.weight(.semibold)).padding(.horizontal, 12).padding(.vertical, 8)
                .background(selectedGroup == name ? Color.accentColor.opacity(0.88) : Color.clear, in: Capsule())
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(selectedGroup == name ? 0.42 : 0.18), lineWidth: 0.8))
                .foregroundStyle(selectedGroup == name ? Color.white : Color.primary)
        }
    }

    private func toggle(_ id: Int, in set: Set<Int>, key: Bool) {
        var next = set
        if next.contains(id) { next.remove(id) } else { next.insert(id) }
        let value = next.sorted().map(String.init).joined(separator: ",")
        if key { favoritesRaw = value } else { completedRaw = value }
    }
}

struct FeatureCategoryLink: View {
    let group: String
    let title: String
    let icon: String
    let tint: Color

    var body: some View {
        NavigationLink {
            FeatureCenter150View(initialGroup: group)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .liquidGlassSurface(cornerRadius: 14, tint: tint)
        }
        .buttonStyle(.plain)
    }
}

private struct SP150DetailView: View {
    let item: SP150Feature
    let isFavorite: Bool
    let isCompleted: Bool
    let toggleFavorite: () -> Void
    let toggleCompleted: () -> Void
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var firstValue = ""
    @State private var secondValue = ""
    @State private var details = ""
    @State private var dueDate = Date()
    @State private var duration = 25
    @State private var priority = "Средний"
    @State private var saved = false

    private var prompts: (String, String, String) {
        switch item.group {
        case "Учёба": return ("Тема или предмет", "Главный вопрос для самопроверки", "Объяснение, пример и что нужно повторить")
        case "Экзамены": return ("Предмет или экзамен", "Сложные темы и задания", "План подготовки и результат тренировки")
        case "Математика": return ("Условие или выражение", "Формула или выбранный метод", "Ход решения, проверка и ответ")
        case "Естественные науки": return ("Явление или физическая величина", "Значение и единицы измерения", "Формула, наблюдение и вывод")
        case "Языки": return ("Слово, фраза или конструкция", "Перевод или правило", "Пример собственного употребления")
        case "История и общество": return ("Событие, личность или понятие", "Дата, эпоха или контекст", "Причины, последствия и аргумент")
        case "Планирование": return ("Задача или цель", "Ожидаемый результат", "Шаги выполнения и заметки")
        case "Память и концентрация": return ("Что нужно запомнить или сделать", "Метод концентрации или повторения", "Что получилось и что отвлекало")
        case "Шахматы": return ("Позиция, дебют или тема", "План или ключевой ход", "Разбор ошибки, варианта и вывода")
        default: return ("Идея, привычка или наблюдение", "Следующий небольшой шаг", "Личная запись и результат")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Инструмент") {
                    Label(item.title, systemImage: item.icon).font(.headline)
                    Text(item.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Section("Рабочая область") {
                    TextField(prompts.0, text: $firstValue)
                    TextField(prompts.1, text: $secondValue)
                    if item.group == "Планирование" || item.group == "Личное пространство" {
                        DatePicker("Дата или срок", selection: $dueDate, displayedComponents: .date)
                    }
                    if item.group == "Планирование" {
                        Picker("Приоритет", selection: $priority) {
                            Text("Низкий").tag("Низкий")
                            Text("Средний").tag("Средний")
                            Text("Высокий").tag("Высокий")
                        }
                    }
                    if item.group == "Планирование" || item.group == "Память и концентрация" {
                        Stepper("Длительность: \(duration) мин", value: $duration, in: 5...240, step: 5)
                    }
                    Text(prompts.2)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $details)
                        .frame(minHeight: 115)
                }

                if item.group != "Учёба" {
                    Section("Связанный раздел") {
                        relatedLink
                    }
                }

                Section("Мой результат") {
                    Button {
                        saveResult()
                    } label: {
                        Label(saved ? "Сохранено в заметки" : "Сохранить результат в заметки",
                              systemImage: saved ? "checkmark.circle.fill" : "note.text.badge.plus")
                    }
                    .disabled(firstValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                              secondValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                              details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                Section {
                    Button { toggleFavorite() } label: {
                        Label(isFavorite ? "Убрать из избранного" : "Добавить в избранное",
                              systemImage: isFavorite ? "star.slash" : "star")
                    }
                    Button { toggleCompleted() } label: {
                        Label(isCompleted ? "Снять отметку выполнения" : "Отметить выполненным",
                              systemImage: isCompleted ? "arrow.uturn.backward" : "checkmark.circle")
                    }
                }
            }
            .navigationTitle(item.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Готово") { dismiss() } } }
        }
    }

    @ViewBuilder private var relatedLink: some View {
        switch item.group {
        case "Экзамены":
            NavigationLink { ExamPrepView(subject: .math) } label: { Label("Открыть подготовку к ОГЭ и ЕГЭ", systemImage: "graduationcap") }
        case "Математика":
            NavigationLink { ExamPrepView(subject: .math) } label: { Label("Открыть задания по математике", systemImage: "function") }
        case "Естественные науки":
            NavigationLink { FormulasView() } label: { Label("Формулы и физический калькулятор", systemImage: "atom") }
        case "Языки":
            NavigationLink { GradeListView(subject: .english) } label: { Label("Открыть курс английского", systemImage: "character.book.closed") }
        case "История и общество":
            NavigationLink { HistoryConspectusView() } label: { Label("Исторические материалы", systemImage: "books.vertical") }
        case "Планирование":
            NavigationLink { WeekView() } label: { Label("Открыть расписание недели", systemImage: "calendar") }
        case "Память и концентрация":
            NavigationLink { FocusTimerView() } label: { Label("Открыть таймер концентрации", systemImage: "timer") }
        case "Шахматы":
            NavigationLink { ChessHomeView(isActive: true) } label: { Label("Открыть шахматы", systemImage: "crown") }
        case "Личное пространство":
            NavigationLink { NotesView() } label: { Label("Открыть заметки", systemImage: "note.text") }
        default:
            EmptyView()
        }
    }

    private func saveResult() {
        let p = prompts
        var lines = ["Инструмент: \(item.title)", "Раздел: \(item.group)"]
        if !firstValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("\(p.0): \(firstValue)")
        }
        if !secondValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("\(p.1): \(secondValue)")
        }
        if item.group == "Планирование" {
            lines.append("Срок: \(dueDate.formatted(date: .long, time: .omitted))")
            lines.append("Приоритет: \(priority)")
            lines.append("Плановое время: \(duration) минут")
        } else if item.group == "Память и концентрация" {
            lines.append("Длительность: \(duration) минут")
        } else if item.group == "Личное пространство" {
            lines.append("Дата: \(dueDate.formatted(date: .long, time: .omitted))")
        }
        if !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("\(p.2):\n\(details)")
        }
        model.data.notes.append(Note(title: item.title, text: lines.joined(separator: "\n"),
                                     date: item.group == "Планирование" ? dueDate : nil))
        saved = true
    }
}
