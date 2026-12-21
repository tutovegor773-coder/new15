import SwiftUI
import Charts
import SceneKit
import UIKit
import Security
import WebKit
import Vision

// MARK: - Карточки для запоминания

struct StudyFlashcard: Codable, Identifiable, Hashable {
    var id = UUID()
    var front: String
    var back: String
    var subject: String
    var intervalDays = 0
    var dueAt = Date()
    var reviewCount = 0
}

@MainActor
final class FlashcardStore: ObservableObject {
    static let shared = FlashcardStore()
    @Published private(set) var cards: [StudyFlashcard] = []
    private let storageKey = "schoolplanner.flashcards.v1"

    private init() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let saved = try? JSONDecoder().decode([StudyFlashcard].self, from: data) else { return }
        cards = saved
    }

    var dueCards: [StudyFlashcard] {
        cards.filter { $0.dueAt <= Date() }.sorted { $0.dueAt < $1.dueAt }
    }

    func add(front: String, back: String, subject: String) {
        let q = front.trimmingCharacters(in: .whitespacesAndNewlines)
        let a = back.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !a.isEmpty else { return }
        cards.insert(StudyFlashcard(front: q, back: a, subject: subject), at: 0)
        persist()
    }

    func remove(_ card: StudyFlashcard) {
        cards.removeAll { $0.id == card.id }
        persist()
    }

    func review(_ card: StudyFlashcard, remembered: Bool) {
        guard let index = cards.firstIndex(where: { $0.id == card.id }) else { return }
        var updated = cards[index]
        updated.reviewCount += 1
        if remembered {
            updated.intervalDays = min(updated.intervalDays == 0 ? 1 : updated.intervalDays * 2, 30)
            updated.dueAt = Calendar.current.date(byAdding: .day, value: updated.intervalDays, to: Date()) ?? Date()
        } else {
            updated.intervalDays = 0
            updated.dueAt = Date().addingTimeInterval(60 * 60)
        }
        cards[index] = updated
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(cards) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}

struct FlashcardsHomeView: View {
    @StateObject private var store = FlashcardStore.shared
    @State private var search = ""
    @State private var showComposer = false
    @State private var showReview = false
    @State private var reviewSet: [StudyFlashcard] = []

    private var filtered: [StudyFlashcard] {
        guard !search.isEmpty else { return store.cards }
        return store.cards.filter {
            $0.front.localizedCaseInsensitiveContains(search) ||
            $0.back.localizedCaseInsensitiveContains(search) ||
            $0.subject.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 10) {
                        metric("Всего", "\(store.cards.count)", "rectangle.on.rectangle.fill")
                        metric("К повторению", "\(store.dueCards.count)", "clock.arrow.circlepath")
                    }
                    Button {
                        reviewSet = store.dueCards.isEmpty ? store.cards : store.dueCards
                        showReview = !reviewSet.isEmpty
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(store.dueCards.isEmpty ? "Быстрая тренировка" : "Повторить карточки")
                                    .font(.headline)
                                Text(store.dueCards.isEmpty ? "Пройди созданные наборы ещё раз" : "\(store.dueCards.count) карточек уже готовы")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 34)).foregroundStyle(.cyan)
                        }
                        .padding(16)
                        .liquidGlassSurface(cornerRadius: 20, tint: .cyan)
                    }
                    .buttonStyle(.plain)
                    HStack {
                        Text("Мои карточки").font(.title3.bold())
                        Spacer()
                        Button { showComposer = true } label: {
                            Label("Добавить", systemImage: "plus").font(.subheadline.weight(.semibold))
                        }
                    }
                    TextField("Поиск по вопросу, ответу или предмету", text: $search)
                        .textFieldStyle(.roundedBorder)
                    if filtered.isEmpty {
                        ContentUnavailableView(
                            search.isEmpty ? "Пока нет карточек" : "Ничего не найдено",
                            systemImage: "rectangle.on.rectangle",
                            description: Text(search.isEmpty ? "Создай первую карточку с вопросом на одной стороне и ответом на другой." : "Попробуй изменить запрос.")
                        )
                        .padding(.top, 24)
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(filtered) { card in
                                HStack(alignment: .top, spacing: 12) {
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(card.front).font(.headline)
                                        Text(card.subject).font(.caption).foregroundStyle(.cyan)
                                        Text(card.back).font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
                                        Text(card.dueAt > Date() ? "Следующее повторение: \(card.dueAt.formatted(date: .abbreviated, time: .shortened))" : "Готова к повторению")
                                            .font(.caption2).foregroundStyle(.tertiary)
                                    }
                                    Spacer(minLength: 0)
                                    Button(role: .destructive) { store.remove(card) } label: {
                                        Image(systemName: "trash").font(.caption).foregroundStyle(.secondary)
                                    }
                                    .accessibilityLabel("Удалить карточку")
                                }
                                .padding(14)
                                .liquidGlassSurface(cornerRadius: 17, tint: .blue)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(BackgroundView())
            .navigationTitle("Карточки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showComposer = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showComposer) { FlashcardComposerView() }
            .sheet(isPresented: $showReview) { FlashcardReviewView(cards: reviewSet) }
        }
    }

    private func metric(_ title: String, _ value: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).foregroundStyle(.cyan)
            Text(value).font(.title2.bold().monospacedDigit())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .liquidGlassSurface(cornerRadius: 17, tint: .cyan)
    }
}

