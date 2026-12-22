import SwiftUI

// A searchable, persistent library of 150 distinct study and planning workflows.
private struct SP150ExpressionEvaluator {
    private let characters: [Character]
    private var index = 0

    init(_ expression: String) {
        let normalized = expression
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "·", with: "*")
            .replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: ",", with: ".")
        characters = Array(normalized)
    }

    mutating func evaluate() -> Double? {
        guard let value = parseExpression() else { return nil }
        skipSpaces()
        return index == characters.count && value.isFinite ? value : nil
    }

    private mutating func parseExpression() -> Double? {
        guard var value = parseTerm() else { return nil }
        while true {
            skipSpaces()
            guard let op = current, op == "+" || op == "-" else { return value }
            index += 1
            guard let rhs = parseTerm() else { return nil }
            value = op == "+" ? value + rhs : value - rhs
        }
    }

    private mutating func parseTerm() -> Double? {
        guard var value = parseUnary() else { return nil }
        while true {
            skipSpaces()
            if let op = current, op == "*" || op == "/" {
                index += 1
                guard let rhs = parseUnary() else { return nil }
                if op == "/" {
                    guard rhs != 0 else { return nil }
                    value /= rhs
                } else {
                    value *= rhs
                }
                guard value.isFinite else { return nil }
            } else if current == "(" {
                // Допускаем короткую запись умножения на скобочное выражение: 2(3 + 4).
                guard let rhs = parseUnary() else { return nil }
                value *= rhs
                guard value.isFinite else { return nil }
            } else {
                return value
            }
        }
    }

    private mutating func parseUnary() -> Double? {
        if consume("+") { return parseUnary() }
        if consume("-") { return parseUnary().map { -$0 } }
        return parsePower()
    }

    /// Степени вычисляются справа налево: 2^3^2 = 2^(3^2).
    /// Унарный минус имеет меньший приоритет, поэтому -2^2 = -(2^2).
    private mutating func parsePower() -> Double? {
        guard let base = parsePrimary() else { return nil }
        skipSpaces()
        guard consume("^") else { return base }
        guard let exponent = parseUnary() else { return nil }
        let result = Foundation.pow(base, exponent)
        return result.isFinite ? result : nil
    }

    private mutating func parsePrimary() -> Double? {
        skipSpaces()
        if consume("(") {
            guard let value = parseExpression(), consume(")") else { return nil }
            return value
        }
        let start = index
        var sawDigit = false
        while let char = current, char.isNumber || char == "." {
            if char.isNumber { sawDigit = true }
            index += 1
        }
        guard sawDigit else { return nil }
        return Double(String(characters[start..<index]))
    }

    private var current: Character? {
        characters.indices.contains(index) ? characters[index] : nil
    }

    private mutating func skipSpaces() {
        while let char = current, char.isWhitespace { index += 1 }
    }

    private mutating func consume(_ character: Character) -> Bool {
        skipSpaces()
        guard current == character else { return false }
        index += 1
        return true
    }
}

private struct SP150LinearValue {
    var x: Double
    var constant: Double

    var isConstant: Bool { abs(x) < 1e-12 }
}

private struct SP150LinearParser {
    private let characters: [Character]
    private var index = 0

    init(_ source: String) {
        let normalized = source.lowercased()
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "·", with: "*")
            .replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: ",", with: ".")
            .filter { !$0.isWhitespace }
        characters = Array(normalized)
    }

    mutating func parse() -> SP150LinearValue? {
        guard let value = parseExpression() else { return nil }
        skipSpaces()
        return index == characters.count &&
            value.x.isFinite && value.constant.isFinite ? value : nil
    }

    private mutating func parseExpression() -> SP150LinearValue? {
        guard var value = parseTerm() else { return nil }
        while true {
            skipSpaces()
            if consume("+") {
                guard let rhs = parseTerm() else { return nil }
                value.x += rhs.x
                value.constant += rhs.constant
            } else if consume("-") {
                guard let rhs = parseTerm() else { return nil }
                value.x -= rhs.x
                value.constant -= rhs.constant
            } else {
                return value
            }
        }
    }

    private mutating func parseTerm() -> SP150LinearValue? {
        guard var value = parseFactor() else { return nil }
        while true {
            skipSpaces()
            if consume("*") {
                guard let rhs = parseFactor(), let product = multiply(value, rhs) else { return nil }
                value = product
            } else if consume("/") {
                guard let rhs = parseFactor(), rhs.isConstant, abs(rhs.constant) > 1e-12 else { return nil }
                value.x /= rhs.constant
                value.constant /= rhs.constant
            } else if beginsImplicitFactor {
                guard let rhs = parseFactor(), let product = multiply(value, rhs) else { return nil }
                value = product
            } else {
                return value
            }
        }
    }

    private mutating func parseFactor() -> SP150LinearValue? {
        skipSpaces()
        if consume("+") { return parseFactor() }
        if consume("-") {
            guard var value = parseFactor() else { return nil }
            value.x = -value.x
            value.constant = -value.constant
            return value
        }
        if consume("(") {
            guard let value = parseExpression(), consume(")") else { return nil }
            return value
        }
        if consume("x") { return SP150LinearValue(x: 1, constant: 0) }

        let start = index
        var sawDigit = false
        while let character = current, character.isNumber || character == "." {
            if character.isNumber { sawDigit = true }
            index += 1
        }
        guard sawDigit, let number = Double(String(characters[start..<index])), number.isFinite else { return nil }
        return SP150LinearValue(x: 0, constant: number)
    }

    private func multiply(_ lhs: SP150LinearValue, _ rhs: SP150LinearValue) -> SP150LinearValue? {
        // Произведение двух выражений с x уже не является линейным.
        guard lhs.isConstant || rhs.isConstant else { return nil }
        return SP150LinearValue(
            x: lhs.x * rhs.constant + rhs.x * lhs.constant,
            constant: lhs.constant * rhs.constant
        )
    }

    private var beginsImplicitFactor: Bool {
        guard let character = current else { return false }
        return character == "x" || character == "(" || character.isNumber || character == "."
    }

    private var current: Character? {
        characters.indices.contains(index) ? characters[index] : nil
    }

    private mutating func skipSpaces() {
        while let character = current, character.isWhitespace { index += 1 }
    }

    @discardableResult
    private mutating func consume(_ character: Character) -> Bool {
        skipSpaces()
        guard current == character else { return false }
        index += 1
        return true
    }
}

private enum SP150LinearEquation {
    private static func formatted(_ value: Double) -> String {
        String(format: "%.6g", value)
    }

    static func solve(_ equation: String) -> String? {
        let parts = equation.split(separator: "=", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        var leftParser = SP150LinearParser(String(parts[0]))
        var rightParser = SP150LinearParser(String(parts[1]))
        guard let left = leftParser.parse(), let right = rightParser.parse() else { return nil }

        let coefficient = left.x - right.x
        let constant = right.constant - left.constant
        guard abs(coefficient) > 1e-12 else {
            return abs(constant) < 1e-12
                ? "Уравнение верно при любом значении x: получилось тождество."
                : "Уравнение не имеет решений: после упрощения получено противоречие."
        }
        let answer = constant / coefficient
        guard answer.isFinite else { return nil }

        return """
        ЛИНЕЙНОЕ УРАВНЕНИЕ · ПОШАГОВО

        Левая часть: \(formatted(left.x))x + \(formatted(left.constant))
        Правая часть: \(formatted(right.x))x + \(formatted(right.constant))

        Переносим слагаемые с x влево, числа — вправо:
        (\(formatted(left.x)) − \(formatted(right.x)))x = \(formatted(right.constant)) − \(formatted(left.constant))
        \(formatted(coefficient))x = \(formatted(constant))

        Делим обе части на коэффициент при x:
        x = \(formatted(constant)) / \(formatted(coefficient))
        Ответ: \(formatted(answer))

        Проверка: подставь найденное значение в исходное уравнение и сравни обе части.
        """
    }
}

private enum SP150QuadraticEquation {
    private struct Polynomial {
        var a = 0.0
        var b = 0.0
        var c = 0.0
    }

    private static func coefficient(_ raw: String) -> Double? {
        if raw.isEmpty || raw == "+" { return 1 }
        if raw == "-" { return -1 }
        return Double(raw)
    }

    private static func parseSide(_ raw: String) -> Polynomial? {
        let normalized = raw.lowercased()
            .replacingOccurrences(of: "²", with: "^2")
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "·", with: "*")
            .replacingOccurrences(of: "−", with: "-")
            .filter { !$0.isWhitespace }
        guard !normalized.isEmpty else { return nil }

