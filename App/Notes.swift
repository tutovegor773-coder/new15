import SwiftUI
import PhotosUI
import QuickLook
import UniformTypeIdentifiers

// MARK: - Вспомогательное

struct PreviewItem: Identifiable {
    let id = UUID()
    let url: URL
}

extension ScheduleEngine {
    /// Ближайший день, когда есть урок по предмету (сегодняшний, если он ещё не закончился).
    func nextDate(ofSubject subject: String, from ref: Date = Date()) -> Date? {
        let start = cal.startOfDay(for: ref)
        let key = subject.lowercased()
        for i in 0..<42 {
            guard let d = cal.date(byAdding: .day, value: i, to: start) else { continue }
            if lessons(on: d).contains(where: { $0.subject.lowercased() == key && $0.end > ref }) { return d }
        }
        return nil
    }
}

/// Просмотр фото и файлов (PDF, документы и т. д.) средствами системы.
struct QuickLookView: UIViewControllerRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator { Coordinator(url: url) }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let c = QLPreviewController()
        c.dataSource = context.coordinator
        return c
    }

    func updateUIViewController(_ uiViewController: QLPreviewController, context: Context) {}

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}

// MARK: - Вложения

struct AttachmentThumb: View {
    let attachment: NoteAttachment
    var size: CGFloat = 68
    @State private var image: UIImage?

    var body: some View {
        Group {
            if attachment.isImage {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Color.gray.opacity(0.2)
                }
            } else {
                VStack(spacing: 3) {
                    Image(systemName: "doc.fill").font(.title3)
                    Text(attachment.title)
                        .font(.system(size: 9))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
                .padding(4)
            }
        }
        .frame(width: size, height: size)
        .background(.thinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .task(id: attachment.id) {
            guard attachment.isImage else { return }
            let url = Store.attachmentURL(attachment)
            let thumb = await Task.detached { () -> UIImage? in
                UIImage(contentsOfFile: url.path)?.preparingThumbnail(of: CGSize(width: 200, height: 200))
            }.value
            image = thumb
        }
    }
}

struct AttachmentStrip: View {
    let attachments: [NoteAttachment]
    var onPreview: (URL) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(attachments) { a in
                    AttachmentThumb(attachment: a)
                        .onTapGesture { onPreview(Store.attachmentURL(a)) }
                }
            }
        }
    }
}

// MARK: - Вкладка «Заметки»

struct NotesView: View {
    @EnvironmentObject var model: AppModel
    @State private var filter = 0          // 0 — актуальные, 1 — выполненные, 2 — все
    @State private var editing: Note?
    @State private var preview: PreviewItem?
    @State private var searchText = ""
    @State private var showOverdueOnly = false
    @AppStorage("notes.pinned.ids.v1") private var pinnedIDsRaw = ""

    private var pinnedIDs: Set<String> {
        Set(pinnedIDsRaw.split(separator: "\n").map(String.init))
    }