private struct FlashcardComposerView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var front = ""
    @State private var back = ""
    @State private var subject = "Общее"

    private let subjects = ["Общее", "Математика", "Физика", "Химия", "Биология", "История", "География", "Русский язык", "Английский язык"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Лицевая сторона") {
                    TextField("Вопрос или термин", text: $front, axis: .vertical)
                        .lineLimit(2...5)
                }
                Section("Обратная сторона") {
                    TextField("Ответ или объяснение", text: $back, axis: .vertical)
                        .lineLimit(3...7)
                }
                Section("Предмет") {
                    Picker("Категория", selection: $subject) {
                        ForEach(subjects, id: \.self) { Text($0).tag($0) }
                    }
                }
            }
            .navigationTitle("Новая карточка")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        FlashcardStore.shared.add(front: front, back: back, subject: subject)
                        dismiss()
                    }
                    .disabled(front.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                              back.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

private struct FlashcardReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var flipped = false
    let cards: [StudyFlashcard]

    private var current: StudyFlashcard? { cards.indices.contains(index) ? cards[index] : nil }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if let card = current {
                    HStack {
                        Text(card.subject).font(.caption.weight(.semibold)).foregroundStyle(.cyan)
                        Spacer()
                        Text("\(index + 1) из \(cards.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal)
                    Spacer()
                    Button {
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.75)) { flipped.toggle() }
                    } label: {
                        ZStack {
                            VStack(spacing: 18) {
                                Text("ВОПРОС")
                                    .font(.caption.weight(.bold)).tracking(1.3).foregroundStyle(.cyan)
                                Text(card.front)
                                    .font(.title2.weight(.semibold))
                                    .multilineTextAlignment(.center)
                                    .foregroundStyle(.primary)
                                    .frame(maxWidth: .infinity, minHeight: 230)
                                Text("Нажми, чтобы перевернуть")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            .opacity(flipped ? 0 : 1)

                            VStack(spacing: 18) {
                                Text("ОТВЕТ")
                                    .font(.caption.weight(.bold)).tracking(1.3).foregroundStyle(.cyan)
                                Text(card.back)
                                    .font(.title2.weight(.semibold))
                                    .multilineTextAlignment(.center)
                                    .foregroundStyle(.primary)
                                    .frame(maxWidth: .infinity, minHeight: 230)
                                Text("Нажми, чтобы увидеть вопрос")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                            .opacity(flipped ? 1 : 0)
                        }
                        .padding(24)
                        .liquidGlassSurface(cornerRadius: 28, tint: .cyan)
                        .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (x: 0, y: 1, z: 0))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    HStack(spacing: 12) {
                        Button {
                            grade(card, remembered: false)
                        } label: {
                            Label("Повторить", systemImage: "arrow.counterclockwise")
                                .frame(maxWidth: .infinity).padding(.vertical, 12)
                        }
                        .buttonStyle(.bordered)
                        Button {
                            grade(card, remembered: true)
                        } label: {
                            Label("Помню", systemImage: "checkmark")
                                .frame(maxWidth: .infinity).padding(.vertical, 12)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.cyan)
                    }
                } else {
                    ContentUnavailableView("Карточки закончились", systemImage: "checkmark.seal.fill",
                                           description: Text("Повторение завершено. Новые интервалы сохранены."))
                    Button("Готово") { dismiss() }.buttonStyle(.borderedProminent)
                }
            }
            .padding(18)
            .background(BackgroundView())
            .navigationTitle("Повторение")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Закрыть") { dismiss() } } }
        }
    }

    private func grade(_ card: StudyFlashcard, remembered: Bool) {
        FlashcardStore.shared.review(card, remembered: remembered)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            if index + 1 < cards.count {
                index += 1
                flipped = false
            } else {
                index = cards.count
            }
        }
    }
}

// MARK: - Аналитика накопленных результатов

private struct StudyTopicStat: Identifiable {
    let subject: String
    let title: String
    let correct: Int
    let total: Int
    var id: String { subject + ":" + title }
    var accuracy: Double { total == 0 ? 0 : Double(correct) / Double(total) * 100 }
}

private struct StudySubjectStat: Identifiable {
    let title: String
    let correct: Int
    let total: Int
    var id: String { title }
    var accuracy: Double { total == 0 ? 0 : Double(correct) / Double(total) * 100 }
}

private struct DailyAttemptStat: Identifiable {
    let day: Date
    let correct: Int
    let total: Int
    var id: Date { day }
    var accuracy: Double { total == 0 ? 0 : Double(correct) / Double(total) * 100 }
}

struct StudyAnalyticsView: View {
    @ObservedObject private var store = StudyStore.shared
    @StateObject private var flashcards = FlashcardStore.shared
    @State private var periodDays = 7

    private static let topicLookup: [String: (subject: String, topic: String)] = {
        var result: [String: (subject: String, topic: String)] = [:]
        for subject in StudySubject.allCases {
            for grade in subject.grades {
                guard let course = StudyLibrary.course(subject, grade: grade) else { continue }
                for topic in course.topics {
                    for question in topic.questions {
                        result[question.id] = (subject.title, topic.title)
                    }
                }
            }
        }
        return result
    }()

    private var answered: Int { store.results.count }
    private var accuracy: Double {
        guard answered > 0 else { return 0 }
        return Double(store.totalCorrect) / Double(answered) * 100
    }

    private var topicStats: [StudyTopicStat] {
        var grouped: [String: (subject: String, title: String, total: Int, correct: Int)] = [:]
        for (questionID, result) in store.results {
            guard let meta = Self.topicLookup[questionID] else { continue }
            let key = meta.subject + "\u{1F}" + meta.topic
            var value = grouped[key] ?? (meta.subject, meta.topic, 0, 0)
            value.total += 1
            value.correct += result == 1 ? 1 : 0
            grouped[key] = value
        }
        return grouped.values
            .map { StudyTopicStat(subject: $0.subject, title: $0.title, correct: $0.correct, total: $0.total) }
            .sorted {
                if $0.accuracy == $1.accuracy { return $0.total > $1.total }
                return $0.accuracy < $1.accuracy
            }
    }

    private var subjectStats: [StudySubjectStat] {
        var grouped: [String: (total: Int, correct: Int)] = [:]
        for topic in topicStats {
            var value = grouped[topic.subject] ?? (0, 0)
            value.total += topic.total
            value.correct += topic.correct
            grouped[topic.subject] = value
        }
        return grouped.keys.sorted().compactMap { title in
            guard let value = grouped[title] else { return nil }
            return StudySubjectStat(title: title, correct: value.correct, total: value.total)
        }
        .sorted { $0.accuracy > $1.accuracy }
    }