        var terms: [String] = []
        var current = ""
        for (index, character) in normalized.enumerated() {
            if (character == "+" || character == "-") && index > 0 {
                terms.append(current)
                current = String(character)
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty { terms.append(current) }

        var result = Polynomial()
        for term in terms {
            if term.contains("x^2") {
                let rawCoefficient = term.replacingOccurrences(of: "*x^2", with: "")
                    .replacingOccurrences(of: "x^2", with: "")
                guard let value = coefficient(rawCoefficient) else { return nil }
                result.a += value
            } else if term.contains("x") {
                let rawCoefficient = term.replacingOccurrences(of: "*x", with: "")
                    .replacingOccurrences(of: "x", with: "")
                guard let value = coefficient(rawCoefficient) else { return nil }
                result.b += value
            } else {
                guard let value = Double(term) else { return nil }
                result.c += value
            }
        }
        return result.a.isFinite && result.b.isFinite && result.c.isFinite ? result : nil
    }

    private static func formatted(_ value: Double) -> String {
        String(format: "%.6g", value)
    }

    static func solve(_ raw: String) -> String? {
        let sides = raw.split(separator: "=", omittingEmptySubsequences: false)
        guard sides.count == 2,
              let left = parseSide(String(sides[0])),
              let right = parseSide(String(sides[1])) else { return nil }

        let a = left.a - right.a
        let b = left.b - right.b
        let c = left.c - right.c
        let epsilon = 1e-10

        if abs(a) < epsilon {
            if abs(b) < epsilon {
                return abs(c) < epsilon
                    ? "После упрощения получено тождество: равенство верно при любом x."
                    : "После упрощения получено противоречие: решений нет."
            }
            let root = -c / b
            guard root.isFinite else { return nil }
            return """
            ЛИНЕЙНОЕ УРАВНЕНИЕ
            После переноса всех слагаемых влево:
            (\(formatted(b)))x + (\(formatted(c))) = 0
            \(formatted(b))x = \(formatted(-c))
            Ответ: x = \(formatted(root))
            """
        }

        let discriminant = b * b - 4 * a * c
        guard discriminant.isFinite else { return nil }
        let vertexX = -b / (2 * a)
        let vertexY = a * vertexX * vertexX + b * vertexX + c
        guard vertexX.isFinite, vertexY.isFinite else { return nil }
        let common = """
        КВАДРАТНОЕ УРАВНЕНИЕ
        Стандартный вид: \(formatted(a))x² + (\(formatted(b)))x + (\(formatted(c))) = 0
        Дискриминант:
        D = b² − 4ac = \(formatted(b))² − 4 · \(formatted(a)) · (\(formatted(c))) = \(formatted(discriminant))
        Вершина параболы: (\(formatted(vertexX)); \(formatted(vertexY))).
        """
        if discriminant < -epsilon {
            return common + "\nD < 0, поэтому действительных корней нет."
        }
        if abs(discriminant) <= epsilon {
            let root = -b / (2 * a)
            guard root.isFinite else { return nil }
            return common + "\nD = 0: один двойной корень.\nОтвет: x = \(formatted(root))"
        }

        let squareRoot = sqrt(discriminant)
        let q = -0.5 * (b + (b >= 0 ? squareRoot : -squareRoot))
        let roots: [Double]
        if abs(q) < epsilon {
            roots = [(-b - squareRoot) / (2 * a), (-b + squareRoot) / (2 * a)].sorted()
        } else {
            roots = [q / a, c / q].sorted()
        }
        guard roots.allSatisfy(\.isFinite) else { return nil }
        return common + """
        
        D > 0: два действительных корня.
        x₁ = \(formatted(roots[0]))
        x₂ = \(formatted(roots[1]))
        Ответ: x₁ = \(formatted(roots[0])), x₂ = \(formatted(roots[1]))
        """
    }
}

private struct SP150Feature: Identifiable, Hashable {
    let id: Int
    let group: String
    let title: String
    let summary: String
    let icon: String
}

private struct SP150HabitRecord: Codable {
    var name: String
    var target: String
    var checkInDays: [String]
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
                    Text(selectedGroup == "Все" ? "Инструменты разделов" : selectedGroup)
                        .font(.largeTitle.bold())
                    Text("Рабочие сценарии по разделам: вычисления, карточки, задачи с приоритетами, материалы, упражнения и переходы к профильным инструментам.")
                        .font(.subheadline).foregroundStyle(.secondary)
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
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: AppModel
    @State private var firstValue = ""
    @State private var secondValue = ""
    @State private var details = ""
    @State private var dueDate = Date()
    @State private var duration = 25
    @State private var priority = "Средний"
    @State private var reminderEnabled = true
    @State private var examSubject: StudySubject = .math
    @State private var isResultSaved = false
    @State private var toolOutput: String?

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
                    if item.group == "Экзамены" {
                        Picker("Предмет", selection: $examSubject) {
                            ForEach(StudySubject.allCases) { subject in
                                Text(subject.title).tag(subject)
                            }
                        }
                    }
                    if ["Планирование", "Личное пространство", "Экзамены"].contains(item.group) {
                        DatePicker("Дата или срок", selection: $dueDate, displayedComponents: .date)
                    }
                    if ["Планирование", "Экзамены"].contains(item.group) {
                        Toggle("Напомнить о сроке", isOn: $reminderEnabled)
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

                Section("Рабочие инструменты") {
                    relatedLink
                }

                Section("Выполнить инструмент") {
                    Button {
                        runTool()
                    } label: {
                        Label("Запустить: \(item.title)", systemImage: "play.fill")
                    }
                    .disabled(firstValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                              secondValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                              details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if let toolOutput {
                    Section("Результат работы") {
                        Text(toolOutput).font(.body).textSelection(.enabled)
                        Button {
                            let name = firstValue.trimmingCharacters(in: .whitespacesAndNewlines)
                            let safeName = name.isEmpty ? item.title : name
                            model.saveNote(Note(
                                title: "Результат: \(item.title) — \(safeName)",
                                text: toolOutput,
                                subject: item.group,
                                kind: .material
                            ))
                            isResultSaved = true
                        } label: {
                            Label(isResultSaved ? "Сохранено в материалы" : "Сохранить результат в материалы",
                                  systemImage: isResultSaved ? "checkmark.circle.fill" : "bookmark")
                        }
                        .disabled(isResultSaved)
                        ShareLink(item: toolOutput) {
                            Label("Поделиться результатом", systemImage: "square.and.arrow.up")
                        }
                    }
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
        case "Учёба":
            VStack(alignment: .leading, spacing: 8) {
                NavigationLink { FlashcardsHomeView() } label: { Label("Карточки и интервальное повторение", systemImage: "rectangle.on.rectangle") }
                NavigationLink { StudyAnalyticsView() } label: { Label("Аналитика знаний", systemImage: "chart.xyaxis.line") }
            }
        case "Естественные науки":
            VStack(alignment: .leading, spacing: 8) {
                NavigationLink { FormulasView() } label: { Label("Формулы и калькулятор", systemImage: "function") }
                NavigationLink { PhysicsLabView() } label: { Label("Запустить виртуальную лабораторию", systemImage: "atom") }
                NavigationLink { SolarSystemView() } label: { Label("Изучить Солнечную систему", systemImage: "planet") }
                NavigationLink { ChemistrySimulationView() } label: { Label("Химическая модель реакции", systemImage: "testtube.2") }
            }
        case "Экзамены":
            NavigationLink { ExamPrepView(subject: examSubject) } label: { Label("Открыть подготовку к ОГЭ и ЕГЭ", systemImage: "graduationcap") }
        case "Математика":
            NavigationLink { ExamPrepView(subject: .math) } label: { Label("Открыть задания по математике", systemImage: "function") }
        case "Языки":
            NavigationLink { GradeListView(subject: .english) } label: { Label("Открыть курс английского", systemImage: "character.book.closed") }
        case "История и общество":
            NavigationLink { HistoryConspectusView() } label: { Label("Исторические материалы", systemImage: "books.vertical") }
        case "Планирование":
            VStack(alignment: .leading, spacing: 8) {
                NavigationLink { WeekView() } label: { Label("Открыть расписание недели", systemImage: "calendar") }
                NavigationLink { NotesCalendarView() } label: { Label("Календарь заданий", systemImage: "calendar.badge.clock") }
            }
        case "Память и концентрация":
            NavigationLink { FocusTimerView() } label: { Label("Открыть таймер концентрации", systemImage: "timer") }
        case "Шахматы":
            VStack(alignment: .leading, spacing: 8) {
                NavigationLink { ChessHomeView(isActive: true) } label: { Label("Открыть шахматы", systemImage: "crown") }
                NavigationLink { ChessTacticsView() } label: { Label("Задачи на мат", systemImage: "puzzlepiece.extension.fill") }
            }
        case "Личное пространство":
            NavigationLink { NotesView() } label: { Label("Открыть заметки", systemImage: "note.text") }
        default:
            EmptyView()
        }
    }

    private func runTool() {
        isResultSaved = false
        toolOutput = nil
        let a = firstValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = secondValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let extra = details.trimmingCharacters(in: .whitespacesAndNewlines)
        let topic = a.isEmpty ? item.title : a
        let context = b.isEmpty ? "Самостоятельная проверка" : b

        switch item.group {
        case "Учёба":
            if item.title == "Список ключевых терминов" {
                guard !a.isEmpty, !b.isEmpty else {
                    toolOutput = "Введи тему и термины через запятую или с новой строки."
                    return
                }
                let terms = b.replacingOccurrences(of: ";", with: "\\n")
                    .replacingOccurrences(of: ",", with: "\\n")
                    .split(whereSeparator: \\.isNewline)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                let lines = terms.enumerated().map { "\\($0.offset + 1). \\($0.element)" }.joined(separator: "\\n")
                let body = "КЛЮЧЕВЫЕ ТЕРМИНЫ · \\(a)\\n\\n\\(lines)\\n\\nОпределения и примеры:\\n\\(extra.isEmpty ? "Добавь определение и пример к каждому термину." : extra)"
                model.saveNote(Note(title: "Ключевые термины: \\(a)", text: body, subject: "Учёба", kind: .material))
                toolOutput = body + "\\n\\nСписок сохранён в учебные материалы."
            } else if item.title.localizedCaseInsensitiveContains("карточ") ||
               item.title.localizedCaseInsensitiveContains("словар") ||
               item.title.localizedCaseInsensitiveContains("термин") {
                guard !a.isEmpty, !b.isEmpty else {
                    toolOutput = "Для создания карточки заполни вопрос/термин и ответ/объяснение."
                    return
                }
                FlashcardStore.shared.add(front: a, back: b, subject: "Общее", deck: item.title)
                toolOutput = "Карточка добавлена в набор «\(item.title)». Она появится в разделе «Учёба → Карточки» и будет включена в интервальное повторение."
            } else if item.title.localizedCaseInsensitiveContains("повтор") {
                let dueCards = FlashcardStore.shared.dueCards.count
                let dueQuestions = StudyStore.shared.dueForReview(in: StudyLibrary.allQuestions()).count
                toolOutput = """
                ОЧЕРЕДЬ ИНТЕРВАЛЬНОГО ПОВТОРЕНИЯ
                Учебные вопросы по предметам: \(dueQuestions)
                Карточки и словарь: \(dueCards)
                Всего элементов к повторению: \(dueQuestions + dueCards)

                Порядок работы:
                1. Сначала попробуй вспомнить ответ без подсказки.
                2. Открой объяснение и проверь себя.
                3. Для карточек оцени сложность ответа, чтобы пересчитать следующий интервал.
                4. Для вопросов пройди тренировку «Повторение по плану» в нужном предмете.
                """
            } else {
                let body: String
                switch item.title {
                case "Конспект по структуре Cornell":
                    body = """
                    КОНСПЕКТ CORNELL
                    Тема: \(topic)

                    Ключевые вопросы (левая колонка):
                    • Какое главное понятие нужно объяснить?
                    • Какие причины, свойства или этапы важны?
                    • Какой вопрос может задать учитель?

                    Основные записи:
                    \(extra.isEmpty ? "Запиши определения, формулы, доказательства и примеры." : extra)

                    Итог своими словами:
                    Сформулируй 2–3 предложения без копирования учебника.
                    """
                case "Карта понятий":
                    body = """
                    КАРТА ПОНЯТИЙ: \(topic)
                    Центральное понятие: \(topic)
                    Связи для заполнения:
                    1. Определение → основные признаки.
                    2. Причина → механизм → результат.
                    3. Частный случай → общий закон.
                    4. Пример → контрпример.
                    Проверочный вопрос: \(context)
                    Материал: \(extra)
                    """
                case "Список ключевых терминов":
                    body = """
                    СЛОВАРЬ ТЕМЫ: \(topic)
                    Для каждого термина заполни:
                    • точное определение;
                    • простое объяснение;
                    • пример применения;
                    • чем отличается от похожего понятия.
                    Первый термин: \(context)
                    Заметки: \(extra)
                    """
                case "Объясни тему простыми словами":
                    body = """
                    МЕТОД ПРОСТОГО ОБЪЯСНЕНИЯ
                    Тема: \(topic)
                    1. Объясни её так, будто рассказываешь человеку, который впервые слышит это слово.
                    2. Убери сложные термины или сразу расшифруй их.
                    3. Приведи один бытовой пример.
                    4. Найди место, где объяснение пока неубедительно.
                    5. Перепиши объяснение короче.
                    Опорный вопрос: \(context)
                    """
                case "Самопроверка без подсказок", "Проверка понимания темы":
                    body = """
                    ПРОВЕРКА ПОНИМАНИЯ: \(topic)
                    Ответь без учебника:
                    1. Как сформулировать основное правило?
                    2. Почему оно работает?
                    3. Когда его нельзя применять?
                    4. Какой пример подтверждает правило?
                    5. Сможешь ли решить новый пример?
                    Контрольный вопрос: \(context)
                    После ответа сравни с материалом: \(extra)
                    """
                case "Подготовка вопросов учителю":
                    body = """
                    ВОПРОСЫ К УЧИТЕЛЮ
                    Тема: \(topic)
                    1. Какой шаг в объяснении вызывает затруднение?
                    2. Какое правило нужно применить и почему?
                    3. Можно ли разобрать ещё один пример?
                    4. Как проверить самостоятельное решение?
                    Мой главный вопрос: \(context)
                    Что уже пробовал: \(extra)
                    """
                case "Разбор типичной ошибки":
                    body = """
                    РАЗБОР ОШИБКИ: \(topic)
                    Условие или вопрос: \(context)
                    Мой ход решения: \(extra)
                    Найди:
                    1. Первый неверный или пропущенный шаг.
                    2. Правило, которое нужно было применить.
                    3. Исправленный ход решения.
                    4. Похожий пример для самостоятельной проверки.
                    """
                case "Сравнение двух понятий":
                    body = """
                    СРАВНЕНИЕ ПОНЯТИЙ
                    Понятие A: \(topic)
                    Понятие B: \(context)
                    Сравни по критериям:
                    • определение;
                    • общие признаки;
                    • принципиальные различия;
                    • условия применения;
                    • конкретный пример каждого понятия.
                    Дополнительные наблюдения: \(extra)
                    """
                case "Мини-экзамен по теме":
                    body = """
                    МИНИ-ЭКЗАМЕН: \(topic)
                    1. Дай точное определение.
                    2. Объясни основное правило или механизм.
                    3. Реши типовой пример.
                    4. Найди ошибку в чужом решении.
                    5. Примени знание в новой ситуации.
                    Тема/вопрос для проверки: \(context)
                    После выполнения отметь, какие пункты вызвали трудности: \(extra)
                    """
                case "Итог занятия":
                    body = """
                    ИТОГ ЗАНЯТИЯ: \(topic)
                    • Что я сегодня понял: \(context)
                    • Что получилось лучше всего: \(extra)
                    • Что осталось непонятным:
                    • Какой один шаг сделаю на следующем занятии:
                    • Когда вернусь к теме: завтра, через 3 дня и через неделю.
                    """
                case "План занятия на 25 минут":
                    body = """
                    ФОКУС-ПЛАН · 25 МИНУТ
                    Тема: \(topic)
                    Цель: \(context)
                    • 0–3 мин — вспомни, что уже знаешь, и сформулируй вопрос.
                    • 3–8 мин — изучи один небольшой фрагмент теории.
                    • 8–18 мин — реши задачу или объясни тему своими словами.
                    • 18–23 мин — проверь себя без конспекта.
                    • 23–25 мин — запиши ошибку и следующий шаг.
                    Материал: \(extra)
                    """
                case "Разбор сложной темы":
                    body = """
                    РАЗБОР СЛОЖНОЙ ТЕМЫ
                    Тема: \(topic)
                    Что именно непонятно: \(context)
                    1. Выпиши термины и prerequisite-знания, без которых тема неясна.
                    2. Сформулируй главную идею одним предложением.
                    3. Разбери один простой пример по шагам.
                    4. Найди место, где теряется понимание.
                    5. Объясни идею своими словами и реши новый пример.
                    Мой материал / вопрос: \(extra)
                    """
                default:
                    body = """
                    РАБОЧИЙ СЦЕНАРИЙ: \(item.title)
                    Тема: \(topic)
                    Главный вопрос: \(context)
                    1. Сформулируй главную мысль темы одним предложением.
                    2. Запиши три ключевых понятия и дай определение каждому.
                    3. Приведи собственный пример.
                    4. Ответь на вопрос без учебника.
                    5. Отметь, что нужно повторить.
                    Твой материал: \(extra.isEmpty ? "Добавь объяснение в поле выше." : extra)
                    """
                }
                toolOutput = body
            }

        case "Экзамены":
            let days = max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: dueDate)).day ?? 0)
            let plan: String
            switch item.title {
            case "План подготовки к ОГЭ":
                plan = """
                ПЛАН ОГЭ · \(topic)
                1. Проверь кодификатор и структуру экзамена.
                2. Реши диагностический вариант без подсказок.
                3. Раздели ошибки на пробелы в теории и невнимательность.
                4. Чередуй короткое повторение теории и задания по номерам.
                5. Раз в неделю выполняй вариант целиком и разбирай критерии.
                Слабые темы: \(context)
                """
            case "План подготовки к ЕГЭ":
                plan = """
                ПЛАН ЕГЭ · \(topic)
                1. Сверь подготовку с кодификатором и спецификацией.
                2. Проведи диагностику по всем разделам.
                3. Распредели время по темам с учётом точности и сложности.
                4. Отдельно тренируй задания с развёрнутым ответом по критериям.
                5. Проводить пробный вариант и анализировать ошибки каждую неделю.
                Приоритетные темы: \(context)
                """
            case "Разбор демоверсии":
                plan = """
                РАЗБОР ДЕМОВЕРСИИ
                • Отметь задания, которые решил уверенно.
                • Запиши номера заданий, где не хватило знаний.
                • Сверь формулировки и критерии с официальной спецификацией.
                • Проверь, какие ошибки связаны с временем.
                • Составь список тем для следующей тренировки.
                Наблюдения: \(extra)
                """
            case "Тренировка по таймеру":
                let first = max(1, duration * 65 / 100)
                let second = max(1, duration * 25 / 100)
                let final = max(1, duration - first - second)
                plan = """
                ТРЕНИРОВКА ПО ТАЙМЕРУ · \(duration) минут
                • \(first) мин — самостоятельное выполнение без подсказок.
                • \(second) мин — проверка и поиск ошибок.
                • \(final) мин — исправление и краткий вывод.
                Тема: \(topic)
                Не останавливай таймер ради поиска готовых ответов.
                """
            case "Журнал ошибок экзамена":
                plan = """
                ЖУРНАЛ ЭКЗАМЕНАЦИОННЫХ ОШИБОК
                Задание/тема: \(topic)
                Что выбрал или написал: \(context)
                Мой ход решения: \(extra)
                Причина ошибки: незнание правила / неверный метод / вычисление / невнимательность / нехватка времени.
                Исправленное правило:
                Похожее задание для повторной проверки:
                """
            case "Повторение трудных заданий", "Список тем для повторения":
                plan = """
                ПОВТОРЕНИЕ ТРУДНЫХ ЗАДАНИЙ
                1. Выбери одну тему и восстанови правило по памяти.
                2. Разбери один пример с объяснением каждого шага.
                3. Реши два похожих задания самостоятельно.
                4. Проверь ошибки и запиши причину.
                5. Повтори тему через 1, 3 и 7 дней.
                Список: \(context)
                """
            case "Проверка распределения времени":
                let blocks = [duration * 45 / 100, duration * 35 / 100, duration - duration * 80 / 100]
                plan = """
                РАСПРЕДЕЛЕНИЕ \(duration) МИНУТ
                • Простые и знакомые задания: \(blocks[0]) мин.
                • Задания средней сложности: \(blocks[1]) мин.
                • Проверка ответов и резерв: \(blocks[2]) мин.
                После пробника сравни план с фактическим временем и скорректируй доли.
                """
            case "Тренировка краткого ответа":
                plan = """
                КРАТКИЙ ОТВЕТ
                1. Найди, что именно требуется указать.
                2. Дай только нужное значение, термин или вывод.
                3. Проверь единицы измерения и формат записи.
                4. Убери пояснения, если формат их не требует.
                Вопрос: \(topic)
                """
            case "План развёрнутого ответа":
                plan = """
                РАЗВЁРНУТЫЙ ОТВЕТ
                • Тезис: прямой ответ на вопрос.
                • Обоснование: правило, факт или причинная связь.
                • Пример: конкретная ситуация или расчёт.
                • Вывод: связь примера с тезисом.
                Критерий/вопрос: \(context)
                """
            case "Подготовка к устной части":
                plan = """
                ПОДГОТОВКА К УСТНОМУ ОТВЕТУ
                Тема: \(topic)
                Вопрос: \(context)
                1. Подготовь вступление и прямой ответ.
                2. Составь план из 3–4 смысловых пунктов.
                3. Подбери примеры или аргументы.
                4. Проговори ответ вслух и проверь связность.
                5. Уложись в заданное время, не ускоряя речь чрезмерно.
                Опорные слова: \(extra)
                """
            case "Контроль готовности по предмету":
                plan = """
                КАРТА ГОТОВНОСТИ
                Предмет: \(topic)
                Экзамен / срок: \(dueDate.formatted(date: .long, time: .omitted))
                Для каждой темы отметь: не изучена / изучаю / решаю с подсказкой / решаю самостоятельно.
                Сильные темы: \(context)
                Темы для повторения: \(extra)
                Контроль: реши по одному незнакомому заданию на каждую тему и зафиксируй результат.
                """
            case "Разбор критериев оценивания":
                plan = """
                РАЗБОР КРИТЕРИЕВ
                Тип задания: \(topic)
                Критерий / формулировка: \(context)
                1. Какие элементы ответа обязательны?
                2. За что начисляются баллы?
                3. Какие ошибки приводят к потере баллов?
                4. Какие требования относятся к оформлению?
                5. Сверь свой ответ с официальной шкалой именно этого экзамена и года.
                Мой ответ / заметки: \(extra)
                """
            case "Тренировка без подсказок":
                plan = """
                САМОСТОЯТЕЛЬНАЯ ТРЕНИРОВКА
                Предмет / тема: \(topic)
                Задание: \(context)
                1. Закрой конспект и реши задание самостоятельно.
                2. Запиши ход решения или обоснование.
                3. Только после завершения открой источник или критерии.
                4. Отметь первый неверный шаг и причину ошибки.
                5. Через день реши похожее задание без подсказки.
                Черновик: \(extra)
                """
            case "Итоги пробного экзамена":
                plan = """
                ИТОГИ ПРОБНОГО ЭКЗАМЕНА
                Предмет: \(topic)
                Баллы / результат: \(context)
                Что получилось уверенно:
                Ошибки по темам и номерам:
                Ошибки из-за времени:
                Ошибки из-за невнимательности:
                Три приоритета следующей недели:
                Разбор: \(extra)
                """
            default:
                plan = [
                    "День 1: диагностическая тренировка и список пробелов.",
                    "Следующие занятия: теория короткими блоками и практика по слабым темам.",
                    "За неделю до срока: пробный вариант в условиях ограниченного времени.",
                    "После пробника: исправление ошибок и повторная проверка."
                ].joined(separator: "\n")
            }
            let note = Note(
                title: "\(item.title): \(topic)",
                text: "Сложные темы: \(context)\n\n\(plan)\n\n\(extra)",
                subject: topic,
                date: dueDate,
                kind: .exam,
                priority: priority == "Высокий" ? .high : priority == "Низкий" ? .low : .normal,
                reminderEnabled: reminderEnabled,
                estimatedMinutes: duration
            )
            model.saveNote(note)
            toolOutput = "План подготовки сохранён в календарь как контрольная/экзамен. До выбранной даты \(days) дн. Напоминание: \(reminderEnabled ? "включено" : "выключено")."

        case "Математика":
            if item.title.localizedCaseInsensitiveContains("уравнен") {
                if let solution = SP150LinearEquation.solve(a) {
                    toolOutput = "ЛИНЕЙНОЕ УРАВНЕНИЕ\n\(a)\n\n\(solution)"
                } else if let solution = SP150QuadraticEquation.solve(a) {
                    toolOutput = "Исходная запись: \(a)\n\n\(solution)"
                } else {
                    toolOutput = "Введи линейное уравнение, например 2x + 5 = 13, или квадратное в стандартной форме, например x² - 5x + 6 = 0. Поддерживаются коэффициенты перед x² и x, десятичные числа и перенос слагаемых между сторонами."
                }
            } else if item.title.localizedCaseInsensitiveContains("таблица значений") ||
                      item.title.localizedCaseInsensitiveContains("исследование графика"),
                      let slope = Double(a.replacingOccurrences(of: ",", with: ".")), slope.isFinite,
                      let intercept = Double(b.replacingOccurrences(of: ",", with: ".")), intercept.isFinite {
                let rows = (-3...3).map { x in
                    "x = \(x)  →  y = \(String(format: "%.4g", slope * Double(x) + intercept))"
                }
                toolOutput = "ТАБЛИЦА ФУНКЦИИ y = kx + b\nk = \(slope), b = \(intercept)\n\n" + rows.joined(separator: "\n")
            } else if item.title.localizedCaseInsensitiveContains("тригонометр"),
                      item.title.localizedCaseInsensitiveContains("шпаргалка") {
                if let degrees = Double(a.replacingOccurrences(of: ",", with: ".")), degrees.isFinite {
                    let radians = degrees * .pi / 180
                    let sine = sin(radians)
                    let cosine = cos(radians)
                    let tangent = abs(cosine) < 1e-10 ? nil : sine / cosine
                    let cotangent = abs(sine) < 1e-10 ? nil : cosine / sine
                    toolOutput = """
                    ТРИГОНОМЕТРИЯ · УГОЛ \(degrees)°
                    Радианы: \(String(format: "%.6g", radians))
                    sin α = \(String(format: "%.6g", sine))
                    cos α = \(String(format: "%.6g", cosine))
                    tan α = \(tangent.map { String(format: "%.6g", $0) } ?? "не определён")
                    cot α = \(cotangent.map { String(format: "%.6g", $0) } ?? "не определён")

                    Проверка:
                    sin² α + cos² α = \(String(format: "%.6g", sine * sine + cosine * cosine))
                    tan α = sin α / cos α, если cos α ≠ 0.
                    cot α = cos α / sin α, если sin α ≠ 0.
                    """
                } else {
                    toolOutput = """
                    ОСНОВНЫЕ ЗНАЧЕНИЯ
                    0°: sin 0, cos 1
                    30°: sin 1/2, cos √3/2
                    45°: sin √2/2, cos √2/2
                    60°: sin √3/2, cos 1/2
                    90°: sin 1, cos 0

                    tan α = sin α / cos α (если cos α ≠ 0).
                    cot α = cos α / sin α (если sin α ≠ 0).

                    Чтобы вычислить значения для своего угла, введи градусы в первое поле.
                    Тема: \(topic)
                    """
                }
            } else if item.title.localizedCaseInsensitiveContains("процент"),
               let base = Double(a.replacingOccurrences(of: ",", with: ".")), base.isFinite,
               let percent = Double(b.replacingOccurrences(of: ",", with: ".")), percent.isFinite {
                let result = base * percent / 100
                toolOutput = "\(percent)% от \(base) = \(result)\n\nРешение: \(base) · \(percent) / 100 = \(result)"
            } else if item.title.localizedCaseInsensitiveContains("вычислен") ||
                      item.title.localizedCaseInsensitiveContains("порядок действий") {
                var parser = SP150ExpressionEvaluator(a)
                if let result = parser.evaluate() {
                    toolOutput = "Результат: \(a) = \(result)\n\nВыражение разобрано с соблюдением приоритета действий: скобки, умножение/деление, сложение/вычитание."
                } else {
                    toolOutput = "Не удалось разобрать выражение. Используй числа, десятичную точку или запятую, +, −, *, /, степень ^ и скобки. Допускается запись 2(3+4). Деление на ноль и нечисловые результаты не допускаются."
                }
            } else if item.title.localizedCaseInsensitiveContains("дроб") {
                let parts = a.split(separator: "/", omittingEmptySubsequences: false)
                if parts.count == 2,
                   let numerator = Int64(parts[0].trimmingCharacters(in: .whitespaces)),
                   let denominator = Int64(parts[1].trimmingCharacters(in: .whitespaces)),
                   denominator != 0, numerator.magnitude <= 1_000_000_000, denominator.magnitude <= 1_000_000_000 {
                    func gcd(_ first: UInt64, _ second: UInt64) -> UInt64 {
                        var x = first, y = second
                        while y != 0 { let remainder = x % y; x = y; y = remainder }
                        return max(1, x)
                    }
                    let divisor = gcd(numerator.magnitude, denominator.magnitude)
                    let sign: Int64 = denominator < 0 ? -1 : 1
                    let reducedNumerator = (numerator / Int64(divisor)) * sign
                    let reducedDenominator = Int64(denominator.magnitude / divisor)
                    let exact = reducedDenominator == 1 ? String(reducedNumerator) : "\(reducedNumerator)/\(reducedDenominator)"
                    let decimal = Double(numerator) / Double(denominator)
                    toolOutput = "Дробь \(a) = \(exact) = \(String(format: "%.6g", decimal))"
                } else {
                    toolOutput = "Введи дробь вида 3/4 с целыми числителем и знаменателем. Знаменатель не должен быть равен нулю."
                }
            } else if item.title == "Справочник формул" {
                toolOutput = """
                СПРАВОЧНИК ФОРМУЛ · \(topic)
                Движение: v = s/t; a = (v − v₀)/t; s = v₀t + at²/2.
                Силы: F = ma; Fтяж = mg; Fупр = kΔx.
                Работа и энергия: A = Fs; Eк = mv²/2; Eп = mgh.
                Геометрия: Sпрям = ab; Sтреуг = ah/2; Sкруга = πr².
                Тригонометрия: sin²α + cos²α = 1; tg α = sin α / cos α.
                Укажи раздел и проверь условия применимости формулы: \(context)
                """
            } else if item.title == "Геометрический чертёж-план" {
                toolOutput = """
                ПЛАН ГЕОМЕТРИЧЕСКОГО ЧЕРТЕЖА
                Фигура / условие: \(topic)
                Что требуется найти или доказать: \(context)
                1. Нарисуй фигуру без требования точного масштаба.
                2. Подпиши вершины и известные элементы.
                3. Отметь равные стороны, углы, параллельность или перпендикулярность.
                4. Проведи вспомогательную высоту, диагональ или радиус, если это помогает.
                5. Запиши, какие свойства следуют из чертежа, а какие даны условием.
                Заметки: \(extra)
                """
            } else if item.title == "Тренировка преобразований" {
                toolOutput = """
                АЛГЕБРАИЧЕСКИЕ И ТРИГОНОМЕТРИЧЕСКИЕ ТОЖДЕСТВА
                Выражение: \(topic)
                Цель преобразования: \(context)
                • (a + b)² = a² + 2ab + b²
                • (a − b)² = a² − 2ab + b²
                • a² − b² = (a − b)(a + b)
                • sin²x + cos²x = 1
                • 1 + tg²x = 1/cos²x
                • 1 + ctg²x = 1/sin²x
                Выпиши каждый переход и укажи использованное тождество.
                Черновик: \(extra)
                """
            } else if item.title == "Задача обратным ходом" {
                toolOutput = """
                РЕШЕНИЕ ОБРАТНЫМ ХОДОМ
                Условие / искомое: \(topic)
                Известный конечный результат: \(context)
                1. Запиши формулу, в которую входит искомая величина.
                2. Вырази искомую величину из формулы.
                3. Определи, какие данные нужны для подстановки.
                4. Проверь, можно ли найти эти данные из условия.
                5. Подставь значения и проверь обратной подстановкой.
                Черновик: \(extra)
                """
            } else if item.title == "Проверка правдоподобия ответа" {
                let calculated = Double(a.replacingOccurrences(of: ",", with: "."))
                let expected = Double(b.replacingOccurrences(of: ",", with: "."))
                if let calculated, let expected, expected != 0 {
                    let deviation = abs(calculated - expected) / abs(expected) * 100
                    toolOutput = "СРАВНЕНИЕ ОТВЕТА\nПолучено: \(calculated)\nОриентир: \(expected)\nОтклонение: \(String(format: "%.2f", deviation))%\n\nПроверь порядок величины, единицы измерения, знак и округление. Отклонение само по себе не доказывает ошибку."
                } else {
                    toolOutput = "Введи полученный результат в первое поле, а контрольное или оценочное значение — во второе (оба числа)."
                }
            } else if item.title == "Проверка единиц измерения" {
                toolOutput = """
                ПРОВЕРКА ЕДИНИЦ
                Величина: \(topic)
                Записанная единица: \(context)
                Базовые единицы СИ:
                • скорость — м/с; ускорение — м/с²;
                • сила — Н = кг·м/с²; давление — Па = Н/м²;
                • работа и энергия — Дж = Н·м;
                • мощность — Вт = Дж/с; плотность — кг/м³.
                Сверь размерности левой и правой частей формулы.
                Формула/заметки: \(extra)
                """
            } else if item.title == "Коллекция типовых методов" {
                toolOutput = """
                КОЛЛЕКЦИЯ МЕТОДОВ
                Тип задачи: \(topic)
                Что требуется: \(context)
                • Уравнения: раскрыть скобки, привести подобные, изолировать неизвестное.
                • Геометрия: сделать чертёж, отметить данные, выбрать теорему.
                • Текстовая задача: ввести переменную, составить модель, проверить ответ.
                • Тригонометрия: преобразовать к базовым тождествам и проверить ОДЗ.
                • Функции: определить область, нули, знак и характер изменения.
                Выбранный метод и объяснение: \(extra)
                """
            } else {
                var parser = SP150ExpressionEvaluator(a)
                if let value = parser.evaluate() {
                    toolOutput = "Проверка выражения: \(value)\nМетод/теорема: \(context)\n\nЧерновик и проверка:\n\(extra)"
                } else {
                    toolOutput = "Введи числовое выражение (например, (12 + 8) / 4) или используй связанный тренажёр математики. Условие: \(topic)"
                }
            }

        case "Естественные науки":
            if item.title.localizedCaseInsensitiveContains("СИ"),
               let value = Double(a.replacingOccurrences(of: ",", with: ".")), value.isFinite {
                let unit = b.lowercased().trimmingCharacters(in: .whitespaces)
                let conversion: (Double, String)?
                switch unit {
                // Длина → метры
                case "км", "km": conversion = (value * 1_000, "м")
                case "см", "cm": conversion = (value / 100, "м")
                case "мм", "mm": conversion = (value / 1_000, "м")
                case "м", "метр", "метры", "m": conversion = (value, "м")

                // Масса → килограммы
                case "т", "тонна", "тонны": conversion = (value * 1_000, "кг")
                case "г", "g": conversion = (value / 1_000, "кг")
                case "мг": conversion = (value / 1_000_000, "кг")
                case "кг", "kg": conversion = (value, "кг")

                // Время → секунды. «мс» — миллисекунды, не метры в секунду.
                case "ч", "час", "часы", "h": conversion = (value * 3_600, "с")
                case "мин", "минута", "минуты", "min": conversion = (value * 60, "с")
                case "мс", "миллисекунда", "миллисекунды": conversion = (value / 1_000, "с")
                case "с", "сек", "секунда", "секунды", "s": conversion = (value, "с")

                // Скорость → метры в секунду
                case "км/ч", "km/h": conversion = (value / 3.6, "м/с")
                case "м/с", "m/s": conversion = (value, "м/с")

                // Давление → паскали
                case "мпа": conversion = (value * 1_000_000, "Па")
                case "кпа": conversion = (value * 1_000, "Па")
                case "бар": conversion = (value * 100_000, "Па")
                case "па", "pascal", "pа": conversion = (value, "Па")

                // Энергия → джоули
                case "мдж": conversion = (value * 1_000_000, "Дж")
                case "кдж": conversion = (value * 1_000, "Дж")
                case "дж": conversion = (value, "Дж")

                // Мощность → ватты
                case "квт": conversion = (value * 1_000, "Вт")
                case "вт": conversion = (value, "Вт")

                // Объём → кубические метры
                case "л", "литр", "литры": conversion = (value / 1_000, "м³")
                case "мл", "миллилитр", "миллилитры": conversion = (value / 1_000_000, "м³")
                case "см³": conversion = (value / 1_000_000, "м³")
                case "м³": conversion = (value, "м³")

                // Площадь → квадратные метры
                case "км²": conversion = (value * 1_000_000, "м²")
                case "см²": conversion = (value / 10_000, "м²")
                case "мм²": conversion = (value / 1_000_000, "м²")
                case "м²": conversion = (value, "м²")

                // Сила → ньютоны
                case "кн", "kn": conversion = (value * 1_000, "Н")
                case "н", "n": conversion = (value, "Н")

                // Ускорение → метры в секунду в квадрате
                case "км/ч²": conversion = (value * 1_000 / 12_960_000, "м/с²")
                case "м/с²": conversion = (value, "м/с²")

                // Частота → герцы
                case "кгц", "khz": conversion = (value * 1_000, "Гц")
                case "гц", "hz": conversion = (value, "Гц")

                // Плотность → килограммы на кубический метр
                case "г/см³": conversion = (value * 1_000, "кг/м³")
                case "кг/м³": conversion = (value, "кг/м³")

                // Температура → кельвины
                case "°c", "celsius": conversion = value >= -273.15 ? (value + 273.15, "К") : nil
                case "°f": conversion = value >= -459.67 ? ((value - 32) * 5 / 9 + 273.15, "К") : nil
                case "k", "к": conversion = value >= 0 ? (value, "К") : nil

                // Электрические величины
                case "кв": conversion = (value * 1_000, "В")
                case "мв": conversion = (value / 1_000, "В")
                case "в", "v": conversion = (value, "В")
                case "ком", "kω": conversion = (value * 1_000, "Ом")
                case "ом", "ω": conversion = (value, "Ом")

                // Давление → паскали (дополнительные единицы)
                case "мм рт. ст.", "ммртст": conversion = (value * 133.322, "Па")

                // Энергия → джоули (дополнительные единицы)
                case "квт·ч", "квтч", "kwh": conversion = (value * 3_600_000, "Дж")

                default: conversion = nil
                }
                if let conversion {
                    toolOutput = "\(value) \(b) = \(conversion.0) \(conversion.1)"
                } else {
                    toolOutput = "Единица «\(b)» пока не поддерживается. Доступны длина, площадь, объём, масса, время, скорость, ускорение, сила, частота, плотность, температура, давление, энергия, мощность и электрические величины."
                }
            } else {
                switch item.title {
                case "Физический разбор задачи":
                    toolOutput = """
                    ФИЗИЧЕСКАЯ ЗАДАЧА
                    Дано: \(topic)
                    Уточнение: \(context)
                    СИ: переведи все величины в основные единицы.
                    Найти: сформулируй искомую величину.
                    Решение:
                    1. Выбери физический закон и запиши формулу.
                    2. Вырази искомую величину.
                    3. Подставь значения с единицами.
                    4. Проверь размерность и округление.
                    5. Запиши ответ.
                    Черновик: \(extra)
                    """
                case "Таблица физических величин":
                    toolOutput = """
                    ТАБЛИЦА ВЕЛИЧИН
                    Величина: \(topic)
                    Значение/условие: \(context)
                    | Величина | Обозначение | СИ |
                    | Масса | m | кг |
                    | Время | t | с |
                    | Длина | l | м |
                    | Скорость | v | м/с |
                    | Сила | F | Н |
                    | Энергия | E | Дж |
                    Дополнительная запись: \(extra)
                    """
                case "Проверка размерности":
                    let dimensions = [
                        "скорость": "м/с",
                        "ускорение": "м/с²",
                        "сила": "кг·м/с² (Н)",
                        "давление": "кг/(м·с²) (Па)",
                        "энергия": "кг·м²/с² (Дж)",
                        "мощность": "кг·м²/с³ (Вт)",
                        "плотность": "кг/м³"
                    ]
                    let key = topic.lowercased()
                    if let pair = dimensions.first(where: { key.contains($0.key) }) {
                        toolOutput = "Размерность величины «\(topic)»: \(pair.value).\nСравни единицы в своей формуле: \(context).\nВыражение/заметки: \(extra)"
                    } else {
                        toolOutput = "Укажи название величины в первом поле (например, сила, давление, энергия, скорость, плотность). Для неё будет показана размерность СИ."
                    }
                case "План лабораторной работы":
                    toolOutput = """
                    ПЛАН ЛАБОРАТОРНОЙ РАБОТЫ
                    Цель: \(topic)
                    Гипотеза: \(context)
                    Оборудование и условия:
                    Независимая величина:
                    Что измеряем:
                    Порядок:
                    1. Зафиксировать исходные условия.
                    2. Менять только один параметр.
                    3. Записать наблюдения и единицы.
                    4. Повторить измерение для проверки.
                    5. Сформулировать вывод.
                    Заметки: \(extra)
                    """
                case "Гипотеза и эксперимент":
                    toolOutput = """
                    ГИПОТЕЗА И ЭКСПЕРИМЕНТ
                    Вопрос: \(topic)
                    Гипотеза: если \(context), то ожидается ...
                    Независимая переменная:
                    Зависимая переменная:
                    Что нужно сохранить неизменным:
                    Наблюдаемый результат: \(extra)
                    Вывод: подтверждается ли гипотеза и какими данными?
                    """
                case "Таблица наблюдений":
                    toolOutput = """
                    ТАБЛИЦА НАБЛЮДЕНИЙ
                    Объект/явление: \(topic)
                    Условия: \(context)
                    | № опыта | Изменяемый параметр | Наблюдение | Единицы |
                    | 1 | — | — | — |
                    | 2 | — | — | — |
                    | 3 | — | — | — |
                    Вывод по данным: \(extra)
                    """
                case "Разбор графика":
                    toolOutput = """
                    РАЗБОР ГРАФИКА
                    Что отложено по оси X: \(topic)
                    Что отложено по оси Y: \(context)
                    1. Прочитай единицы на обеих осях.
                    2. Выбери две точки и найди изменение X и Y.
                    3. Для прямой вычисли наклон ΔY/ΔX.
                    4. Проверь, что означает наклон физически.
                    5. Укажи начальное значение и вывод.
                    Данные/наблюдения: \(extra)
                    """
                case "Карточки по химическим элементам":
                    guard !a.isEmpty, !b.isEmpty else {
                        toolOutput = "Введи символ или название элемента и его свойства. После этого карточка сохранится."
                        return
                    }
                    FlashcardStore.shared.add(front: a, back: b, subject: "Химия", deck: "Химические элементы")
                    toolOutput = "Карточка по элементу добавлена в набор «Химические элементы»."
                case "Тренировка химических формул":
                    toolOutput = """
                    ПРОВЕРКА ХИМИЧЕСКОЙ ФОРМУЛЫ
                    Вещество: \(topic)
                    Формула или состав: \(context)
                    Проверь:
                    • символы элементов и регистр букв;
                    • индексы и число атомов;
                    • суммарный заряд ионов;
                    • соответствие валентности или степени окисления.
                    Примечание: приложение не подтверждает неизвестную формулу без справочного источника.
                    Заметки: \(extra)
                    """
                case "Балансировка уравнений":
                    toolOutput = """
                    БАЛАНСИРОВКА УРАВНЕНИЯ
                    Исходная запись: \(topic)
                    Подсказка/условие: \(context)
                    1. Подсчитай атомы каждого элемента слева и справа.
                    2. Подбери коэффициенты перед формулами.
                    3. Не меняй индексы внутри формул.
                    4. Повтори подсчёт для каждого элемента.
                    5. Сократи коэффициенты, если возможно.
                    Черновик: \(extra)
                    """
                case "Научный словарь":
                    guard !a.isEmpty, !b.isEmpty else {
                        toolOutput = "Введи научный термин и его точное определение — карточка сохранится для повторения."
                        return
                    }
                    FlashcardStore.shared.add(front: a, back: b, subject: "Естественные науки", deck: "Научный словарь")
                    toolOutput = "Термин «\(a)» добавлен в научный словарь и интервальное повторение."
                    return
                case "Схема биологического процесса":
                    toolOutput = """
                    СХЕМА БИОЛОГИЧЕСКОГО ПРОЦЕССА
                    Процесс: \(topic)
                    Организм / система: \(context)
                    1. Исходные условия и необходимые вещества.
                    2. Где происходит процесс (орган, ткань, клетка или органоид).
                    3. Последовательность основных этапов.
                    4. Что поступает и что образуется.
                    5. Как процесс регулируется.
                    6. Биологическое значение и пример.
                    Связи для схемы: \(extra)
                    """
                case "Причина и следствие":
                    toolOutput = """
                    ПРИЧИННО-СЛЕДСТВЕННАЯ МОДЕЛЬ
                    Явление: \(topic)
                    Условия: \(context)
                    Причина → механизм → наблюдаемое следствие.
                    Какие величины или факторы изменяются?
                    Что остаётся постоянным?
                    Есть ли альтернативное объяснение?
                    Какой опыт или источник поможет проверить вывод?
                    Наблюдения: \(extra)
                    """
                case "Объяснение явления на примере":
                    toolOutput = """
                    ОБЪЯСНЕНИЕ НА ПРИМЕРЕ
                    Явление: \(topic)
                    Где встречается: \(context)
                    1. Дай короткое научное определение.
                    2. Опиши бытовую ситуацию, в которой явление видно.
                    3. Объясни механизм без пропуска ключевых причин.
                    4. Укажи, какие условия могут изменить результат.
                    5. Сделай вывод одним предложением.
                    Пример / заметки: \(extra)
                    """
                default:
                    toolOutput = "Научный разбор «\(item.title)»\nЯвление: \(topic)\nВеличины и условия: \(context)\n\nЗапиши исходные данные, укажи единицы СИ, выбери модель и сравни вычисленный результат с наблюдением.\n\n\(extra)"
                }
            }

        case "Языки":
            switch item.title {
            case "Конструктор предложений":
                toolOutput = """
                КОНСТРУКТОР ПРЕДЛОЖЕНИЯ
                Слова/идея: \(topic)
                Грамматическое условие: \(context)
                Собери предложение:
                1. Подлежащее.
                2. Сказуемое в нужном времени.
                3. Дополнение.
                4. Обстоятельство места или времени.
                Твой вариант: \(extra)
                Проверь порядок слов, согласование и пунктуацию.
                """
            case "Практика времён":
                toolOutput = """
                ПРАКТИКА ВРЕМЁН
                Глагол/ситуация: \(topic)
                Условие: \(context)
                Present Simple — привычка или факт: I study every day.
                Present Continuous — действие сейчас: I am studying now.
                Past Simple — завершённое прошлое: I studied yesterday.
                Present Perfect — опыт/результат к настоящему: I have studied.
                Future Simple — прогноз или решение: I will study.
                Напиши свои примеры: \(extra)
                """
            case "Мини-диктант", "Проверка орфографии":
                guard !a.isEmpty else {
                    toolOutput = "Вставь исходный текст в первое поле. В поле заметок (ниже) введи свою запись без копирования."
                    return
                }
                if extra.isEmpty {
                    toolOutput = """
                    ТЕКСТ ДЛЯ ДИКТАНТА
                    \(a)
                    Сначала перепиши его самостоятельно в поле заметок, затем снова запусти проверку.
                    Обрати внимание на окончания, безударные гласные, согласование и пунктуацию.
                    """
                } else {
                    let normalize: (String) -> [Character] = { value in
                        value.lowercased()
                            .split(whereSeparator: \.isWhitespace)
                            .joined(separator: " ")
                            .map { $0 }
                    }
                    let source = normalize(a)
                    let attempt = normalize(extra)
                    let length = max(source.count, attempt.count)
                    let mismatches = (0..<length).filter { index in
                        index >= source.count || index >= attempt.count || source[index] != attempt[index]
                    }
                    let examples = mismatches.prefix(12).map { index -> String in
                        let expected = index < source.count ? String(source[index]) : "∅"
                        let entered = index < attempt.count ? String(attempt[index]) : "∅"
                        return "Позиция \(index + 1): ожидалось «\(expected)», введено «\(entered)»"
                    }
                    toolOutput = """
                    РЕЗУЛЬТАТ СРАВНЕНИЯ
                    Совпадение символов: \(length == 0 ? 100 : Int(Double(length - mismatches.count) / Double(length) * 100))%
                    Отличающихся позиций: \(mismatches.count)
                    \(examples.isEmpty ? "Текст совпадает после нормализации пробелов и регистра." : examples.joined(separator: "\n"))
                    
                    Правило для повторения: \(context)
                    Примечание: это посимвольная проверка, она не оценивает смысл и не заменяет проверку учителем.
                    """
                }
            case "Повторение слов по карточкам":
                let due = FlashcardStore.shared.dueCards.filter {
                    $0.subject == "Языки" || $0.subject == "Английский язык" ||
                    $0.deck.localizedCaseInsensitiveContains("Языковая практика")
                }
                let examples = due.prefix(6).map { "• \($0.front)" }.joined(separator: "\n")
                toolOutput = """
                ПОВТОРЕНИЕ ЯЗЫКОВЫХ КАРТОЧЕК
                Готово к повторению: \(due.count)
                \(examples.isEmpty ? "Очередь пока пуста. Добавь новые слова через «Словарь новых слов»." : "Слова в ближайшей очереди:\n\(examples)")
                Открой раздел «Карточки», чтобы увидеть ответы и оценить сложность каждого слова. Оценка пересчитает следующий интервал.
                """
            case "Тренировка неправильных глаголов":
                let forms: [String: (String, String)] = [
                    "be": ("was/were", "been"), "become": ("became", "become"),
                    "begin": ("began", "begun"), "break": ("broke", "broken"),
                    "bring": ("brought", "brought"), "build": ("built", "built"),
                    "buy": ("bought", "bought"), "come": ("came", "come"),
                    "do": ("did", "done"), "drink": ("drank", "drunk"),
                    "eat": ("ate", "eaten"), "find": ("found", "found"),
                    "get": ("got", "got/gotten"), "give": ("gave", "given"),
                    "fly": ("flew", "flown"), "forget": ("forgot", "forgotten"),
                    "go": ("went", "gone"), "have": ("had", "had"),
                    "hear": ("heard", "heard"), "keep": ("kept", "kept"),
                    "know": ("knew", "known"), "leave": ("left", "left"),
                    "lose": ("lost", "lost"), "make": ("made", "made"),
                    "meet": ("met", "met"), "pay": ("paid", "paid"),
                    "put": ("put", "put"), "read": ("read", "read"),
                    "run": ("ran", "run"), "say": ("said", "said"),
                    "see": ("saw", "seen"), "sell": ("sold", "sold"),
                    "send": ("sent", "sent"), "sit": ("sat", "sat"),
                    "sleep": ("slept", "slept"), "speak": ("spoke", "spoken"),
                    "stand": ("stood", "stood"), "swim": ("swam", "swum"),
                    "take": ("took", "taken"), "teach": ("taught", "taught"),
                    "tell": ("told", "told"), "think": ("thought", "thought"),
                    "understand": ("understood", "understood"), "win": ("won", "won"),
                    "write": ("wrote", "written")
                ]
                let verb = a.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                if let correct = forms[verb] {
                    if b.isEmpty || extra.isEmpty {
                        toolOutput = "Глагол: \(verb)\nPast Simple: ______\nPast Participle: ______\n\nВведи Past Simple во второе поле, Past Participle — в поле заметок."
                    } else {
                        let pastInput = b.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                        let participleInput = extra.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                        let pastCorrect = correct.0.split(separator: "/").contains { String($0) == pastInput }
                        let participleCorrect = correct.1.split(separator: "/").contains { String($0) == participleInput }
                        toolOutput = "Глагол: \(verb)\nPast Simple: \(pastCorrect ? "верно" : "неверно · \(correct.0)")\nPast Participle: \(participleCorrect ? "верно" : "неверно · \(correct.1)")\n\nРезультат: \(pastCorrect && participleCorrect ? "обе формы верны" : "повтори обе формы и составь с ними предложения")."
                    }
                } else {
                    toolOutput = "Введи начальную форму одного из распространённых неправильных глаголов, например: go, see, write, take, begin, bring."
                }
            case "Синонимы и антонимы":
                let word = a.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                let dictionary: [String: (String, String)] = [
                    "happy": ("glad, cheerful", "sad, unhappy"), "big": ("large, huge", "small, tiny"),
                    "small": ("little, tiny", "large, huge"), "fast": ("quick, rapid", "slow"),
                    "beautiful": ("pretty, lovely", "ugly"), "easy": ("simple, effortless", "difficult, hard"),
                    "difficult": ("hard, challenging", "easy, simple"), "important": ("essential, significant", "unimportant, minor"),
                    "begin": ("start, commence", "finish, end"), "end": ("finish, complete", "begin, start"),
                    "brave": ("courageous, fearless", "cowardly, afraid"), "calm": ("peaceful, relaxed", "nervous, excited"),
                    "honest": ("truthful, sincere", "dishonest, deceitful"), "improve": ("develop, enhance", "worsen, damage"),
                    "interesting": ("engaging, fascinating", "boring, dull")
                ]
                if let entry = dictionary[word] {
                    toolOutput = "Слово: \(word)\nСинонимы: \(entry.0)\nАнтонимы: \(entry.1)\n\nПроверь значение в контексте предложения: одно слово может иметь несколько значений."
                } else {
                    toolOutput = "Для слова «\(a)» нет готовой пары в коротком словаре. Укажи контекст и подбери синоним и антоним по смыслу; затем сохрани их как карточку через «Словарь новых слов»."
                }
            case "Шаблон письма":
                toolOutput = """
                ШАБЛОН ПИСЬМА
                Тема и адресат: \(topic)
                Задача письма: \(context)

                Greeting:
                Dear …, / Hi …,

                Opening:
                Thank you for your letter/message. I’m writing to …

                Main part:
                • Answer every point in the task.
                • Add a reason or a short example.
                • Use linking words: firstly, also, however, because.

                Closing:
                Write back soon. / I look forward to hearing from you.
                Best wishes, / Yours faithfully,

                Проверь стиль, все пункты задания, абзацы, грамматику и требуемый объём.
                Черновик или требования: \(extra)
                """
            case "Ежедневная языковая заметка":
                let text = "Слово/выражение: \(topic)\nПеревод или правило: \(context)\nПример: \(extra)\n\nПовтори слово завтра, через 3 дня и через неделю."
                model.saveNote(Note(title: "Языковая заметка: \(topic)", text: text, subject: "Языки", kind: .material))
                toolOutput = "Языковая заметка сохранена в учебные материалы."
            case "План устного ответа":
                toolOutput = """
                ПЛАН УСТНОГО ОТВЕТА
                Тема: \(topic)
                Вопрос: \(context)
                1. Короткое вступление и тезис.
                2. Два аргумента или факта.
                3. Один конкретный пример.
                4. Логичный вывод.
                5. Проверь, что ответ укладывается в заданное время.
                Опорные слова: \(extra)
                """
            case "Тренировка связок в эссе":
                toolOutput = """
                СВЯЗКИ ДЛЯ ЭССЕ
                Начало: To begin with; First of all.
                Добавление: Moreover; Furthermore; In addition.
                Противопоставление: However; On the other hand.
                Пример: For example; For instance.
                Причина/результат: Because of this; Therefore; As a result.
                Вывод: To sum up; In conclusion.
                Тема эссе: \(topic)
                Позиция: \(context)
                """
            case "Разбор грамматической ошибки":
                toolOutput = """
                РАЗБОР ГРАММАТИЧЕСКОЙ ОШИБКИ
                Ошибочная фраза: \(topic)
                Предполагаемое правило: \(context)
                Исправленный вариант:
                Почему исходный вариант неверен:
                Ещё один пример:
                Моя заметка: \(extra)
                """
            case "Тренировка чтения":
                toolOutput = """
                ЧТЕНИЕ С ПОНИМАНИЕМ
                Текст/тема: \(topic)
                1. Определи главную мысль.
                2. Найди ключевые слова и незнакомую лексику.
                3. Раздели факты и мнение автора.
                4. Ответь на вопрос по тексту: \(context)
                5. Сформулируй краткое резюме своими словами.
                """
            case "Тренировка аудирования":
                toolOutput = """
                ПРАКТИКА АУДИРОВАНИЯ
                Тема аудио: \(topic)
                Задача: \(context)
                1. До прослушивания предположи содержание по теме.
                2. При первом прослушивании поймай основную мысль.
                3. При втором — выпиши имена, числа и ключевые детали.
                4. Не останавливай запись на каждом незнакомом слове.
                5. Сверь ответы с текстом/ключом, если он предоставлен.
                Сложные фрагменты: \(extra)
                """
            default:
                guard !a.isEmpty, !b.isEmpty else {
                    toolOutput = "Для сохранения языковой карточки заполни слово/выражение и перевод/правило."
                    return
                }
                FlashcardStore.shared.add(front: a, back: b + (extra.isEmpty ? "" : "\nПример: \(extra)"),
                                          subject: item.title.localizedCaseInsensitiveContains("англ") ? "Английский язык" : "Языки",
                                          deck: "Языковая практика · \(item.title)")
                toolOutput = "Слово или конструкция сохранены в карточки. Набор: «Языковая практика · \(item.title)». Следующее интервальное повторение будет рассчитано автоматически."
            }

        case "История и общество":
            if ["Карточки исторических дат", "Термины обществознания", "Экономические понятия", "Правовые понятия"].contains(item.title) {
                guard !a.isEmpty, !b.isEmpty else {
                    toolOutput = "Заполни первое поле (дата или термин) и второе поле (событие, определение или объяснение), чтобы сохранить карточку."
                    return
                }
                let deck = item.title
                FlashcardStore.shared.add(front: a, back: b + (extra.isEmpty ? "" : "\nДополнение: \(extra)"),
                                          subject: "История и обществознание", deck: deck)
                toolOutput = "Карточка «\(a)» добавлена в набор «\(deck)» и попадёт в интервальное повторение."
                return
            }
            let historyBody: String
            switch item.title {
            case "Хронологическая лента", "Проверка хронологии":
                let entries = extra.split(whereSeparator: \.isNewline).map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                let datedEntries = entries.enumerated().map { offset, entry -> (Int?, Int, String) in
                    let year = entry.range(of: #"-?\d{3,4}"#, options: .regularExpression).flatMap { Int(String(entry[$0])) }
                    return (year, offset, entry)
                }
                let orderedEntries: [String]
                if datedEntries.allSatisfy({ $0.0 != nil }) {
                    orderedEntries = datedEntries.sorted { lhs, rhs in
                        let leftYear = lhs.0 ?? 0
                        let rightYear = rhs.0 ?? 0
                        return leftYear == rightYear ? lhs.1 < rhs.1 : leftYear < rightYear
                    }.map { $0.2 }
                } else {
                    orderedEntries = entries
                }
                historyBody = """
                ХРОНОЛОГИЧЕСКАЯ ЛЕНТА · \(topic)
                Контекст: \(context)
                \(orderedEntries.isEmpty ? "Добавь события отдельными строками в формате «год — событие»." : orderedEntries.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n"))

                Проверка:
                • расположи события по возрастанию дат;
                • различай дату события и дату принятия документа;
                • проверь, что причины предшествуют последствиям.
                """
            case "Причины и последствия события":
                historyBody = """
                ПРИЧИННО-СЛЕДСТВЕННЫЙ РАЗБОР
                Событие: \(topic)
                Дата / эпоха: \(context)
                Долгосрочные предпосылки:
                Непосредственный повод:
                Участники и их интересы:
                Ближайшие последствия:
                Долгосрочные последствия:
                Что изменилось, а что осталось прежним?
                Факты для проверки: \(extra)
                """
            case "Сравнение исторических эпох", "Сравнение социальных институтов":
                historyBody = """
                СРАВНЕНИЕ
                Объект A: \(topic)
                Объект B: \(context)
                Критерии:
                1. Время и исторические условия.
                2. Устройство власти / организации.
                3. Экономика и общественные отношения.
                4. Повседневная жизнь.
                5. Общие черты и ключевые различия.
                Итог: объясни, почему различия возникли.
                Материал: \(extra)
                """
            case "Портрет исторической личности":
                historyBody = """
                ИСТОРИЧЕСКИЙ ПОРТРЕТ
                Личность: \(topic)
                Эпоха и страна: \(context)
                1. Происхождение и условия формирования взглядов.
                2. Цели и основные действия.
                3. Решения и их мотивы (по источникам).
                4. Результаты деятельности.
                5. Оценки современников и историков.
                Не подменяй факт личной оценкой. Источники/заметки: \(extra)
                """
            case "Разбор исторического источника":
                historyBody = """
                АНАЛИЗ ИСТОЧНИКА
                Документ / фрагмент: \(topic)
                Предполагаемая дата и контекст: \(context)
                1. Кто автор и кому адресован текст?
                2. Когда и при каких обстоятельствах он создан?
                3. Какова цель автора?
                4. Какие факты подтверждаются текстом?
                5. Чего источник не позволяет утверждать?
                Фрагмент / цитата для анализа: \(extra)
                """
            case "Аргумент и пример":
                historyBody = """
                ТЕЗИС — АРГУМЕНТ — ПРИМЕР
                Вопрос: \(topic)
                Позиция: \(context)
                Тезис (короткий прямой ответ):
                Аргумент (почему это верно):
                Конкретный исторический пример с датой:
                Объяснение связи примера с тезисом:
                Контраргумент и ответ на него:
                Черновик: \(extra)
                """
            case "План ответа по обществознанию":
                historyBody = """
                ПЛАН ОТВЕТА ПО ОБЩЕСТВОЗНАНИЮ
                Тема: \(topic)
                Формулировка задания: \(context)
                1. Дай определение ключевого понятия.
                2. Выдели основные признаки или функции.
                3. Покажи классификацию или виды.
                4. Приведи конкретный пример из общественной жизни.
                5. Объясни, как пример подтверждает тезис.
                Черновик: \(extra)
                """
            case "Историческая карта понятий":
                historyBody = """
                КАРТА ИСТОРИЧЕСКИХ ПОНЯТИЙ
                Центральное событие / эпоха: \(topic)
                Контекст: \(context)
                Связи для схемы:
                • предпосылки → причины → повод;
                • участники → цели → действия;
                • событие → изменения → последствия;
                • документы и даты → подтверждающие факты.
                Добавь стрелки «привело к», «повлияло на», «стало причиной».
                Материал: \(extra)
                """
            case "Связь события с контекстом":
                historyBody = """
                СОБЫТИЕ В ИСТОРИЧЕСКОМ КОНТЕКСТЕ
                Событие: \(topic)
                Дата: \(context)
                Что происходило в стране и мире до события?
                Какие экономические, политические и социальные условия влияли на него?
                Какие события шли параллельно?
                Почему событие важно для дальнейшего развития?
                Факты и заметки: \(extra)
                """
            case "Экономические понятия", "Правовые понятия", "Термины обществознания":
                historyBody = """
                КАРТОЧКА ПОНЯТИЯ
                Термин: \(topic)
                Раздел / контекст: \(context)
                Точное определение:
                Простое объяснение:
                Признаки или функции:
                Пример из жизни:
                Отличие от близкого понятия:
                Заметки: \(extra)
                """
            default:
                historyBody = """
                ИСТОРИЧЕСКИЙ РАЗБОР · \(item.title)
                Тема: \(topic)
                Дата / контекст: \(context)
                Определение или описание:
                Исторические условия:
                Причины и участники:
                Ключевые факты и даты:
                Последствия и значение:
                Источник для проверки фактов:
                Заметки: \(extra)
                """
            }
            model.saveNote(Note(title: "\(item.title): \(topic)", text: historyBody,
                                subject: "История и общество", kind: .material))
            toolOutput = historyBody + "\n\nСхема сохранена в учебные материалы."

        case "Планирование":
            let planBody: String
            switch item.title {
            case "Разделение большой задачи":
                let steps = max(3, min(8, duration / 10))
                planBody = """
                ДЕКОМПОЗИЦИЯ ЗАДАЧИ
                Цель: \(topic)
                Готовый результат: \(context)
                Разбей работу на \(steps) небольших этапов:
                \((1...steps).map { "\($0). Конкретное действие — результат этапа — критерий готовности." }.joined(separator: "\n"))
                Первый шаг должен занимать не более 10–15 минут.
                Черновые шаги: \(extra)
                """
            case "Матрица срочности и важности":
                planBody = """
                МАТРИЦА ПРИОРИТЕТОВ
                Задача: \(topic)
                Срок / последствия: \(context)
                • Важно и срочно — выполнить первым.
                • Важно, но не срочно — поставить в календарь.
                • Срочно, но менее важно — упростить или согласовать помощь.
                • Не срочно и не важно — отложить или убрать.
                Отнеси задачу к квадранту и объясни выбор: \(extra)
                """
            case "План недели", "План дня по приоритетам":
                planBody = """
                ПЛАНИРОВАНИЕ · \(item.title)
                Главная цель: \(topic)
                Обязательный результат: \(context)
                1. Выбери не более трёх главных задач.
                2. Сначала поставь задачи с фиксированным сроком.
                3. Оставь буфер между блоками и свободное время.
                4. Для каждой задачи определи минимальный следующий шаг.
                5. В конце дня перенеси только действительно незавершённое.
                Черновик расписания: \(extra)
                """
            case "Еженедельный обзор", "Итоги дня":
                planBody = """
                ОБЗОР · \(item.title)
                Что планировалось: \(topic)
                Что удалось завершить: \(context)
                Что перенесено и почему:
                Что оказалось сложнее ожиданий:
                Что стоит перестать делать / упростить:
                Три приоритета следующего периода:
                Заметки: \(extra)
                """
            case "Контроль дедлайнов":
                planBody = """
                ПРОВЕРКА СРОКОВ
                Задача: \(topic)
                Дедлайн: \(dueDate.formatted(date: .long, time: .omitted))
                Готовый результат: \(context)
                Контрольные точки: начало → черновик → проверка → сдача.
                Запас времени: оставь отдельный блок на исправления.
                Риски и зависимости: \(extra)
                """
            case "Цель недели", "Цель месяца":
                planBody = """
                ЦЕЛЬ · \(item.title)
                Формулировка: \(topic)
                Зачем это важно: \(context)
                Критерий результата: что конкретно будет готово или изменится?
                Промежуточные шаги:
                1. Первый небольшой шаг.
                2. Контрольная точка в середине периода.
                3. Проверка результата и корректировка.
                Что может помешать: \(extra)
                Дата обзора: \(dueDate.formatted(date: .long, time: .omitted))
                """
            case "Оценка времени на задачу":
                let parts = [duration * 20 / 100, duration * 60 / 100, duration * 20 / 100]
                planBody = """
                ОЦЕНКА ВРЕМЕНИ
                Задача: \(topic)
                Ожидаемый результат: \(context)
                Оценка: \(duration) минут.
                • Подготовка: около \(parts[0]) мин.
                • Основная работа: около \(parts[1]) мин.
                • Проверка и завершение: около \(parts[2]) мин.
                После выполнения сравни оценку с фактическим временем и сохрани более точную оценку.
                Заметки: \(extra)
                """
            case "Буфер между занятиями":
                planBody = """
                БУФЕР МЕЖДУ ЗАНЯТИЯМИ
                Предыдущее занятие: \(topic)
                Следующее занятие: \(context)
                Оставь время на переход, воду, подготовку материалов и непредвиденные задержки.
                Не заполняй весь промежуток задачами: буфер нужен для спокойной смены деятельности.
                Дополнительные условия: \(extra)
                """
            case "Подготовка к завтрашнему дню":
                planBody = """
                ПОДГОТОВКА К ЗАВТРА
                Главная задача: \(topic)
                Что важно не забыть: \(context)
                □ Проверить расписание и сроки.
                □ Подготовить учебники, тетради и материалы.
                □ Записать три главных дела.
                □ Уточнить, что нужно взять с собой.
                □ Оставить свободное время на непредвиденное.
                Заметки: \(extra)
                """
            case "Список дел на выходные":
                planBody = """
                ПЛАН ВЫХОДНЫХ
                Главный результат: \(topic)
                Обязательное дело: \(context)
                Распредели дела по блокам, но оставь достаточно свободного времени.
                1. Одно важное дело.
                2. Небольшие бытовые задачи.
                3. Подготовка к следующей неделе.
                4. Отдых и личные интересы.
                Дополнения: \(extra)
                """
            case "План свободного времени":
                planBody = """
                ПЛАН СВОБОДНОГО ВРЕМЕНИ
                Доступный период: \(topic)
                Что хотелось бы успеть: \(context)
                Выбери одну полезную активность и одну приятную активность.
                Не заполняй всё свободное время: оставь возможность изменить планы.
                Идеи: \(extra)
                """
            case "Перенос незавершённых дел":
                planBody = """
                ПЕРЕНОС ЗАДАЧИ
                Незавершённое дело: \(topic)
                Почему не завершено: \(context)
                Что уже сделано:
                Что осталось:
                Новый реалистичный срок: \(dueDate.formatted(date: .long, time: .omitted))
                Следующий шаг на 10–15 минут:
                Что изменить в плане, чтобы перенос не повторялся: \(extra)
                """
            default:
                planBody = """
                ПЛАН ЗАДАЧИ
                \(topic)
                Результат: \(context)
                Длительность: \(duration) мин
                Следующие шаги:
                \(extra.isEmpty ? "1. Подготовить материалы.\n2. Выполнить основную часть.\n3. Проверить результат." : extra)
                """
            }
            let note = Note(
                title: topic,
                text: planBody,
                subject: "",
                date: dueDate,
                kind: .homework,
                priority: priority == "Высокий" ? .high : priority == "Низкий" ? .low : .normal,
                reminderEnabled: reminderEnabled,
                estimatedMinutes: duration
            )
            model.saveNote(note)
            toolOutput = planBody + "\n\nЗадача сохранена в календарь на \(dueDate.formatted(date: .long, time: .omitted)). Приоритет: \(priority). Напоминание: \(reminderEnabled ? "включено" : "выключено")."

        case "Память и концентрация":
            if item.title == "Проверка долговременной памяти" {
                toolOutput = """
                ПРОВЕРКА ДОЛГОВРЕМЕННОЙ ПАМЯТИ
                Тема: \(topic)
                Цель: \(context)
                1. Закрой источник и запиши пять ключевых понятий по теме.
                2. Объясни каждое понятие своими словами.
                3. Покажи причинную или логическую связь между ними.
                4. Приведи один пример, которого не было в конспекте.
                5. Открой источник, отметь пропуски и запиши, что нужно повторить.
                Твой ответ для последующей проверки: \(extra)
                """
            } else {
                let focusPlan: String
                switch item.title {
                case "Техника одного дела", "Сессия без переключений":
                    focusPlan = "1. Запиши одну задачу и ожидаемый результат.\n2. Убери лишние вкладки и уведомления.\n3. Не переключайся до завершения выбранного блока.\n4. Запиши все посторонние мысли в список «позже»."
                case "Устранение отвлечений":
                    focusPlan = "1. Назови главный источник отвлечения.\n2. Удали или отложи его на время занятия.\n3. Подготовь нужные материалы заранее.\n4. Проверь, стало ли проще удерживать внимание."
                case "Метод Фейнмана":
                    focusPlan = "1. Объясни тему простыми словами без учебника.\n2. Найди место, где не хватает понимания.\n3. Вернись к источнику только по этому пробелу.\n4. Объясни ещё раз и приведи пример."
                case "План короткого перерыва", "Пауза для перезагрузки":
                    focusPlan = "Сделай спокойную паузу: встань, попей воды, посмотри вдаль и вернись к одному небольшому шагу. Перерыв не нужно превращать в соревнование."
                case "Повторение перед сном":
                    focusPlan = "1. Выбери одну небольшую тему, а не весь учебник.\n2. Попробуй вспомнить главные понятия без подсказки.\n3. Сверься с конспектом и отметь только пробелы.\n4. Не затягивай занятие: сон важен для восстановления и памяти."
                case "Утреннее вспоминание":
                    focusPlan = "1. До открытия конспекта запиши, что помнишь со вчера.\n2. Сформулируй три главных тезиса.\n3. Проверь точность по материалу.\n4. Добавь один вопрос для следующего повторения."
                case "Тренировка концентрации":
                    focusPlan = "Начни с короткого спокойного блока. Выбери один текст или задачу, отмечай момент переключения внимания и мягко возвращайся к цели. После блока оцени не скорость, а то, удалось ли завершить выбранный шаг."
                case "Разминка перед учёбой":
                    focusPlan = "1. Подготовь тетрадь и нужные материалы.\n2. Просмотри заголовки темы.\n3. Запиши, что уже знаешь.\n4. Сформулируй один вопрос, на который хочешь ответить во время занятия."
                case "Рефлексия после занятия":
                    focusPlan = "Ответь письменно: что сегодня стало понятнее? Какой пример помог? Где пришлось остановиться? Что повторить позже? Какой следующий шаг будет самым полезным?"
                case "Личный набор подсказок":
                    focusPlan = "Собери собственные короткие напоминания: сначала прочитать условие до конца; выписать данные и единицы; назвать правило; проверить каждый шаг; оценить, разумен ли ответ. Удали подсказки, которые не помогают именно в твоих задачах."
                case "Тихий режим занятия":
                    focusPlan = "Перед занятием включи системный режим «Фокусирование» или отключи отвлекающие уведомления средствами устройства. В приложении этот пункт не меняет системные настройки автоматически. Подготовь один материал и оставь способ связаться с близкими при необходимости."
                default:
                    focusPlan = "1. Сформулируй одну измеримую цель.\n2. Подготовь рабочее место и материалы.\n3. Работай выбранный блок без переключения задач.\n4. Отметь результат и запиши следующий шаг."
                }
                toolOutput = "ФОКУС-СЕССИЯ «\(topic)»\nЦель: \(context)\nДлительность: \(duration) минут\n\n\(focusPlan)\n\nПосле занятия: что получилось и что осталось непонятным?\n\(extra)"
            }

        case "Шахматы":
            if item.title == "Тренировка тактики" || item.title == "Тактический мотив дня" ||
               item.title == "Тренировка расчёта вариантов" {
                toolOutput = "Открой «Шахматы → задачи на мат» для решения позиции. Выбранный ход проверяется по легальным ходам, а не по текстовому шаблону."
            } else if item.title == "Поиск лучшего хода" || item.title == "Оценка позиции" {
                toolOutput = "Открой шахматную доску, выбери позицию и нажми «Подсказка». Для сохранённой партии открой историю и запусти анализ выбранной позиции."
            } else if item.title == "Разбор последней партии" || item.title == "Анализ упущенной возможности" {
                toolOutput = "Открой «Историю партий», выбери завершённую партию и используй просмотр ходов и анализ позиции. Запиши номер хода и альтернативу, которую предложил движок."
            } else {
                let chessBody: String
                switch item.title {
                case "Дневник шахматных ошибок", "Разбор последней партии":
                    chessBody = """
                    РАЗБОР ПАРТИИ
                    Партия / позиция: \(topic)
                    Ключевой момент: \(context)
                    1. В какой момент оценка позиции изменилась?
                    2. Какую угрозу я не заметил?
                    3. Какие кандидатные ходы стоило сравнить?
                    4. Что было сильнейшим ответом соперника?
                    5. Какое правило поможет избежать повторения ошибки?
                    Мои заметки: \(extra)
                    """
                case "Проверка безопасности короля":
                    chessBody = """
                    ЧЕК-ЛИСТ БЕЗОПАСНОСТИ КОРОЛЯ
                    Позиция: \(topic)
                    План: \(context)
                    • Есть ли открытые линии к королю?
                    • Какие диагонали и вертикали контролирует соперник?
                    • Достаточно ли защитников рядом с королём?
                    • Не ослабят ли пешечные ходы укрытие?
                    • Есть ли тактические шахи и жертвы?
                    Дополнения: \(extra)
                    """
                case "Контроль центра", "Развитие фигур":
                    chessBody = """
                    ПЛАН ДЕБЮТНОГО РАЗВИТИЯ
                    Дебют / позиция: \(topic)
                    Идея: \(context)
                    1. Борьба за центральные поля.
                    2. Развитие лёгких фигур на активные поля.
                    3. Рокировка и безопасность короля.
                    4. Не выводить ферзя без необходимости.
                    5. Проверить, не оставлена ли фигура без защиты.
                    План партии: \(extra)
                    """
                case "Тренировка эндшпиля":
                    chessBody = """
                    ПЛАН ТРЕНИРОВКИ ЭНДШПИЛЯ
                    Тип позиции: \(topic)
                    Цель: \(context)
                    • Активизируй короля.
                    • Определи проходные пешки и их поддержку.
                    • Сравни пешечные структуры.
                    • Рассчитай оппозицию и ключевые поля.
                    • Проверь, можно ли перевести позицию в выигранный или ничейный вариант.
                    Разбор: \(extra)
                    """
                case "Повторение дебюта":
                    chessBody = """
                    КАРТОЧКА ДЕБЮТНОЙ ПОДГОТОВКИ
                    Дебют: \(topic)
                    Вариант / ход: \(context)
                    Идея дебюта:
                    Типовой план белых:
                    Типовой план чёрных:
                    Типичная ошибка:
                    Какой ход нужно вспомнить без подсказки?
                    Заметки: \(extra)
                    """
                case "Тактический мотив дня", "Тренировка расчёта вариантов":
                    chessBody = """
                    ТАКТИЧЕСКАЯ ТРЕНИРОВКА
                    Мотив / позиция: \(topic)
                    Кандидатный ход: \(context)
                    Перед ходом проверь:
                    1. Все шахи.
                    2. Все взятия.
                    3. Все прямые угрозы.
                    4. Ответ соперника на каждый кандидат.
                    5. Конечную позицию после форсированной линии.
                    Варианты: \(extra)
                    """
                default:
                    chessBody = """
                    ШАХМАТНЫЙ ДНЕВНИК · \(item.title)
                    Тема / позиция: \(topic)
                    План или ключевой ход: \(context)
                    1. Какие есть шахи, взятия и прямые угрозы?
                    2. Какие фигуры не защищены?
                    3. Какой лучший ответ соперника?
                    4. Что изменится после размена?
                    5. Какой вывод применю в следующей партии?
                    Моя запись: \(extra)
                    """
                }
                model.saveNote(Note(title: chessBody.components(separatedBy: "\n").first ?? "Шахматный дневник",
                                    text: chessBody, subject: "Шахматы", kind: .material))
                toolOutput = chessBody + "\n\nЗапись сохранена в учебные материалы."
            }

        default:
            if item.title == "Личный глоссарий" {
                guard !a.isEmpty, !b.isEmpty else {
                    toolOutput = "Введи термин и его определение, чтобы добавить карточку в личный глоссарий."
                    return
                }
                FlashcardStore.shared.add(front: a, back: b, subject: "Личный глоссарий", deck: "Мои термины")
                toolOutput = "Термин «\(a)» добавлен в личный глоссарий и очередь интервального повторения."
                return
            }
            let personalBody: String
            switch item.title {
            case "Банк идей", "Идеи для проекта":
                personalBody = """
                БАНК ИДЕЙ
                Идея: \(topic)
                Для чего она нужна: \(context)
                Кому или чему принесёт пользу:
                Что потребуется:
                Самый маленький первый шаг:
                Как проверить, что идея работает:
                Дополнительные мысли: \(extra)
                """
            case "Лист достижений", "Маленькая победа дня":
                personalBody = """
                МОИ ДОСТИЖЕНИЯ
                Что получилось: \(topic)
                Почему это важно: \(context)
                Какие усилия помогли:
                Чему это меня научило:
                Следующий небольшой шаг:
                Заметки: \(extra)
                """
            case "Дневник благодарности":
                personalBody = """
                ДНЕВНИК БЛАГОДАРНОСТИ
                Что сегодня порадовало: \(topic)
                За что я благодарен: \(context)
                Какой человек или событие помогли:
                Что хорошее хочу повторить:
                Дополнение: \(extra)
                """
            case "Коллекция полезных ссылок":
                personalBody = """
                КОЛЛЕКЦИЯ МАТЕРИАЛОВ
                Название ресурса: \(topic)
                Ссылка или адрес: \(context)
                Для какой темы пригодится:
                Что именно нужно посмотреть:
                Надёжность и дата проверки:
                Заметки: \(extra)
                """
            case "Список вопросов на потом":
                personalBody = """
                СПИСОК ВОПРОСОВ
                Вопрос: \(topic)
                Почему он возник: \(context)
                Что уже известно:
                Где искать надёжный ответ:
                Когда вернуться к вопросу: \(dueDate.formatted(date: .long, time: .omitted))
                Дополнение: \(extra)
                """
            case "Цифровая уборка заметок":
                let titleGroups = Dictionary(grouping: model.data.notes.filter {
                    !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }) {
                    $0.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        .lowercased()
                        .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                }
                let duplicates = titleGroups.values
                    .filter { $0.count > 1 }
                    .sorted { $0.count > $1.count }
                    .prefix(8)
                let duplicateLines = duplicates.map {
                    "• \($0.first?.title ?? "Без названия") — \($0.count) записей"
                }.joined(separator: "\n")
                personalBody = """
                ОТЧЁТ ЦИФРОВОЙ УБОРКИ
                Область: \(topic)
                Желаемый результат: \(context)
                Всего заметок: \(model.data.notes.count)
                Возможные дубликаты по названию:
                \(duplicateLines.isEmpty ? "Совпадений по названию не найдено." : duplicateLines)

                Рекомендуемый порядок:
                1. Открой совпадающие записи и сравни их содержимое.
                2. Сохрани уникальные детали и источники.
                3. Удали только действительно лишние копии.
                4. Переименуй записи так, чтобы различать предмет и тему.
                Заметки: \(extra)
                """
            case "Архив завершённых целей":
                let completedTasks = PlannerPlusStore.shared.tasks.filter(\.isDone).prefix(10)
                let completedNotes = model.data.notes.filter(\.done).prefix(10)
                let taskLines = completedTasks.map { "• \($0.title)" }.joined(separator: "\n")
                let noteLines = completedNotes.map { "• \($0.title)" }.joined(separator: "\n")
                personalBody = """
                АРХИВ ЗАВЕРШЁННЫХ ЦЕЛЕЙ
                Отмеченные выполненными задачи:
                \(taskLines.isEmpty ? "Пока нет завершённых задач в планировщике." : taskLines)

                Выполненные учебные записи:
                \(noteLines.isEmpty ? "Пока нет выполненных записей в календаре." : noteLines)

                Итог / новая цель: \(topic)
                Результат или чему научился: \(context)
                Дополнение: \(extra)
                """
            case "Мои учебные открытия":
                personalBody = """
                УЧЕБНОЕ ОТКРЫТИЕ
                Что я понял: \(topic)
                Почему это оказалось интересным: \(context)
                Пример или доказательство:
                С какой другой темой это связано:
                Как проверить, что я запомнил:
                Заметки: \(extra)
                """
            case "Список книг и материалов":
                personalBody = """
                СПИСОК ДЛЯ ЧТЕНИЯ И ИЗУЧЕНИЯ
                Материал: \(topic)
                Автор / ссылка / предмет: \(context)
                Зачем хочу изучить:
                Главная мысль после чтения:
                Что стоит законспектировать:
                Заметки: \(extra)
                """
            case "Отслеживание привычки":
                guard !a.isEmpty else {
                    toolOutput = "Введи название привычки в первое поле, например «читать 10 минут»."
                    return
                }
                let habitName = String(a.prefix(80))
                let habitKey = "schoolplanner.habit.\(habitName.lowercased())"
                var habit = UserDefaults.standard.data(forKey: habitKey)
                    .flatMap { try? JSONDecoder().decode(SP150HabitRecord.self, from: $0) }
                    ?? SP150HabitRecord(name: habitName, target: b, checkInDays: [])
                habit.name = habitName
                if !b.isEmpty { habit.target = b }
                let todayKey = DayKey.string(Date())
                let alreadyCheckedIn = habit.checkInDays.contains(todayKey)
                if !alreadyCheckedIn { habit.checkInDays.append(todayKey) }
                habit.checkInDays = Array(Set(habit.checkInDays)).sorted().suffix(1_000).map { $0 }
                if let data = try? JSONEncoder().encode(habit) {
                    UserDefaults.standard.set(data, forKey: habitKey)
                }
                let checkedDays = Set(habit.checkInDays)
                var streak = 0
                let startOffset = checkedDays.contains(todayKey) ? 0 : 1
                for offset in startOffset..<min(366, startOffset + 366) {
                    guard let day = Calendar.current.date(byAdding: .day, value: -offset, to: Date()),
                          checkedDays.contains(DayKey.string(day)) else { break }
                    streak += 1
                }
                toolOutput = """
                ТРЕКЕР ПРИВЫЧКИ
                Привычка: \(habit.name)
                Цель: \(habit.target.isEmpty ? "не указана" : habit.target)
                Сегодня: \(alreadyCheckedIn ? "уже отмечено" : "выполнение отмечено")
                Всего дней с отметкой: \(habit.checkInDays.count)
                Текущая серия: \(streak) дн.
                Заметка: \(extra.isEmpty ? "—" : extra)
                """
                return
            case "План полезной привычки":
                personalBody = """
                ПЛАН ПРИВЫЧКИ
                Привычка: \(topic)
                Когда или после какого события: \(context)
                Минимальная версия на занятый день:
                Как отмечать выполнение:
                Что может помешать и какой есть запасной вариант:
                Дата пересмотра: \(dueDate.formatted(date: .long, time: .omitted))
                Заметки: \(extra)
                """
            case "Месячная рефлексия":
                personalBody = """
                ИТОГИ МЕСЯЦА
                Главное событие: \(topic)
                Самый важный результат: \(context)
                Чему научился:
                Что было сложным и почему:
                Что хочу сохранить в следующем месяце:
                Один реалистичный приоритет:
                Дополнение: \(extra)
                """
            default:
                personalBody = """
                ЛИЧНАЯ ЗАПИСЬ · \(item.title)
                Тема: \(topic)
                Следующий шаг: \(context)
                Дата проверки: \(dueDate.formatted(date: .long, time: .omitted))
                Материал:
                \(extra)
                """
            }
            model.saveNote(Note(title: topic, text: personalBody, kind: .material))
            toolOutput = personalBody + "\n\nЗапись сохранена в личные учебные материалы."
        }
    }

}