    private var shown: [Note] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let today = Calendar.current.startOfDay(for: Date())
        let filtered = model.data.notes.enumerated().filter { _, note in
            let matchesStatus: Bool
            switch filter {
            case 0: matchesStatus = !note.done
            case 1: matchesStatus = note.done
            default: matchesStatus = true
            }
            guard matchesStatus else { return false }

            if showOverdueOnly {
                guard !note.done, let date = note.date, date < today else { return false }
            }
            guard !query.isEmpty else { return true }
            let searchable = [
                note.title, note.text, note.subject,
                note.attachments.map(\.title).joined(separator: " ")
            ].joined(separator: " ").lowercased()
            return searchable.contains(query)
        }
        return filtered
            .sorted { lhs, rhs in
                let leftPinned = pinnedIDs.contains(lhs.element.id.uuidString)
                let rightPinned = pinnedIDs.contains(rhs.element.id.uuidString)
                if leftPinned != rightPinned { return leftPinned }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    private func isPinned(_ note: Note) -> Bool {
        pinnedIDs.contains(note.id.uuidString)
    }

    private func togglePinned(_ note: Note) {
        var ids = pinnedIDs
        if ids.contains(note.id.uuidString) {
            ids.remove(note.id.uuidString)
        } else {
            ids.insert(note.id.uuidString)
        }
        pinnedIDsRaw = ids.sorted().joined(separator: "\n")
    }

    private func delete(_ note: Note) {
        model.deleteNote(note)
        if pinnedIDs.contains(note.id.uuidString) {
            var ids = pinnedIDs
            ids.remove(note.id.uuidString)
            pinnedIDsRaw = ids.sorted().joined(separator: "\n")
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    FeatureCategoryLink(group: "Личное пространство", title: "Личные инструменты", icon: "sparkles", tint: .purple)
                }
                .listRowBackground(Color.clear)
                Section {
                    Picker("Показать", selection: $filter) {
                        Text("Актуальные").tag(0)
                        Text("Готово").tag(1)
                        Text("Все").tag(2)
                    }
                    .pickerStyle(.segmented)
                    if !pinnedIDs.isEmpty {
                        Label("Закреплено заметок: \(pinnedIDs.count)", systemImage: "pin.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .listRowBackground(Color.clear)

                Section {
                    Toggle(isOn: $showOverdueOnly) {
                        Label("Только просроченные", systemImage: "calendar.badge.exclamationmark")
                    }
                    .disabled(filter == 1)
                }
                .listRowBackground(Color.clear)

                if shown.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: searchText.isEmpty && !showOverdueOnly ? "note.text" : "magnifyingglass")
                            .font(.system(size: 44)).foregroundStyle(.secondary)
                        Text(emptyTitle)
                            .font(.headline)
                        Text(emptyMessage)
                            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 30)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                ForEach(shown) { note in
                    NoteCard(note: note, onOpen: { editing = note }, onPreview: { preview = PreviewItem(url: $0) })
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                            Button {
                                withAnimation(.snappy) { togglePinned(note) }
                            } label: {
                                Label(isPinned(note) ? "Открепить" : "Закрепить",
                                      systemImage: isPinned(note) ? "pin.slash.fill" : "pin.fill")
                            }
                            .tint(.orange)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { delete(note) } label: {
                                Label("Удалить", systemImage: "trash")
                            }
                        }
                }
            }
            .searchable(text: $searchText, prompt: "Поиск по заметкам и предметам")
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(BackgroundView())
            .navigationTitle("Заметки")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink { NotesCalendarView() } label: {
                        Image(systemName: "calendar")
                    }
                    .accessibilityLabel("Календарь домашних заданий")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { FeatureCenter150View(initialGroup: "Личное пространство") } label: {
                        Image(systemName: "sparkles")
                    }
                    .accessibilityLabel("Инструменты личного пространства")
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button { editing = Note() } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .frame(width: 64, height: 64)
                        .background(Circle().fill(Lavender.deep))
                        .shadow(color: Color.black.opacity(0.25), radius: 8, y: 4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Новая заметка")
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
                .padding(.bottom, 8)
            }
            .sheet(item: $editing) { NoteEditor(note: $0) }
            .sheet(item: $preview) { QuickLookView(url: $0.url).ignoresSafeArea() }
        }
    }

    private var emptyTitle: String {
        if !searchText.isEmpty { return "Ничего не найдено" }
        if showOverdueOnly { return "Просроченных заметок нет" }
        return filter == 1 ? "Выполненных заметок пока нет" : "Заметок пока нет"
    }

    private var emptyMessage: String {
        if !searchText.isEmpty { return "Попробуй изменить запрос или выбери другой фильтр." }
        if showOverdueOnly { return "Все заметки с датой сейчас выполнены или ещё не просрочены." }
        return "Нажмите «+», чтобы записать домашнее задание или напоминание. К заметке можно прикрепить фото и файлы."
    }
}


// MARK: - Календарь домашних заданий и контрольных