    private var dailyStats: [DailyAttemptStat] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let start = calendar.date(byAdding: .day, value: 1 - periodDays, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        var totals: [Date: (total: Int, correct: Int)] = [:]
        for attempt in store.attempts where attempt.date >= start && attempt.date < end {
            let day = calendar.startOfDay(for: attempt.date)
            var value = totals[day] ?? (0, 0)
            value.total += 1
            value.correct += attempt.isCorrect ? 1 : 0
            totals[day] = value
        }
        return (0..<periodDays).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start),
                  let value = totals[day], value.total > 0 else { return nil }
            return DailyAttemptStat(day: day, correct: value.correct, total: value.total)
        }
    }

    private var attemptsInPeriod: Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let start = calendar.date(byAdding: .day, value: 1 - periodDays, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        return store.attempts.filter { $0.date >= start && $0.date < end }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Аналитика обучения").font(.title2.bold())
                        Text("Точность по последнему ответу каждой задачи, сильные и слабые темы, а также история новых попыток.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16).liquidGlassSurface(cornerRadius: 20, tint: .blue)

                    HStack(spacing: 10) {
                        stat("Ответы сегодня", "\(store.answeredToday)", "calendar")
                        stat("Заданий с результатом", "\(answered)", "checkmark.circle")
                    }
                    HStack(spacing: 10) {
                        stat("Верно", "\(store.totalCorrect)", "checkmark.seal")
                        stat("Ошибки", "\(store.wrongCount)", "exclamationmark.circle")
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Точность по заданиям").font(.headline)
                            Spacer()
                            Text("\(Int(accuracy))%").font(.title2.bold().monospacedDigit()).foregroundStyle(.cyan)
                        }
                        ProgressView(value: accuracy, total: 100).tint(.cyan)
                        Text("Учитывается последний сохранённый результат каждого уникального вопроса.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(16).liquidGlassSurface(cornerRadius: 18, tint: .cyan)

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Динамика попыток").font(.headline)
                            Spacer()
                            Picker("Период", selection: $periodDays) {
                                Text("7 дней").tag(7)
                                Text("30 дней").tag(30)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 142)
                        }

                        if store.attempts.isEmpty {
                            ContentUnavailableView(
                                "История только начинается",
                                systemImage: "chart.xyaxis.line",
                                description: Text("Начиная с этой версии приложение сохраняет дату каждой попытки. Старые результаты остаются в общей сводке, но без выдуманных дат.")
                            )
                            .frame(minHeight: 150)
                        } else if dailyStats.isEmpty {
                            ContentUnavailableView(
                                "За этот период попыток нет",
                                systemImage: "calendar",
                                description: Text("Продолжай решать задания — график будет обновляться автоматически.")
                            )
                            .frame(minHeight: 150)
                        } else {
                            Chart(dailyStats) { item in
                                AreaMark(
                                    x: .value("День", item.day),
                                    y: .value("Точность", item.accuracy)
                                )
                                .foregroundStyle(Color.cyan.opacity(0.16))
                                LineMark(
                                    x: .value("День", item.day),
                                    y: .value("Точность", item.accuracy)
                                )
                                .foregroundStyle(Color.cyan)
                                .lineStyle(StrokeStyle(lineWidth: 2.5))
                                PointMark(
                                    x: .value("День", item.day),
                                    y: .value("Точность", item.accuracy)
                                )
                                .foregroundStyle(Color.cyan)
                            }
                            .chartYScale(domain: 0.0...100.0)
                            .frame(height: 190)
                            Text("\(attemptsInPeriod) попыток за выбранный период")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(16).liquidGlassSurface(cornerRadius: 18, tint: .blue)

                    if !subjectStats.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Результаты по предметам").font(.headline)
                            ForEach(subjectStats) { item in
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text(item.title).font(.subheadline.weight(.semibold))
                                        Spacer()
                                        Text("\(Int(item.accuracy))% · \(item.total)")
                                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                    }
                                    ProgressView(value: item.accuracy, total: 100).tint(.cyan)
                                }
                            }
                        }
                        .padding(16).liquidGlassSurface(cornerRadius: 18, tint: .cyan)
                    }

                    if !topicStats.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Темы, которым стоит уделить внимание").font(.headline)
                            ForEach(Array(topicStats.prefix(5))) { item in
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack(alignment: .firstTextBaseline) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.title).font(.subheadline.weight(.semibold))
                                            Text(item.subject).font(.caption2).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Text("\(Int(item.accuracy))%")
                                            .font(.subheadline.bold().monospacedDigit())
                                            .foregroundStyle(item.accuracy < 60 ? .orange : .cyan)
                                    }
                                    ProgressView(value: item.accuracy, total: 100)
                                        .tint(item.accuracy < 60 ? .orange : .cyan)
                                }
                            }
                        }
                        .padding(16).liquidGlassSurface(cornerRadius: 18, tint: .purple)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Карточки").font(.headline)
                        HStack {
                            Label("Всего", systemImage: "rectangle.on.rectangle")
                            Spacer()
                            Text("\(flashcards.cards.count)").bold().monospacedDigit()
                        }
                        HStack {
                            Label("Ожидают повторения", systemImage: "clock")
                            Spacer()
                            Text("\(flashcards.dueCards.count)").bold().monospacedDigit()
                        }
                    }
                    .padding(16).liquidGlassSurface(cornerRadius: 18, tint: .purple)
                }
                .padding(16)
            }
            .background(BackgroundView())
            .navigationTitle("Аналитика")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func stat(_ title: String, _ value: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).foregroundStyle(.cyan)
            Text(value).font(.title2.bold().monospacedDigit())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14).liquidGlassSurface(cornerRadius: 16, tint: .blue)
    }
}

// MARK: - Достижения без штрафа за пропущенные дни

private struct LearningAchievement: Identifiable {
    let id: String
    let title: String
    let detail: String
    let icon: String
}

@MainActor
private final class AchievementTracker: ObservableObject {
    static let shared = AchievementTracker()
    @Published private(set) var unlocked: [String: Date] = [:]
    private let key = "schoolplanner.achievements.v1"

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([String: Date].self, from: data) {
            unlocked = saved
        }
    }

    func refresh() {
        let study = StudyStore.shared
        let cards = FlashcardStore.shared.cards.count
        let checks: [(String, Bool)] = [
            ("first-answer", study.results.count >= 1),
            ("ten-answers", study.results.count >= 10),
            ("fifty-answers", study.results.count >= 50),
            ("first-correct", study.totalCorrect >= 1),
            ("ten-cards", cards >= 10),
            ("three-day-streak", study.streak >= 3)
        ]
        for (id, passed) in checks where passed && unlocked[id] == nil {
            unlocked[id] = Date()
        }
        if let data = try? JSONEncoder().encode(unlocked) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

private struct LearningAchievementRow: View {
    let item: LearningAchievement
    let unlockedAt: Date?

    var body: some View {
        let isUnlocked = unlockedAt != nil
        HStack(spacing: 12) {
            achievementIcon(isUnlocked: isUnlocked)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.headline)
                Text(item.detail).font(.caption).foregroundStyle(.secondary)
                unlockDate
            }
            Spacer(minLength: 4)
            statusIcon(isUnlocked: isUnlocked)
        }
        .padding(14)
        .liquidGlassSurface(cornerRadius: 17, tint: isUnlocked ? .purple : .gray)
    }

    private func achievementIcon(isUnlocked: Bool) -> some View {
        Image(systemName: item.icon)
            .font(.title2)
            .foregroundStyle(isUnlocked ? Color.yellow : Color.secondary)
            .frame(width: 48, height: 48)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder
    private var unlockDate: some View {
        if let unlockedAt {
            Text("Получено \(unlockedAt.formatted(date: .abbreviated, time: .omitted))")
                .font(.caption2)
                .foregroundStyle(.cyan)
        } else {
            Text("Ещё впереди")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    private func statusIcon(isUnlocked: Bool) -> some View {
        Image(systemName: isUnlocked ? "checkmark.seal.fill" : "lock.fill")
            .foregroundStyle(isUnlocked ? Color.green : Color.secondary)
    }
}

struct LearningAchievementsView: View {
    @StateObject private var tracker = AchievementTracker.shared
    private let items = [
        LearningAchievement(id: "first-answer", title: "Первый шаг", detail: "Сохранён первый результат тренировки.", icon: "sparkle"),
        LearningAchievement(id: "ten-answers", title: "Уверенный старт", detail: "Сохранены результаты 10 разных вопросов.", icon: "10.circle.fill"),
        LearningAchievement(id: "fifty-answers", title: "Исследователь знаний", detail: "Сохранены результаты 50 разных вопросов.", icon: "brain.head.profile"),
        LearningAchievement(id: "first-correct", title: "Верное решение", detail: "Первый правильный ответ.", icon: "checkmark.seal.fill"),
        LearningAchievement(id: "ten-cards", title: "Коллекционер знаний", detail: "Создано 10 карточек для повторения.", icon: "rectangle.stack.fill"),
        LearningAchievement(id: "three-day-streak", title: "Ритм обучения", detail: "Три учебных дня подряд. Перерывы не отнимают уже полученные достижения.", icon: "flame.fill")
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Отмечай собственный прогресс. Уже открытые достижения остаются с тобой — пропущенные дни не отнимают награды.")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .padding(15).liquidGlassSurface(cornerRadius: 18, tint: .purple)
                    ForEach(items) { item in
                        LearningAchievementRow(item: item, unlockedAt: tracker.unlocked[item.id])
                    }
                }
                .padding(16)
            }
            .background(BackgroundView())
            .navigationTitle("Достижения")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { tracker.refresh() }
        }
    }
}

