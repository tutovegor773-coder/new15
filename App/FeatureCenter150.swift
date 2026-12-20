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

    static let all: [SP150Feature] = {
        var result: [SP150Feature] = []
        for (group, icon, titles) in groups {
            for title in titles {
                let id = result.count + 1
                result.append(SP150Feature(id: id, group: group, title: title,
                    summary: "Практический инструмент «\(title.lowercased())» — короткий сценарий с понятным результатом, заметкой и отметкой выполнения.",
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
    @State private var selectedGroup = "Все"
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
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Центр возможностей")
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

private struct SP150DetailView: View {
    let item: SP150Feature
    let isFavorite: Bool
    let isCompleted: Bool
    let toggleFavorite: () -> Void
    let toggleCompleted: () -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("sp150.notes") private var notesRaw = ""
    @State private var note = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Инструмент") {
                    Label(item.title, systemImage: item.icon).font(.headline)
                    Text(item.summary)
                    Text("Разбей работу на небольшой шаг, выполни его и зафиксируй результат. При необходимости сохрани заметку ниже.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Section("Мой результат") {
                    TextEditor(text: $note).frame(minHeight: 110)
                    Button("Сохранить заметку") {
                        var store = decodeNotes()
                        store[item.id] = note
                        if let data = try? JSONEncoder().encode(store) { notesRaw = data.base64EncodedString() }
                    }
                }
                Section {
                    Button { toggleFavorite() } label: {
                        Label(isFavorite ? "Убрать из избранного" : "Добавить в избранное", systemImage: isFavorite ? "star.slash" : "star")
                    }
                    Button { toggleCompleted() } label: {
                        Label(isCompleted ? "Снять отметку выполнения" : "Отметить выполненным", systemImage: isCompleted ? "arrow.uturn.backward" : "checkmark.circle")
                    }
                }
            }
            .navigationTitle("Инструмент \(item.id)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Готово") { dismiss() } } }
            .onAppear { note = decodeNotes()[item.id] ?? "" }
        }
    }

    private func decodeNotes() -> [Int: String] {
        guard let data = Data(base64Encoded: notesRaw), let value = try? JSONDecoder().decode([Int: String].self, from: data) else { return [:] }
        return value
    }
}