struct NotesCalendarView: View {
    @EnvironmentObject private var model: AppModel
    @State private var autoPlanMessage: String?
    @State private var displayedMonth = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()
    @State private var selectedDate = Calendar.current.startOfDay(for: Date())
    @State private var editing: Note?

    private let calendar = Calendar.current
    private let weekdayNames = ["ПН", "ВТ", "СР", "ЧТ", "ПТ", "СБ", "ВС"]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)

    private var firstOfMonth: Date {
        calendar.dateInterval(of: .month, for: displayedMonth)?.start ?? displayedMonth
    }

    private var daysInMonth: Int {
        calendar.range(of: .day, in: .month, for: firstOfMonth)?.count ?? 30
    }

    private var leadingSpaces: Int {
        (calendar.component(.weekday, from: firstOfMonth) + 5) % 7
    }

    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "LLLL yyyy"
        let value = formatter.string(from: displayedMonth)
        return value.prefix(1).uppercased() + value.dropFirst()
    }

    private var selectedNotes: [Note] {
        model.data.notes
            .filter { note in
                guard let date = note.date else { return false }
                return calendar.isDate(date, inSameDayAs: selectedDate)
            }
            .sorted {
                if $0.done != $1.done { return !$0.done }
                if $0.priority != $1.priority { return $0.priority.rawValue > $1.priority.rawValue }
                return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
    }

    private func dayDate(_ day: Int) -> Date {
        calendar.date(byAdding: .day, value: day - 1, to: firstOfMonth) ?? firstOfMonth
    }

    private func count(for date: Date) -> Int {
        model.data.notes.filter { note in
            guard let dueDate = note.date else { return false }
            return calendar.isDate(dueDate, inSameDayAs: date) && !note.done
        }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    VStack(spacing: 12) {
                        HStack {
                            Button {
                                displayedMonth = calendar.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
                            } label: {
                                Image(systemName: "chevron.left").frame(width: 38, height: 38)
                            }
                            .accessibilityLabel("Предыдущий месяц")
                            Spacer()
                            Text(monthTitle).font(.headline)
                            Spacer()
                            Button {
                                displayedMonth = calendar.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
                            } label: {
                                Image(systemName: "chevron.right").frame(width: 38, height: 38)
                            }
                            .accessibilityLabel("Следующий месяц")
                        }
                        LazyVGrid(columns: columns, spacing: 8) {
                            ForEach(weekdayNames, id: \.self) { name in
                                Text(name)
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity)
                            }
                            ForEach(0..<leadingSpaces, id: \.self) { _ in
                                Color.clear.frame(height: 49)
                            }
                            ForEach(1...daysInMonth, id: \.self) { day in
                                dayCell(day)
                            }
                        }
                        HStack(spacing: 12) {
                            Label("Есть незавершённые задания", systemImage: "circle.fill")
                                .foregroundStyle(.secondary)
                                .labelStyle(.titleAndIcon)
                            Circle().fill(.orange).frame(width: 6, height: 6)
                            Spacer()
                            Button("Сегодня") {
                                selectedDate = calendar.startOfDay(for: Date())
                                displayedMonth = Date()
                            }
                            .font(.caption.weight(.semibold))
                        }
                        .font(.caption2)
                    }
                    .padding(15)
                    .liquidGlassSurface(cornerRadius: 22, tint: .cyan)

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(selectedDate.formatted(date: .complete, time: .omitted))
                                    .font(.headline)
                                Text(selectedNotes.isEmpty ? "На этот день заданий нет" : "Заданий: \(selectedNotes.count)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                editing = Note(date: selectedDate)
                            } label: {
                                Label("Добавить", systemImage: "plus")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.cyan)
                        }
                        if selectedNotes.isEmpty {
                            ContentUnavailableView(
                                "Свободный день",
                                systemImage: "calendar",
                                description: Text("Добавь домашнее задание, контрольную или напоминание с датой — оно появится в календаре.")
                            )
                            .frame(minHeight: 145)
                        } else {
                            ForEach(selectedNotes) { note in
                                HStack(spacing: 10) {
                                    Button {
                                        model.toggleDone(note)
                                    } label: {
                                        Image(systemName: note.done ? "checkmark.circle.fill" : "circle")
                                            .font(.title3)
                                            .foregroundStyle(note.done ? .green : .secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(note.done ? "Отметить как невыполненное" : "Отметить как выполненное")
                                    Button { editing = note } label: {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(note.title.isEmpty ? "Без названия" : note.title)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(note.done ? .secondary : .primary)
                                                .strikethrough(note.done)
                                            HStack(spacing: 5) {
                                                Label(note.kind.title, systemImage: note.kind.icon)
                                                Text("· \(note.priority.title)")
                                                if note.reminderEnabled { Image(systemName: "bell.badge.fill") }
                                            }
                                            .font(.caption2).foregroundStyle(.cyan)
                                            if let scheduled = note.date {
                                                let time = calendar.dateComponents([.hour, .minute], from: scheduled)
                                                if time.hour != 0 || time.minute != 0 {
                                                    Label(scheduled.formatted(date: .omitted, time: .shortened), systemImage: "clock")
                                                        .font(.caption2).foregroundStyle(.secondary)
                                                }
                                            }
                                            if !note.subject.isEmpty {
                                                Text(note.subject).font(.caption2).foregroundStyle(.secondary)
                                            }
                                            if !note.text.isEmpty {
                                                Text(note.text).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                            }
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .buttonStyle(.plain)
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                                }
                                .padding(13)
                                .liquidGlassSurface(cornerRadius: 15, tint: note.done ? .gray : .blue)
                            }
                        }
                    }
                    .padding(15)
                    .liquidGlassSurface(cornerRadius: 22, tint: .purple)

                    let upcomingCount = model.data.notes.filter {
                        !$0.done && ($0.date.map { $0 >= calendar.startOfDay(for: Date()) } ?? false)
                    }.count
                    HStack {
                        Label("Предстоящие задания", systemImage: "calendar.badge.clock")
                        Spacer()
                        Text("\(upcomingCount)").font(.headline.monospacedDigit()).foregroundStyle(.cyan)
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(15)
                    .liquidGlassSurface(cornerRadius: 18, tint: .blue)
                }
                .padding(16)
            }
            .background(BackgroundView())
            .navigationTitle("Календарь заданий")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { autoScheduleUndatedNotes() } label: {
                        Image(systemName: "calendar.badge.clock")
                    }
                    .accessibilityLabel("Распределить задания без даты по свободным дням")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        selectedDate = calendar.startOfDay(for: Date())
                        displayedMonth = Date()
                    } label: { Image(systemName: "calendar") }
                    .accessibilityLabel("Перейти к сегодняшней дате")
                }
            }
            .sheet(item: $editing) { NoteEditor(note: $0) }
            .alert("Планирование выполнено", isPresented: Binding(
                get: { autoPlanMessage != nil },
                set: { if !$0 { autoPlanMessage = nil } }
            )) {
                Button("Хорошо", role: .cancel) {}
            } message: {
                Text(autoPlanMessage ?? "")
            }
        }
    }

    private func autoScheduleUndatedNotes() {
        let pending = model.data.notes
            .filter { !$0.done && $0.date == nil }
            .sorted {
                if $0.priority != $1.priority { return $0.priority.rawValue > $1.priority.rawValue }
                return $0.created < $1.created
            }
        guard !pending.isEmpty else {
            autoPlanMessage = "Нет незапланированных заданий."
            return
        }

        let today = calendar.startOfDay(for: Date())
        var load: [String: Int] = [:]
        for offset in 0..<14 {
            guard let date = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let key = DayKey.string(date)
            let lessonsLoad = model.engine.lessons(on: date).count * 3
            let taskLoad = model.data.notes.filter { note in
                guard let due = note.date else { return false }
                return calendar.isDate(due, inSameDayAs: date) && !note.done
            }.count * 4
            load[key] = lessonsLoad + taskLoad
        }

        var assigned = 0
        for var note in pending {
            let candidates = (0..<14).compactMap { offset -> (Date, Int)? in
                guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
                let weekday = calendar.component(.weekday, from: day)
                guard weekday != 1 && weekday != 7, model.engine.dayOff(on: day) == nil else { return nil }

                let dayStart = calendar.date(bySettingHour: 8, minute: 0, second: 0, of: day) ?? day
                let lessons = model.engine.lessons(on: day)
                let latestLesson = lessons.map(\.end).max()
                let existingTaskEnds = model.data.notes.compactMap { existing -> Date? in
                    guard !existing.done, let start = existing.date,
                          calendar.isDate(start, inSameDayAs: day) else { return nil }
                    return start.addingTimeInterval(Double(existing.estimatedMinutes) * 60)
                }
                let fallback = calendar.date(bySettingHour: 15, minute: 0, second: 0, of: day) ?? dayStart
                let baseTime = max(latestLesson ?? fallback, existingTaskEnds.max() ?? fallback)
                let proposed = max(dayStart, baseTime.addingTimeInterval((latestLesson != nil || !existingTaskEnds.isEmpty) ? 15 * 60 : 0))
                let parts = calendar.dateComponents([.hour, .minute], from: proposed)
                let totalMinutes = (parts.hour ?? 15) * 60 + (parts.minute ?? 0)
                let roundedMinutes = ((totalMinutes + 14) / 15) * 15
                guard roundedMinutes + max(5, note.estimatedMinutes) <= 21 * 60 else { return nil }
                let start = calendar.date(bySettingHour: roundedMinutes / 60,
                                          minute: roundedMinutes % 60,
                                          second: 0, of: day) ?? proposed
                return (start, load[DayKey.string(day)] ?? 0)
            }
            guard let target = candidates.min(by: { $0.1 < $1.1 })?.0 else { continue }
            note.date = target
            model.saveNote(note)
            let plannedLoad = max(1, (note.estimatedMinutes + 14) / 15)
            load[DayKey.string(target), default: 0] += plannedLoad + 2 + note.priority.rawValue
            assigned += 1
        }
        autoPlanMessage = "Распределено \(assigned) заданий по ближайшим свободным учебным дням. Задания с высоким приоритетом получили преимущество."
    }

    private func dayCell(_ day: Int) -> some View {
        let date = dayDate(day)
        let isSelected = calendar.isDate(date, inSameDayAs: selectedDate)
        let isToday = calendar.isDateInToday(date)
        let pending = count(for: date)
        return Button {
            selectedDate = date
        } label: {
            VStack(spacing: 3) {
                Text("\(day)")
                    .font(.subheadline.weight(isSelected || isToday ? .bold : .regular))
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                    .frame(width: 34, height: 34)
                    .background(isSelected ? Color.cyan : Color.white.opacity(0.055), in: Circle())
                    .overlay(Circle().stroke(isToday ? Color.cyan.opacity(0.85) : .clear, lineWidth: 1))
                Circle()
                    .fill(pending > 0 ? Color.orange : Color.clear)
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 49)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(day), заданий: \(pending)")
    }
}