// MARK: - Космос: интерактивная сцена с трёхмерными планетами

private struct LearningPlanet: Identifiable {
    let id: String
    let name: String
    let diameter: String
    let distance: String
    let fact: String
    let color: UIColor
}

private enum SolarSystemSceneFactory {
    static let shared = make()

    static func make() -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor(red: 0.012, green: 0.018, blue: 0.055, alpha: 1)
        let root = scene.rootNode

        let sunMaterial = SCNMaterial()
        sunMaterial.diffuse.contents = UIColor.systemOrange
        sunMaterial.emission.contents = UIColor(red: 1.0, green: 0.32, blue: 0.035, alpha: 1)
        sunMaterial.roughness.contents = 0.8
        let sun = SCNNode(geometry: SCNSphere(radius: 0.78))
        sun.geometry?.materials = [sunMaterial]
        root.addChildNode(sun)

        let planets: [(CGFloat, CGFloat, UIColor, TimeInterval)] = [
            (2.0, 0.13, UIColor(red: 0.58, green: 0.56, blue: 0.52, alpha: 1), 9),
            (2.7, 0.20, UIColor(red: 0.86, green: 0.64, blue: 0.36, alpha: 1), 13),
            (3.5, 0.22, UIColor.systemBlue, 17),
            (4.4, 0.17, UIColor.systemRed, 22),
            (5.8, 0.48, UIColor(red: 0.82, green: 0.65, blue: 0.43, alpha: 1), 31),
            (7.2, 0.40, UIColor(red: 0.78, green: 0.69, blue: 0.48, alpha: 1), 40),
            (8.5, 0.31, UIColor(red: 0.40, green: 0.78, blue: 0.83, alpha: 1), 50),
            (9.7, 0.30, UIColor(red: 0.22, green: 0.36, blue: 0.88, alpha: 1), 60)
        ]

        for (index, item) in planets.enumerated() {
            let orbit = SCNNode(geometry: SCNTorus(ringRadius: item.0, pipeRadius: 0.008))
            orbit.geometry?.firstMaterial?.diffuse.contents = UIColor.white.withAlphaComponent(0.22)
            orbit.eulerAngles.x = .pi / 2
            root.addChildNode(orbit)

            let pivot = SCNNode()
            root.addChildNode(pivot)
            let material = SCNMaterial()
            material.diffuse.contents = item.2
            material.roughness.contents = 0.72
            material.metalness.contents = 0.04
            let sphere = SCNNode(geometry: SCNSphere(radius: item.1))
            sphere.geometry?.materials = [material]
            sphere.position = SCNVector3(Float(item.0), 0, 0)
            pivot.addChildNode(sphere)

            if index == 5 {
                let ringMaterial = SCNMaterial()
                ringMaterial.diffuse.contents = UIColor(red: 0.77, green: 0.69, blue: 0.53, alpha: 0.75)
                let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.57, pipeRadius: 0.045))
                ring.geometry?.materials = [ringMaterial]
                ring.position = sphere.position
                ring.eulerAngles.x = .pi / 2.7
                pivot.addChildNode(ring)
            }

            let rotation = SCNAction.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: item.3)
            pivot.runAction(.repeatForever(rotation))
        }

        for i in 0..<90 {
            let x = Float((i * 37) % 31 - 15)
            let y = Float((i * 19) % 23 - 11)
            let z = Float((i * 13) % 37 - 18)
            let star = SCNNode(geometry: SCNSphere(radius: 0.012))
            let material = SCNMaterial()
            material.diffuse.contents = UIColor.white.withAlphaComponent(0.75)
            material.emission.contents = UIColor.white.withAlphaComponent(0.55)
            star.geometry?.materials = [material]
            star.position = SCNVector3(x, y, z)
            root.addChildNode(star)
        }

        let lightNode = SCNNode()
        let light = SCNLight()
        light.type = .omni
        light.intensity = 1150
        lightNode.light = light
        lightNode.position = SCNVector3(0, 7, 5)
        root.addChildNode(lightNode)

        let cameraNode = SCNNode()
        cameraNode.camera = SCNCamera()
        cameraNode.position = SCNVector3(0, 11, 24)
        cameraNode.constraints = [SCNLookAtConstraint(target: root)]
        root.addChildNode(cameraNode)
        return scene
    }
}

private struct SpaceMission: Identifiable {
    let id: String
    let title: String
    let period: String
    let detail: String
}

struct SolarSystemView: View {
    @State private var selected = 2
    private let missions = [
        SpaceMission(id: "apollo11", title: "Apollo 11", period: "1969", detail: "Первая пилотируемая высадка людей на Луну. Миссия стала важной вехой в истории космонавтики."),
        SpaceMission(id: "voyager1", title: "Voyager 1", period: "Запущен в 1977", detail: "Автоматический аппарат исследовал внешние планеты и продолжил полёт за пределы гелиосферы."),
        SpaceMission(id: "juno", title: "Juno", period: "У Юпитера с 2016", detail: "Изучает атмосферу, гравитационное и магнитное поля крупнейшей планеты Солнечной системы."),
        SpaceMission(id: "perseverance", title: "Perseverance", period: "На Марсе с 2021", detail: "Марсоход исследует геологию Марса и собирает образцы пород для будущих исследовательских программ.")
    ]
    private let planets: [LearningPlanet] = [
        .init(id: "mercury", name: "Меркурий", diameter: "4 879 км", distance: "57,9 млн км", fact: "Самая близкая к Солнцу планета. Из-за почти отсутствующей атмосферы её поверхность сильно нагревается и остывает.", color: .gray),
        .init(id: "venus", name: "Венера", diameter: "12 104 км", distance: "108,2 млн км", fact: "Плотная атмосфера Венеры создаёт мощный парниковый эффект. Средняя температура поверхности выше, чем на Меркурии.", color: .orange),
        .init(id: "earth", name: "Земля", diameter: "12 742 км", distance: "149,6 млн км", fact: "На Земле существует большое количество жидкой воды на поверхности и известная нам жизнь.", color: .systemBlue),
        .init(id: "mars", name: "Марс", diameter: "6 779 км", distance: "227,9 млн км", fact: "Марс имеет тонкую атмосферу, полярные шапки и следы древней воды на поверхности.", color: .systemRed),
        .init(id: "jupiter", name: "Юпитер", diameter: "139 820 км", distance: "778,6 млн км", fact: "Крупнейшая планета Солнечной системы. Юпитер — газовый гигант с мощными атмосферными потоками.", color: .brown),
        .init(id: "saturn", name: "Сатурн", diameter: "116 460 км", distance: "1 433,5 млн км", fact: "Сатурн известен системой колец, состоящих преимущественно из частиц водяного льда и пыли.", color: .systemYellow),
        .init(id: "uranus", name: "Уран", diameter: "50 724 км", distance: "2 872,5 млн км", fact: "Ось вращения Урана сильно наклонена, поэтому планета как будто вращается на боку.", color: .cyan),
        .init(id: "neptune", name: "Нептун", diameter: "49 244 км", distance: "4 495 млн км", fact: "Нептун — далёкий ледяной гигант с очень быстрыми ветрами в атмосфере.", color: .blue)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SceneView(scene: SolarSystemSceneFactory.shared, options: [.allowsCameraControl, .autoenablesDefaultLighting])
                        .frame(height: 320)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(alignment: .bottomLeading) {
                            Text("Модель с условными размерами и расстояниями")
                                .font(.caption2.weight(.medium))
                                .padding(9)
                                .background(.ultraThinMaterial, in: Capsule())
                                .padding(12)
                        }
                    Text("Планеты").font(.title3.bold())
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 9) {
                            ForEach(Array(planets.enumerated()), id: \.element.id) { index, planet in
                                Button { selected = index } label: {
                                    VStack(spacing: 7) {
                                        Circle().fill(Color(uiColor: planet.color))
                                            .frame(width: 28, height: 28)
                                            .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 1))
                                        Text(planet.name).font(.caption.weight(.semibold))
                                    }
                                    .padding(12)
                                    .liquidGlassSurface(cornerRadius: 16, tint: Color(uiColor: planet.color))
                                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected == index ? Color.cyan : .clear, lineWidth: 1.5))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    let planet = planets[selected]
                    VStack(alignment: .leading, spacing: 9) {
                        Text(planet.name).font(.title2.bold())
                        HStack {
                            Label("Диаметр: \(planet.diameter)", systemImage: "circle.dotted")
                            Spacer()
                        }
                        .font(.subheadline)
                        HStack {
                            Label("От Солнца: \(planet.distance)", systemImage: "sun.max")
                        }
                        .font(.subheadline)
                        Text(planet.fact).font(.body).foregroundStyle(.secondary)
                    }
                    .padding(16).liquidGlassSurface(cornerRadius: 20, tint: Color(uiColor: planet.color))

                    VStack(alignment: .leading, spacing: 11) {
                        Text("Космические миссии").font(.title3.bold())
                        ForEach(missions) { mission in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(mission.title).font(.headline)
                                    Spacer()
                                    Text(mission.period).font(.caption2).foregroundStyle(.cyan)
                                }
                                Text(mission.detail).font(.subheadline).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(13)
                            .liquidGlassSurface(cornerRadius: 15, tint: .indigo)
                        }
                    }
                }
                .padding(16)
            }
            .background(BackgroundView())
            .navigationTitle("Солнечная система")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Виртуальная лаборатория

private enum LabExperiment: String, CaseIterable, Identifiable {
    case freeFall = "Свободное падение"
    case newton = "Второй закон Ньютона"
    case ohm = "Закон Ома"
    case hooke = "Закон Гука"
    case pressure = "Давление"
    case density = "Плотность"
    case heat = "Количество теплоты"
    var id: String { rawValue }
}

struct PhysicsLabView: View {
    @State private var experiment: LabExperiment = .freeFall
    @State private var height = 25.0
    @State private var gravity = 9.8
    @State private var mass = 2.0
    @State private var acceleration = 3.0
    @State private var voltage = 12.0
    @State private var resistance = 6.0
    @State private var stiffness = 100.0
    @State private var extensionLength = 0.1
    @State private var pressureForce = 50.0
    @State private var surfaceArea = 0.02
    @State private var densityMass = 2.0
    @State private var volume = 0.001
    @State private var heatedMass = 1.0
    @State private var specificHeatCapacity = 4200.0
    @State private var temperatureChange = 10.0