struct NoteCard: View {
    @EnvironmentObject var model: AppModel
    let note: Note
    var onOpen: () -> Void
    var onPreview: (URL) -> Void

    private var dateText: String? {
        guard let d = note.date else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "d MMM, EE"
        return f.string(from: d)
    }

    private var overdue: Bool {
        guard let d = note.date, !note.done else { return false }
        return d < Calendar.current.startOfDay(for: Date())
    }

    private func chip(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.2), in: Capsule())
            .foregroundStyle(color)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Button {
                    withAnimation { model.toggleDone(note) }
                } label: {
                    Image(systemName: note.done ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(note.done ? Color.green : Color.secondary)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        if !note.subject.isEmpty {
                            chip(titled(note.subject, emoji: model.data.showEmoji), Palette.color(for: note.subject))
                        }
                        if let t = dateText {
                            chip(t, overdue ? Color.red : Color.blue)
                        }
                    }
                    Text(note.title.isEmpty ? "Без названия" : note.title)
                        .font(.headline)
                        .strikethrough(note.done)
                    if !note.text.isEmpty {
                        Text(note.text).font(.subheadline).foregroundStyle(.secondary).lineLimit(4)
                    }
                }
                Spacer(minLength: 0)
            }
            if !note.attachments.isEmpty {
                AttachmentStrip(attachments: note.attachments, onPreview: onPreview)
            }
        }
        .glassCard()
        .contentShape(Rectangle())
        .onTapGesture { onOpen() }
        .opacity(note.done ? 0.65 : 1)
    }
}