    private var result: (formula: String, value: String, explanation: String) {
        switch experiment {
        case .freeFall:
            let time = sqrt(2 * height / gravity)
            let speed = sqrt(2 * gravity * height)
            return ("t = √(2h / g)", String(format: "t = %.2f с · v = %.2f м/с", time, speed),
                    "Модель идеализирует движение без сопротивления воздуха.")
        case .newton:
            return ("F = m · a", String(format: "F = %.2f Н", mass * acceleration),
                    "Сила равна произведению массы тела на его ускорение.")
        case .ohm:
            let current = voltage / resistance
            return ("I = U / R", String(format: "I = %.2f А · P = %.2f Вт", current, voltage * current),
                    "Расчёт для простого участка цепи с постоянным сопротивлением.")
        case .hooke:
            return ("F = k · Δx", String(format: "F = %.2f Н", stiffness * extensionLength),
                    "Для малых упругих деформаций сила упругости пропорциональна удлинению пружины.")
        case .pressure:
            let pressure = pressureForce / surfaceArea
            return ("p = F / S", String(format: "p = %.0f Па · %.2f кПа", pressure, pressure / 1000),
                    "Давление зависит от силы, действующей перпендикулярно поверхности, и площади контакта.")
        case .density:
            return ("ρ = m / V", String(format: "ρ = %.1f кг/м³", densityMass / volume),
                    "Плотность показывает массу вещества в единице объёма.")
        case .heat:
            return ("Q = c · m · ΔT", String(format: "Q = %.0f Дж", specificHeatCapacity * heatedMass * temperatureChange),
                    "Модель нагревания без фазового перехода и потерь тепла в окружающую среду.")
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Эксперимент").font(.headline)
                        Picker("Эксперимент", selection: $experiment) {
                            ForEach(LabExperiment.allCases) { item in Text(item.rawValue).tag(item) }
                        }
                        .pickerStyle(.menu)
                        .tint(.cyan)
                    }
                    .padding(15).liquidGlassSurface(cornerRadius: 18, tint: .cyan)

                    VStack(alignment: .leading, spacing: 15) {
                        switch experiment {
                        case .freeFall:
                            slider("Высота", value: $height, range: 1...100, unit: "м")
                            slider("Ускорение свободного падения", value: $gravity, range: 1...20, unit: "м/с²")
                        case .newton:
                            slider("Масса", value: $mass, range: 0.1...20, unit: "кг")
                            slider("Ускорение", value: $acceleration, range: 0.1...15, unit: "м/с²")
                        case .ohm:
                            slider("Напряжение", value: $voltage, range: 1...48, unit: "В")
                            slider("Сопротивление", value: $resistance, range: 1...100, unit: "Ом")
                        case .hooke:
                            slider("Жёсткость пружины", value: $stiffness, range: 10...500, unit: "Н/м")
                            slider("Удлинение", value: $extensionLength, range: 0.01...0.5, unit: "м")
                        case .pressure:
                            slider("Сила давления", value: $pressureForce, range: 1...1000, unit: "Н")
                            slider("Площадь поверхности", value: $surfaceArea, range: 0.001...0.1, unit: "м²")
                        case .density:
                            slider("Масса вещества", value: $densityMass, range: 0.1...20, unit: "кг")
                            slider("Объём", value: $volume, range: 0.0001...0.01, unit: "м³")
                        case .heat:
                            slider("Масса", value: $heatedMass, range: 0.1...5, unit: "кг")
                            slider("Удельная теплоёмкость", value: $specificHeatCapacity, range: 100...4500, unit: "Дж/(кг·°C)")
                            slider("Изменение температуры", value: $temperatureChange, range: 1...100, unit: "°C")
                        }
                    }
                    .padding(16).liquidGlassSurface(cornerRadius: 20, tint: .blue)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Результат модели").font(.headline)
                        Text(result.formula).font(.system(.title2, design: .rounded, weight: .bold)).foregroundStyle(.cyan)
                        Text(result.value).font(.title3.bold().monospacedDigit())
                        Text(result.explanation).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18).liquidGlassSurface(cornerRadius: 20, tint: .purple)

                    Text("Меняй параметры — расчёт обновляется сразу. Значения предназначены для учебного моделирования, а не для управления реальным оборудованием.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(16)
            }
            .background(BackgroundView())
            .navigationTitle("Виртуальная лаборатория")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.subheadline.weight(.medium))
                Spacer()
                Text(String(format: "%.1f %@", value.wrappedValue, unit))
                    .font(.subheadline.monospacedDigit()).foregroundStyle(.cyan)
            }
            Slider(value: value, in: range).tint(.cyan)
        }
    }
}

// MARK: - Контекстный ИИ-репетитор во встроенном браузере

struct TutorPageContext: Codable, Equatable {
    var title: String
    var url: String
    var text: String
    var selectedText: String
    var imageDescriptions: String
    var visualText: String = ""

    var promptContext: String {
        [
            "Заголовок страницы: \(title)",
            "Адрес: \(url)",
            selectedText.isEmpty ? "" : "Выделенный фрагмент: \(selectedText)",
            text.isEmpty ? "Текст страницы недоступен для чтения." : "Текст страницы:\n\(text)",
            imageDescriptions.isEmpty ? "" : "Подписи изображений: \(imageDescriptions)",
            visualText.isEmpty ? "" : "Распознанный текст видимой области страницы (OCR):\n\(visualText)"
        ].filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
}

extension BrowserTab {
    func capturePageContext() {
        let script = """
        (() => {
          const body = document.body ? (document.body.innerText || '') : '';
          const selected = window.getSelection ? String(window.getSelection()) : '';
          const images = Array.from(document.images || [])
            .map(image => image.alt || image.title || '')
            .filter(Boolean).slice(0, 16).join('; ');
          return {
            title: document.title || '',
            url: location.href || '',
            text: body.replace(/\\s+/g, ' ').slice(0, 16000),
            selectedText: selected.slice(0, 5000),
            imageDescriptions: images
          };
        })()
        """
        webView.evaluateJavaScript(script) { [weak self] value, _ in
            guard let self, let payload = value as? [String: Any] else { return }
            let context = TutorPageContext(
                title: payload["title"] as? String ?? self.title,
                url: payload["url"] as? String ?? self.currentURL,
                text: payload["text"] as? String ?? "",
                selectedText: payload["selectedText"] as? String ?? "",
                imageDescriptions: payload["imageDescriptions"] as? String ?? ""
            )
            Task { @MainActor in self.pageContext = context }
        }
    }

    /// Распознаёт текст в текущем видимом снимке WKWebView на устройстве.
    /// Это помогает с изображениями заданий, у которых нет доступного alt-текста.
    func recognizeVisiblePageText(completion: @escaping (String?) -> Void) {
        webView.takeSnapshot(with: nil) { [weak self] image, _ in
            guard let self, let cgImage = image?.cgImage else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true
            do {
                try VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([request])
                let recognized = (request.results ?? [])
                    .compactMap { $0.topCandidates(1).first?.string }
                    .joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                DispatchQueue.main.async {
                    var context = self.pageContext ?? TutorPageContext(
                        title: self.title,
                        url: self.currentURL,
                        text: "",
                        selectedText: "",
                        imageDescriptions: ""
                    )
                    context.visualText = recognized
                    self.pageContext = context
                    completion(recognized.isEmpty ? nil : recognized)
                }
            } catch {
                DispatchQueue.main.async { completion(nil) }
            }
        }
    }
}

struct TutorMessage: Codable, Identifiable {
    var id = UUID()
    let role: String
    let text: String
    let date: Date
}

private enum TutorConversationStorage {
    static func key(_ url: String) -> String {
        let encoded = Data(url.utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
        return "schoolplanner.tutor.conversation.\(encoded)"
    }

    static func load(_ url: String) -> [TutorMessage] {
        guard let data = UserDefaults.standard.data(forKey: key(url)),
              let messages = try? JSONDecoder().decode([TutorMessage].self, from: data) else { return [] }
        return messages
    }

    static func save(_ messages: [TutorMessage], for url: String) {
        guard !url.isEmpty, let data = try? JSONEncoder().encode(messages) else { return }
        UserDefaults.standard.set(data, forKey: key(url))
    }
}

private enum TutorKeychain {
    private static let service = Bundle.main.bundleIdentifier ?? "SchoolPlanner"
    private static let account = "ai-compatible-api-key"

    static func read() -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let value = String(data: data, encoding: .utf8) else { return "" }
        return value
    }

    @discardableResult
    static func save(_ value: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        guard !value.isEmpty else { return true }
        var attributes = query
        attributes[kSecValueData as String] = Data(value.utf8)
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }
}

private enum TutorConfiguration {
    static var endpoint: String { UserDefaults.standard.string(forKey: "schoolplanner.tutor.endpoint") ?? "" }
    static var model: String { UserDefaults.standard.string(forKey: "schoolplanner.tutor.model") ?? "" }
    static var isReady: Bool {
        guard let url = URL(string: endpoint),
              let scheme = url.scheme?.lowercased(),
              let host = url.host, !host.isEmpty,
              !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !TutorKeychain.read().isEmpty else { return false }
        let local = host == "localhost" || host == "127.0.0.1"
        return scheme == "https" || (scheme == "http" && local)
    }

    static func save(endpoint: String, model: String, key: String) -> Bool {
        UserDefaults.standard.set(endpoint.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "schoolplanner.tutor.endpoint")
        UserDefaults.standard.set(model.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "schoolplanner.tutor.model")
        return TutorKeychain.save(key.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

private struct TutorAPIMessage: Encodable {
    let role: String
    let content: String
}

private enum TutorCompletionClient {
    static func ask(question: String, context: String, history: [TutorMessage]) async throws -> String {
        guard TutorConfiguration.isReady,
              let url = URL(string: TutorConfiguration.endpoint) else { throw TutorClientError.notConfigured }
        let key = TutorKeychain.read()
        let system = """
        Ты — учебный репетитор SchoolPlanner. Объясняй материал на русском языке простыми словами и по шагам.
        Сначала опирайся на контекст страницы. Не придумывай условие, числа, формулы или варианты ответа, которых нет в контексте.
        Если текст страницы недоступен или неполон, прямо скажи об этом и попроси вставить условие или прислать изображение.
        Для математических и физических задач используй структуру: дано, найти, тема, формулы, пошаговое решение, проверка и ответ.
        Не выдавай неподтверждённые догадки за факты. Помогай понять ход решения, а не только получить результат.
        """
        var messages = [TutorAPIMessage(role: "system", content: system)]
        messages.append(contentsOf: history.suffix(10).map { TutorAPIMessage(role: $0.role, content: $0.text) })
        let userContent = """
        Контекст открытой страницы:
        \(context.prefix(14000))

        Вопрос ученика:
        \(question)
        """
        messages.append(TutorAPIMessage(role: "user", content: userContent))

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 45
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let body: [String: Any] = [
            "model": TutorConfiguration.model,
            "messages": messages.map { ["role": $0.role, "content": $0.content] },
            "temperature": 0.2,
            "max_tokens": 1300
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw TutorClientError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            let detail = String(data: data, encoding: .utf8) ?? ""
            throw TutorClientError.server("Сервис вернул HTTP \(http.statusCode). \(detail.prefix(240))")
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TutorClientError.invalidResponse
        }
        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private enum TutorClientError: LocalizedError {
    case notConfigured
    case invalidResponse
    case server(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "ИИ-репетитор не подключён. Настрой совместимый HTTPS API."
        case .invalidResponse: return "Сервис вернул ответ в неподдерживаемом формате."
        case .server(let message): return message
        }
    }
}

private struct TutorConnectionSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var endpoint = TutorConfiguration.endpoint
    @State private var model = TutorConfiguration.model
    @State private var key = TutorKeychain.read()
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Совместимый API") {
                    TextField("HTTPS endpoint /v1/chat/completions", text: $endpoint)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                    TextField("Название модели", text: $model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("API-ключ", text: $key)
                    Text("Ключ хранится в системном Keychain. Для публичного сервиса используй собственный защищённый сервер-посредник; не встраивай секреты в исходники приложения.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }
                Section {
                    Button("Сохранить подключение") {
                        guard let url = URL(string: endpoint),
                              let scheme = url.scheme?.lowercased(),
                              let host = url.host, !host.isEmpty,
                              scheme == "https" || (scheme == "http" && (host == "localhost" || host == "127.0.0.1")) else {
                            error = "Укажи корректный HTTPS endpoint. HTTP разрешён только для localhost."
                            return
                        }
                        guard !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                              !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                            error = "Нужно заполнить модель и API-ключ."
                            return
                        }
                        guard TutorConfiguration.save(endpoint: endpoint, model: model, key: key) else {
                            error = "Не удалось сохранить ключ в Keychain."
                            return
                        }
                        dismiss()
                    }
                    .disabled(endpoint.isEmpty || model.isEmpty || key.isEmpty)
                }
            }
            .navigationTitle("Подключение ИИ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Готово") { dismiss() } } }
        }
    }
}

private struct TutorPanel: View {
    @ObservedObject var tab: BrowserTab
    let collapse: () -> Void
    @EnvironmentObject private var model: AppModel
    @State private var savedMessageIDs: Set<UUID> = []
    @State private var draft = ""
    @State private var messages: [TutorMessage] = []
    @State private var activeURL = ""
    @State private var isSending = false
    @State private var error: String?
    @State private var showSettings = false
    @State private var isRecognizingScreen = false
    @FocusState private var inputFocused: Bool