// MARK: - Редактор заметки

struct NoteEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var note: Note
    @State private var hasDate: Bool
    @State private var added: [NoteAttachment] = []      // добавлены в этом окне (при отмене удаляются)
    @State private var removed: [NoteAttachment] = []    // удалены в этом окне (файлы стираются при сохранении)
    @State private var photos: [PhotosPickerItem] = []
    @State private var showFiles = false
    @State private var preview: PreviewItem?

    init(note: Note) {
        _note = State(initialValue: note)
        _hasDate = State(initialValue: note.date != nil)
    }

    private var exists: Bool { model.data.notes.contains { $0.id == note.id } }

    private var subjectOptions: [String] {
        var list = model.subjects
        if !note.subject.isEmpty && !list.contains(note.subject) { list.append(note.subject) }
        return list
    }

    private var dateBinding: Binding<Date> {
        Binding(get: { note.date ?? Date() }, set: { note.date = $0 })
    }

    private var isEmpty: Bool {
        note.title.trimmingCharacters(in: .whitespaces).isEmpty
            && note.text.trimmingCharacters(in: .whitespaces).isEmpty
            && note.attachments.isEmpty
    }

    private func addFiles(_ urls: [URL]) {
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let d = try? Data(contentsOf: url) else { continue }
            let ext = url.pathExtension.lowercased()
            let isImg = ["jpg", "jpeg", "png", "heic", "gif", "webp"].contains(ext)
            if let a = Store.addAttachment(data: d, title: url.lastPathComponent, isImage: isImg) {
                note.attachments.append(a)
                added.append(a)
            }
        }
    }

    private func addPhotos(_ items: [PhotosPickerItem]) async {
        for item in items {
            guard let d = try? await item.loadTransferable(type: Data.self) else { continue }
            let jpeg = UIImage(data: d)?.jpegData(compressionQuality: 0.85) ?? d
            let title = "Фото \(note.attachments.count + 1).jpg"
            if let a = Store.addAttachment(data: jpeg, title: title, isImage: true) {
                note.attachments.append(a)
                added.append(a)
            }
        }
        photos = []
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Заголовок", text: $note.title)
                    TextField("Текст заметки", text: $note.text, axis: .vertical)
                        .lineLimit(3...10)
                }

                Section("Тип и приоритет") {
                    Picker("Тип", selection: $note.kind) {
                        ForEach(NoteKind.allCases) { kind in
                            Label(kind.title, systemImage: kind.icon).tag(kind)
                        }
                    }
                    Picker("Приоритет", selection: $note.priority) {
                        ForEach(NotePriority.allCases) { priority in
                            Text(priority.title).tag(priority)
                        }
                    }
                }

                Section {
                    Picker("Предмет", selection: $note.subject) {
                        Text("Без предмета").tag("")
                        ForEach(subjectOptions, id: \.self) { s in
                            Text(titled(s, emoji: model.data.showEmoji)).tag(s)
                        }
                    }
                    Toggle("К дате", isOn: $hasDate)
                    if hasDate {
                        DatePicker("Дата", selection: dateBinding, displayedComponents: .date)
                        DatePicker("Время начала", selection: dateBinding, displayedComponents: .hourAndMinute)
                        Stepper("Длительность: \(note.estimatedMinutes) мин",
                                value: $note.estimatedMinutes, in: 5...240, step: 5)
                        if !note.subject.isEmpty {
                            Button("К следующему уроку предмета") {
                                if let d = model.engine.nextDate(ofSubject: note.subject) { note.date = d }
                            }
                        }
                    }
                    if hasDate {
                        Toggle("Напомнить заранее", isOn: $note.reminderEnabled)
                        if note.reminderEnabled {
                            Text("Уведомление придёт накануне вечером или утром в день срока.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } header: { Text("К чему относится") } footer: {
                    Text(note.subject.isEmpty
                         ? "Выбери тип, приоритет, предмет или дату. Задание появится в календаре и на экране «Сегодня»."
                         : "Заметка появится на вкладке «Сегодня» в дни, когда есть этот предмет.")
                }

                Section {
                    ForEach(note.attachments) { a in
                        HStack(spacing: 12) {
                            AttachmentThumb(attachment: a, size: 44)
                            Text(a.title).lineLimit(1)
                            Spacer()
                            Button {
                                preview = PreviewItem(url: Store.attachmentURL(a))
                            } label: { Image(systemName: "eye") }
                            .buttonStyle(.borderless)
                        }
                    }
                    .onDelete { offsets in
                        for i in offsets {
                            let a = note.attachments[i]
                            if added.contains(where: { $0.id == a.id }) {
                                Store.removeAttachment(a)
                                added.removeAll { $0.id == a.id }
                            } else {
                                removed.append(a)
                            }
                        }
                        note.attachments.remove(atOffsets: offsets)
                    }
                    PhotosPicker(selection: $photos, maxSelectionCount: 10, matching: .images) {
                        Label("Прикрепить фото", systemImage: "photo.on.rectangle")
                    }
                    Button { showFiles = true } label: {
                        Label("Прикрепить файл", systemImage: "paperclip")
                    }
                } header: { Text("Вложения") } footer: {
                    Text("Фото и файлы хранятся только на устройстве. Нажмите на значок глаза, чтобы открыть вложение.")
                }

                if exists {
                    Section {
                        Toggle("Выполнено", isOn: $note.done)
                        Button("Удалить заметку", role: .destructive) {
                            model.deleteNote(note)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(exists ? "Заметка" : "Новая заметка")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: hasDate) { _, on in
                note.date = on ? (note.date ?? Calendar.current.startOfDay(for: Date())) : nil
                if !on { note.reminderEnabled = false }
            }
            .onChange(of: photos) { _, items in
                guard !items.isEmpty else { return }
                Task { await addPhotos(items) }
            }
            .fileImporter(isPresented: $showFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { addFiles(urls) }
            }
            .sheet(item: $preview) { QuickLookView(url: $0.url).ignoresSafeArea() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") {
                        for a in added { Store.removeAttachment(a) }
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        for a in removed { Store.removeAttachment(a) }
                        model.saveNote(note)
                        dismiss()
                    }
                    .disabled(isEmpty)
                }
            }
        }
    }
}

// MARK: - Заметки на вкладке «Сегодня»

struct TodayNotesCard: View {
    @EnvironmentObject var model: AppModel
    let notes: [Note]
    @State private var editing: Note?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Заметки на сегодня", systemImage: "note.text").font(.headline)
            ForEach(notes) { n in
                HStack(spacing: 10) {
                    Button {
                        withAnimation { model.toggleDone(n) }
                    } label: {
                        Image(systemName: "circle").font(.title3).foregroundStyle(Color.secondary)
                    }
                    .buttonStyle(.plain)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(n.title.isEmpty ? (n.text.isEmpty ? "Без названия" : n.text) : n.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(2)
                        if !n.subject.isEmpty {
                            Text(titled(n.subject, emoji: model.data.showEmoji))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                    if !n.attachments.isEmpty {
                        Image(systemName: "paperclip").foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { editing = n }
            }
        }
        .glassCard()
        .sheet(item: $editing) { NoteEditor(note: $0) }
    }
}