    var body: some View {
        VStack(spacing: 9) {
            HStack(spacing: 9) {
                Image(systemName: "brain.head.profile")
                    .font(.title3).foregroundStyle(.cyan)
                    .frame(width: 34, height: 34)
                    .background(Color.cyan.opacity(0.14), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text("ИИ-репетитор").font(.headline)
                    Text(TutorConfiguration.isReady ? "Подключённый учебный помощник" : "Нужно настроить подключение")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    messages.removeAll()
                    TutorConversationStorage.save([], for: activeURL)
                    error = nil
                } label: { Image(systemName: "trash") }
                    .accessibilityLabel("Очистить диалог и начать новое объяснение")
                Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Настройки ИИ")
                Button(action: collapse) { Image(systemName: "chevron.down") }
                    .accessibilityLabel("Свернуть репетитора")
            }

            if let context = tab.pageContext {
                HStack(spacing: 6) {
                    Image(systemName: "doc.text.viewfinder").foregroundStyle(.cyan)
                    Text("Страница: (context.text.count) · OCR: (context.visualText.count) символов")
                        .lineLimit(1)
                    Spacer()
                    Button("Обновить") { tab.capturePageContext() }.font(.caption)
                }
                .font(.caption2).foregroundStyle(.secondary)
            } else {
                Text("Текст страницы ещё не получен. Можно обновить контекст или вставить условие вручную.")
                    .font(.caption2).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button {
                isRecognizingScreen = true
                tab.recognizeVisiblePageText { recognized in
                    isRecognizingScreen = false
                    if recognized == nil {
                        error = "На видимой области не удалось распознать текст. Вставь условие вручную или выдели текст на странице."
                    } else {
                        error = "Текст видимой области добавлен в контекст репетитора."
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    if isRecognizingScreen { ProgressView().tint(.cyan) }
                    Image(systemName: "viewfinder")
                    Text(isRecognizingScreen ? "Распознаю текст…" : "Распознать текст с экрана")
                }
                .font(.caption.weight(.semibold))
            }
            .disabled(isRecognizingScreen)

            if let error {
                Text(error).font(.caption2).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading)
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 9) {
                    if messages.isEmpty {
                        Text("Спроси, что требуется в задании, попроси объяснить решение или уточни непонятный шаг.")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 90, alignment: .center)
                    }
                    ForEach(messages) { message in
                        HStack {
                            if message.role == "assistant" { messageBubble(message); Spacer(minLength: 20) }
                            else { Spacer(minLength: 20); messageBubble(message) }
                        }
                    }
                    if isSending {
                        HStack(spacing: 8) {
                            ProgressView().tint(.cyan)
                            Text("Репетитор разбирает вопрос…").font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(10)
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    quickQuestion("Что требуется?")
                    quickQuestion("Объясни по шагам")
                    quickQuestion("Почему эта формула?")
                    quickQuestion("Проверь моё решение")
                }
            }

            HStack(alignment: .bottom, spacing: 8) {
                TextField("Вопрос или условие задания…", text: $draft, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($inputFocused)
                    .padding(10)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                Button(action: send) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 30)).foregroundStyle(.cyan)
                }
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSending)
                .accessibilityLabel("Отправить вопрос")
            }
        }
        .padding(13)
        .background {
            RoundedRectangle(cornerRadius: 23, style: .continuous)
                .fill(Color(red: 0.025, green: 0.04, blue: 0.10).opacity(0.93))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: 23).stroke(LinearGradient(colors: [.white.opacity(0.32), .cyan.opacity(0.34), .purple.opacity(0.18)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
        .shadow(color: .cyan.opacity(0.12), radius: 22, y: 8)
        .onAppear {
            tab.capturePageContext()
            synchronizeConversation()
        }
        .onChange(of: tab.currentURL) { _, _ in
            isSending = false
            synchronizeConversation()
        }
        .sheet(isPresented: $showSettings) { TutorConnectionSettingsView().presentationDetents([.medium, .large]) }
    }

    private func messageBubble(_ message: TutorMessage) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(message.role == "assistant" ? "Репетитор" : "Ты")
                .font(.caption2.weight(.bold)).foregroundStyle(message.role == "assistant" ? .cyan : .secondary)
            Text(message.text).font(.subheadline).textSelection(.enabled)
            if message.role == "assistant" {
                HStack {
                    Spacer()
                    Button {
                        UIPasteboard.general.string = message.text
                    } label: {
                        Label("Копировать", systemImage: "doc.on.doc").font(.caption2)
                    }
                    Button {
                        model.saveNote(Note(title: "Разбор: (tab.title)", text: message.text))
                        savedMessageIDs.insert(message.id)
                    } label: {
                        Label(savedMessageIDs.contains(message.id) ? "Сохранено" : "В материалы",
                              systemImage: savedMessageIDs.contains(message.id) ? "checkmark.circle.fill" : "bookmark")
                            .font(.caption2)
                    }
                    .disabled(savedMessageIDs.contains(message.id))
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(message.role == "assistant" ? Color.cyan.opacity(0.10) : Color.white.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 14))
    }

    private func quickQuestion(_ title: String) -> some View {
        Button(title) { draft = title; send() }
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 0.7))
            .disabled(isSending)
    }

    private func synchronizeConversation() {
        let nextURL = tab.currentURL
        guard !nextURL.isEmpty, nextURL != activeURL else { return }
        if !activeURL.isEmpty { TutorConversationStorage.save(messages, for: activeURL) }
        activeURL = nextURL
        messages = TutorConversationStorage.load(nextURL)
        error = nil
    }

    private func send() {
        let question = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !isSending else { return }
        guard TutorConfiguration.isReady else {
            error = "ИИ не подключён. Открой настройки и укажи совместимый endpoint, модель и ключ. Ответы-заглушки не используются."
            showSettings = true
            return
        }
        let history = messages
        let userMessage = TutorMessage(role: "user", text: question, date: Date())
        messages.append(userMessage)
        TutorConversationStorage.save(messages, for: activeURL)
        draft = ""
        inputFocused = false
        isSending = true
        error = nil

        let context = tab.pageContext?.promptContext ?? "Контекст страницы пока не получен. Не делай предположений о содержимом задания."
        let conversationURL = activeURL
        Task {
            do {
                let answer = try await TutorCompletionClient.ask(question: question, context: context, history: history)
                let reply = TutorMessage(role: "assistant", text: answer, date: Date())
                if activeURL == conversationURL {
                    messages.append(reply)
                    TutorConversationStorage.save(messages, for: conversationURL)
                    isSending = false
                } else {
                    var previousConversation = TutorConversationStorage.load(conversationURL)
                    previousConversation.append(reply)
                    TutorConversationStorage.save(previousConversation, for: conversationURL)
                }
            } catch {
                if activeURL == conversationURL {
                    self.error = error.localizedDescription
                    isSending = false
                }
            }
        }
    }
}

struct BrowserTutorOverlay: View {
    @ObservedObject var tab: BrowserTab
    @State private var expanded = false
    @State private var floatingOffset = CGSize.zero
    @GestureState private var dragTranslation = CGSize.zero

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottomTrailing) {
                if expanded {
                    TutorPanel(tab: tab) {
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) { expanded = false }
                    }
                    .frame(width: min(max(260, proxy.size.width - 24), 390),
                           height: min(max(270, proxy.size.height * 0.70), 490))
                    .padding(.trailing, 12)
                    .padding(.bottom, 12)
                    .transition(.scale(scale: 0.88, anchor: .bottomTrailing).combined(with: .opacity))
                    .zIndex(2)
                } else {
                    Button {
                        tab.capturePageContext()
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) { expanded = true }
                    } label: {
                        Image(systemName: "brain.head.profile")
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 54, height: 54)
                            .background {
                                Circle()
                                    .fill(LinearGradient(colors: [Color.cyan.opacity(0.96), Color.blue.opacity(0.92), Color.purple.opacity(0.92)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .background(.ultraThinMaterial, in: Circle())
                            }
                            .overlay(Circle().stroke(Color.white.opacity(0.42), lineWidth: 1))
                            .shadow(color: .cyan.opacity(0.34), radius: 16, y: 5)
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 18)
                    .padding(.bottom, 18)
                    .offset(x: floatingOffset.width + dragTranslation.width,
                            y: floatingOffset.height + dragTranslation.height)
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 12)
                            .updating($dragTranslation) { value, state, _ in state = value.translation }
                            .onEnded { value in
                                floatingOffset.width += value.translation.width
                                floatingOffset.height += value.translation.height
                            }
                    )
                    .transition(.scale(scale: 0.72, anchor: .bottomTrailing).combined(with: .opacity))
                    .zIndex(2)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
