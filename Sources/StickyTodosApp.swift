import AppKit
import CoreGraphics
import SwiftUI

extension Notification.Name {
    static let createRepeatingTodo = Notification.Name("StickyTodos.createRepeatingTodo")
}

enum TodoCategory: String, CaseIterable, Codable, Identifiable {
    case finance, study, events, work, life

    var id: String { rawValue }

    var title: String {
        switch self {
        case .finance: return "金融申请"
        case .study: return "学习"
        case .events: return "活动"
        case .life: return "生活"
        case .work: return "工作"
        }
    }

    var symbol: String {
        switch self {
        case .finance: return "building.columns"
        case .study: return "book"
        case .events: return "calendar"
        case .life: return "heart"
        case .work: return "briefcase"
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let value = try container.decode(String.self)
        if value == "content" {
            self = .work
        } else if let category = TodoCategory(rawValue: value) {
            self = category
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "未知任务分类：\(value)"
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

struct TodoTask: Identifiable, Codable {
    var id: UUID = UUID()
    var title: String
    var category: TodoCategory
    var isDone: Bool = false
    var createdAt: Date = Date()
    var completedAt: Date? = nil
    var scheduledFor: Date? = nil
    var boldSpans: [BoldSpan]? = nil
    var redSpans: [BoldSpan]? = nil
    var highlightSpans: [BoldSpan]? = nil
    var repeatRule: RepeatRule? = nil
    var completedOn: [Date]? = nil
}

enum RepeatRule: String, CaseIterable, Codable, Identifiable {
    case daily, weekly, monthly, yearly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .daily: return "每天"
        case .weekly: return "每周"
        case .monthly: return "每月"
        case .yearly: return "每年"
        }
    }
}

private struct StoredCategory: Decodable {
    let category: String
}

@MainActor
final class TodoStore: ObservableObject {
    @Published private(set) var tasks: [TodoTask] = [] {
        didSet { if !isLoading { save() } }
    }
    @Published private(set) var saveError: String?

    private let fileURL: URL
    private var isLoading = true
    private var lastSavedData: Data?
    private(set) var backupURL: URL?

    /// The default location and JSON schema match v1.4/v1.5 exactly.
    /// Tests pass a temporary file so they never write to the user's schedules.
    init(fileURL: URL? = nil) {
        let directory = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0].appendingPathComponent("StickyTodos", isDirectory: true)
        self.fileURL = fileURL ?? directory.appendingPathComponent("tasks.json")

        defer { isLoading = false }
        if FileManager.default.fileExists(atPath: self.fileURL.path) {
            do {
                let data = try Data(contentsOf: self.fileURL)
                let decoded = try JSONDecoder().decode([TodoTask].self, from: data)
                let storedCategories = try JSONDecoder().decode(
                    [StoredCategory].self, from: data
                )
                lastSavedData = data

                // Keep the original bytes, including dates and recurrence history.
                // If a backup cannot be written, do not allow overwriting the source.
                let backups = self.fileURL.deletingLastPathComponent()
                    .appendingPathComponent("Backups", isDirectory: true)
                try FileManager.default.createDirectory(
                    at: backups, withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700]
                )
                let stamp = ISO8601DateFormatter().string(from: Date())
                    .replacingOccurrences(of: ":", with: "-")
                let backup = backups.appendingPathComponent(
                    "tasks-before-v1.6-" + stamp + "-" + UUID().uuidString + ".json"
                )
                try data.write(to: backup, options: .withoutOverwriting)
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o600], ofItemAtPath: backup.path
                )
                backupURL = backup

                let needsMigration = decoded.contains { $0.scheduledFor == nil }
                    || storedCategories.contains { $0.category == "content" }
                tasks = decoded.map { task in
                    var updated = task
                    if updated.scheduledFor == nil {
                        updated.scheduledFor = Calendar.current.startOfDay(for: Date())
                    }
                    return updated
                }
                isLoading = false
                if needsMigration { save() }
            } catch {
                saveError = "读取或备份失败，原日程文件已保留；请勿在此状态下继续编辑。"
            }
        }
    }

    func add(
        _ rawTitle: String,
        to category: TodoCategory,
        on date: Date,
        repeatRule: RepeatRule? = nil,
        boldSpans: [BoldSpan] = [],
        redSpans: [BoldSpan] = [],
        highlightSpans: [BoldSpan] = []
    ) {
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let hasFormatting = !boldSpans.isEmpty || !redSpans.isEmpty || !highlightSpans.isEmpty
        let title = hasFormatting ? rawTitle : trimmed
        tasks.append(TodoTask(
            title: title,
            category: category,
            scheduledFor: Calendar.current.startOfDay(for: date),
            boldSpans: RichTextFormatting.normalizedSpans(boldSpans, in: title),
            redSpans: RichTextFormatting.normalizedSpans(redSpans, in: title),
            highlightSpans: RichTextFormatting.normalizedSpans(highlightSpans, in: title),
            repeatRule: repeatRule
        ))
    }

    func toggle(_ id: UUID, on date: Date) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        if tasks[index].repeatRule != nil {
            var days = tasks[index].completedOn ?? []
            if let completedIndex = days.firstIndex(where: {
                Calendar.current.isDate($0, inSameDayAs: date)
            }) {
                days.remove(at: completedIndex)
            } else {
                days.append(Calendar.current.startOfDay(for: date))
            }
            tasks[index].completedOn = days
            return
        }
        tasks[index].isDone.toggle()
        tasks[index].completedAt = tasks[index].isDone ? Date() : nil
    }

    func rename(
        _ id: UUID, to rawTitle: String, boldSpans: [BoldSpan],
        redSpans: [BoldSpan] = [], highlightSpans: [BoldSpan] = []
    ) {
        guard !rawTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        var updated = tasks[index]
        updated.title = rawTitle
        updated.boldSpans = RichTextFormatting.normalizedSpans(
            boldSpans, in: rawTitle
        )
        let red = RichTextFormatting.normalizedSpans(redSpans, in: rawTitle)
        let highlighted = RichTextFormatting.normalizedSpans(highlightSpans, in: rawTitle)
        updated.redSpans = red.isEmpty ? nil : red
        updated.highlightSpans = highlighted.isEmpty ? nil : highlighted
        tasks[index] = updated
    }

    func delete(_ id: UUID) {
        tasks.removeAll { $0.id == id }
    }

    func reschedule(_ id: UUID, to date: Date) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].scheduledFor = Calendar.current.startOfDay(for: date)
    }

    /// Reorder the stored array itself, preserving every task's ID and metadata.
    /// Dropping into another category moves the task there; dates are unchanged.
    func move(
        _ id: UUID, to category: TodoCategory,
        relativeTo targetID: UUID? = nil, after: Bool = false
    ) {
        guard let source = tasks.firstIndex(where: { $0.id == id }),
              targetID != id else { return }
        if let targetID {
            guard tasks.contains(where: {
                $0.id == targetID && $0.category == category
            }) else { return }
        }
        var reordered = tasks
        var moving = reordered.remove(at: source)
        moving.category = category
        let insertion: Int
        if let targetID,
           let target = reordered.firstIndex(where: { $0.id == targetID }) {
            insertion = target + (after ? 1 : 0)
        } else {
            insertion = reordered.lastIndex(where: { $0.category == category })
                .map { $0 + 1 } ?? reordered.endIndex
        }
        reordered.insert(moving, at: insertion)
        tasks = reordered
    }

    func isDone(_ task: TodoTask, on date: Date) -> Bool {
        guard task.repeatRule != nil else { return task.isDone }
        return (task.completedOn ?? []).contains {
            Calendar.current.isDate($0, inSameDayAs: date)
        }
    }

    var completedOccurrenceCount: Int {
        tasks.reduce(0) { total, task in
            if task.repeatRule != nil {
                let dates = Set((task.completedOn ?? []).map {
                    Calendar.current.startOfDay(for: $0)
                })
                return total + dates.count
            }
            return total + (task.isDone ? 1 : 0)
        }
    }

    func isScheduled(_ task: TodoTask, on date: Date) -> Bool {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: task.scheduledFor ?? task.createdAt)
        let day = calendar.startOfDay(for: date)
        guard day >= start else { return false }
        guard let rule = task.repeatRule else {
            return calendar.isDate(start, inSameDayAs: day)
        }

        switch rule {
        case .daily:
            return true
        case .weekly:
            let gap = calendar.dateComponents([.day], from: start, to: day).day ?? -1
            return gap >= 0 && gap % 7 == 0
        case .monthly, .yearly:
            let first = calendar.dateComponents([.era, .year, .month, .day], from: start)
            let current = calendar.dateComponents([.era, .year, .month, .day], from: day)
            guard first.era == current.era,
                  let firstYear = first.year, let currentYear = current.year,
                  let firstMonth = first.month, let currentMonth = current.month,
                  let firstDay = first.day, let currentDay = current.day,
                  let lastDay = calendar.range(of: .day, in: .month, for: day)?.count
            else { return false }
            if rule == .monthly {
                let months = (currentYear - firstYear) * 12 + currentMonth - firstMonth
                return months >= 0 && currentDay == min(firstDay, lastDay)
            }
            return currentYear >= firstYear
                && currentMonth == firstMonth
                && currentDay == min(firstDay, lastDay)
        }
    }

    private func save() {
        // A failed read/backup or a conflicting writer must never replace the file.
        guard !isLoading, saveError == nil else { return }
        do {
            let exists = FileManager.default.fileExists(atPath: fileURL.path)
            let currentData = exists ? try Data(contentsOf: fileURL) : nil
            guard currentData == lastSavedData else {
                saveError = "日程文件已被其他版本修改，已停止写入以保护数据。请退出其他版本并重新打开本应用。"
                return
            }
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(tasks)
            try data.write(to: fileURL, options: .atomic)
            lastSavedData = data
        } catch {
            saveError = "保存失败，原文件已保留：\(error.localizedDescription)"
        }
    }

}

private enum WindowMode: String, CaseIterable, Identifiable {
    case desktop, floating, normal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .desktop: return "桌面小组件"
        case .floating: return "始终置顶"
        case .normal: return "普通窗口"
        }
    }

    var symbol: String {
        switch self {
        case .desktop: return "desktopcomputer"
        case .floating: return "pin.fill"
        case .normal: return "macwindow"
        }
    }
}

private final class DesktopWindowView: NSView {
    var mode: WindowMode = .desktop {
        didSet {
            guard oldValue != mode else { return }
            configureWindow()
            if mode != .desktop {
                window?.makeKeyAndOrderFront(nil)
            }
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        configureWindow()
    }

    private func configureWindow() {
        guard let window else { return }
        window.isOpaque = false
        window.backgroundColor = .clear
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        // Task rows own their drag gestures; only the header moves the window.
        window.isMovableByWindowBackground = false
        switch mode {
        case .desktop:
            // Above Finder's desktop icons, but behind ordinary app windows.
            let desktopLevel = Int(CGWindowLevelForKey(.desktopIconWindow)) + 1
            window.level = NSWindow.Level(rawValue: desktopLevel)
            window.collectionBehavior = [
                .canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone
            ]
        case .floating:
            window.level = .floating
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        case .normal:
            window.level = .normal
            window.collectionBehavior = []
        }
        window.setFrameAutosaveName("StickyTodosWindow")
        window.standardWindowButton(.closeButton)?.isHidden = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
    }
}

private struct WindowAccessor: NSViewRepresentable {
    let mode: WindowMode

    func makeNSView(context: Context) -> DesktopWindowView {
        let view = DesktopWindowView()
        view.mode = mode
        return view
    }

    func updateNSView(_ view: DesktopWindowView, context: Context) {
        view.mode = mode
    }
}

private final class WindowDragView: NSView {
    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}

private struct WindowDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> WindowDragView { WindowDragView() }
    func updateNSView(_ view: WindowDragView, context: Context) { }
}

struct ContentView: View {
    @EnvironmentObject private var store: TodoStore
    @StateObject private var personalization = PersonalizationStore()
    @AppStorage("StickyTodos.windowMode") private var windowMode = WindowMode.desktop.rawValue
    @FocusState private var addFieldFocused: Bool
    @StateObject private var taskDrag = TaskDragState()
    @State private var category: TodoCategory = .work
    @State private var newTitle = ""
    @State private var collapsed: Set<TodoCategory> = []
    @State private var selectedDate = Calendar.current.startOfDay(for: Date())
    @State private var showingCalendar = false
    @State private var showingRepeatCreator = false
    @State private var showingRichCreator = false
    @State private var showingPersonalization = false

    private var visibleTasks: [TodoTask] {
        store.tasks.filter { task in
            store.isScheduled(task, on: selectedDate)
        }
    }

    private var selectedWindowMode: WindowMode {
        WindowMode(rawValue: windowMode) ?? .desktop
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            dateNavigation
                .padding(.top, 14)
            GrowthTreeView(completedCount: store.completedOccurrenceCount)
                .padding(.top, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    if visibleTasks.isEmpty {
                        emptyState
                    }
                    ForEach(TodoCategory.allCases) { group in
                        let items = visibleTasks.filter { $0.category == group }
                        categorySection(group, items: items)
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let error = store.saveError {
                Text(error)
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(.red)
                    .padding(.bottom, 8)
            }

            addBar
                .padding(.top, 14)
            Text("拖动任务右侧的六个点调整顺序")
                .font(.system(size: 10, design: .rounded))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 7)
        }
        .padding(22)
        .frame(minWidth: 350, idealWidth: 390, minHeight: 490, idealHeight: 610)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(StickyPalette.canvas.opacity(0.98))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(StickyPalette.ink.opacity(0.12), lineWidth: 1)
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.17), radius: 24, y: 12)
        .background(WindowAccessor(mode: selectedWindowMode))
        .onReceive(NotificationCenter.default.publisher(for: .createRepeatingTodo)) { _ in
            showingRepeatCreator = true
        }
        .sheet(isPresented: $showingRepeatCreator) {
            RepeatTaskForm(startDate: selectedDate) { title, selectedCategory, date, rule in
                store.add(title, to: selectedCategory, on: date, repeatRule: rule)
                selectedDate = date
                collapsed.remove(selectedCategory)
                showingRepeatCreator = false
            }
            .environmentObject(personalization)
        }
        .sheet(isPresented: $showingRichCreator) {
            TaskTextForm(heading: "新建任务", categoryName: personalization.name(for: category), title: newTitle,
                         onCancel: { showingRichCreator = false }) { title, bold, red, highlight in
                store.add(title, to: category, on: selectedDate,
                          boldSpans: bold, redSpans: red, highlightSpans: highlight)
                newTitle = ""
                collapsed.remove(category)
                showingRichCreator = false
            }
        }
        .sheet(isPresented: $showingPersonalization) {
            PersonalizationForm(settings: personalization)
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text("StickyTodos")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(StickyPalette.ink)
                Text(personalization.motto)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(StickyPalette.ink.opacity(0.58))
                    .lineLimit(2)
                    .help(personalization.motto)
            }
            Spacer()
            Menu {
                ForEach(WindowMode.allCases) { mode in
                    Button {
                        windowMode = mode.rawValue
                    } label: {
                        Label(
                            mode.title,
                            systemImage: mode == selectedWindowMode
                                ? "checkmark.circle.fill" : mode.symbol
                        )
                    }
                }
            } label: {
                Image(systemName: selectedWindowMode.symbol)
                    .font(.system(size: 12))
                    .frame(width: 26, height: 26)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 26)
            .help("显示位置：\(selectedWindowMode.title)")

            Menu {
                Text("StickyTodos v1.9.0")
                Divider()
                Button("自定义板块名称与激励语…") { showingPersonalization = true }
                Divider()
                Button("新建重复待办…") { showingRepeatCreator = true }
                Divider()
                Button("退出应用") { NSApplication.shared.terminate(nil) }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 26, height: 26)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 26)
        }
        .background(WindowDragHandle())
    }

    private var dateNavigation: some View {
        HStack(spacing: 8) {
            Button {
                moveDate(by: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 20, height: 26)
            }
            .buttonStyle(.plain)
            .help("前一天")

            Button {
                showingCalendar = true
            } label: {
                HStack(spacing: 6) {
                    Text(selectedDate.formatted(.dateTime.year().month().day().weekday(.abbreviated)))
                        .lineLimit(1)
                    Image(systemName: "calendar")
                        .font(.system(size: 12))
                }
                .font(.system(size: 14, weight: .medium))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("从日历选择日期")
            .popover(isPresented: $showingCalendar) {
                DatePicker("选择日期", selection: $selectedDate, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .padding(12)
                    .frame(width: 290)
            }

            Button {
                moveDate(by: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 20, height: 26)
            }
            .buttonStyle(.plain)
            .help("后一天")

            Spacer(minLength: 0)

            if !Calendar.current.isDateInToday(selectedDate) {
                Button("今天") {
                    selectedDate = Calendar.current.startOfDay(for: Date())
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(StickyPalette.paper.opacity(0.85),
                    in: RoundedRectangle(cornerRadius: 10))
    }

    private func moveDate(by days: Int) {
        selectedDate = Calendar.current.date(
            byAdding: .day,
            value: days,
            to: selectedDate
        ) ?? selectedDate
    }

    private var emptyState: some View {
        Text("这一天还没有任务。")
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    private func categorySection(_ group: TodoCategory, items: [TodoTask]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Button {
                if collapsed.contains(group) {
                    collapsed.remove(group)
                } else {
                    collapsed.insert(group)
                }
            } label: {
                HStack(spacing: 6) {
                    Circle().fill(StickyPalette.category(group))
                        .frame(width: 7, height: 7)
                    Image(systemName: collapsed.contains(group) ? "chevron.right" : "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                    Text(personalization.name(for: group))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                    if !items.isEmpty {
                        Text("\(items.count)")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .foregroundStyle(StickyPalette.ink)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button("重命名板块…") { showingPersonalization = true }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(StickyPalette.category(group).opacity(0.10),
                        in: RoundedRectangle(cornerRadius: 9))
            .taskCategoryDropTarget(group, drag: taskDrag) {
                collapsed.remove(group)
            }
            .help("拖入任务可移到“\(personalization.name(for: group))”末尾；重复任务会整体移动")

            if !collapsed.contains(group) {
                ForEach(items) { task in
                    TaskRow(task: task, viewedDate: selectedDate, drag: taskDrag)
                        .environmentObject(store)
                        .environmentObject(personalization)
                        .reorderableTask(task, drag: taskDrag)
                }
            }
        }
    }

    private var addBar: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(TodoCategory.allCases) { group in
                    Button {
                        category = group
                    } label: {
                        Label(personalization.name(for: group), systemImage: group.symbol)
                    }
                }
            } label: {
                Image(systemName: category.symbol)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .frame(width: 24)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
            .help("分类：\(personalization.name(for: category))")

            TextField("添加新任务…", text: $newTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .focused($addFieldFocused)
                .onSubmit(addTask)

            Button { showingRichCreator = true } label: {
                Image(systemName: "textformat")
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .help("打开文字编辑器，创建带加粗、红字或高亮的任务")

            Button(action: addTask) {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .help("添加任务")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(StickyPalette.paper, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12)
            .strokeBorder(StickyPalette.ink.opacity(0.14)))
    }

    private func addTask() {
        guard !newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        store.add(newTitle, to: category, on: selectedDate)
        newTitle = ""
        collapsed.remove(category)
        addFieldFocused = true
    }
}

private struct TaskRow: View {
    @EnvironmentObject private var store: TodoStore
    @EnvironmentObject private var personalization: PersonalizationStore
    @State private var isEditing = false
    @State private var showingDatePicker = false
    @State private var dateDraft = Date()

    let task: TodoTask
    let viewedDate: Date
    let drag: TaskDragState

    private var completed: Bool {
        store.isDone(task, on: viewedDate)
    }

    private var peers: [TodoTask] {
        store.tasks.filter {
            $0.category == task.category && store.isScheduled($0, on: viewedDate)
        }
    }

    private var position: Int { peers.firstIndex(where: { $0.id == task.id }) ?? 0 }

    private func moveBy(_ offset: Int) {
        let target = position + offset
        guard peers.indices.contains(target) else { return }
        store.move(task.id, to: task.category, relativeTo: peers[target].id, after: offset > 0)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Button {
                store.toggle(task.id, on: viewedDate)
            } label: {
                Image(systemName: completed ? "checkmark.square.fill" : "square")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(completed ? .secondary : .primary)
            }
            .buttonStyle(.plain)
            .help(completed ? "标记为待办" : "标记为完成")

            RichTextFormatting.displayText(
                task.title,
                boldSpans: task.boldSpans ?? [],
                redSpans: task.redSpans ?? [],
                highlightSpans: task.highlightSpans ?? []
            )
                .strikethrough(completed)
                .opacity(completed ? 0.70 : 1)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(count: 2, perform: startEdit)
                .onDrag { drag.provider(for: task.id) }
                .help("拖动右侧六个点排序；双击文字编辑")

            if let rule = task.repeatRule {
                Image(systemName: "repeat")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .help(rule.title + "重复")
            }
            TaskDragHandle(task: task, drag: drag)
                .frame(width: 24, height: 24)
        }
        .padding(.leading, 3)
        .padding(.vertical, 2)
        .contextMenu {
            Button("上移一位") { moveBy(-1) }
                .disabled(position == 0)
            Button("下移一位") { moveBy(1) }
                .disabled(position >= peers.count - 1)
            Divider()
            Button("选中文字并改色…") { startEdit() }
            Button("修改日期…") {
                dateDraft = task.scheduledFor ?? task.createdAt
                showingDatePicker = true
            }
            Button(
                task.repeatRule == nil ? "删除" : "删除整个重复任务",
                role: .destructive
            ) { store.delete(task.id) }
        }
        .sheet(isPresented: $isEditing) {
            TaskTextForm(heading: "编辑任务", categoryName: personalization.name(for: task.category),
                         title: task.title, bold: task.boldSpans ?? [],
                         red: task.redSpans ?? [], highlight: task.highlightSpans ?? [],
                         onCancel: { isEditing = false }) { title, bold, red, highlight in
                store.rename(task.id, to: title, boldSpans: bold,
                             redSpans: red, highlightSpans: highlight)
                isEditing = false
            }
        }
        .popover(isPresented: $showingDatePicker) {
            VStack(alignment: .leading, spacing: 12) {
                Text("修改任务日期")
                    .font(.system(size: 12, weight: .semibold))
                DatePicker("日期", selection: $dateDraft, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                HStack {
                    Spacer()
                    Button("取消") { showingDatePicker = false }
                    Button("保存") {
                        store.reschedule(task.id, to: dateDraft)
                        showingDatePicker = false
                    }
                }
            }
            .padding(14)
            .frame(width: 290)
        }
    }

    private func startEdit() {
        isEditing = true
    }
}

#if !STICKYTODOS_TESTING
@main
struct StickyTodosApp: App {
    @StateObject private var store: TodoStore

    init() {
        // An older app has an in-memory copy of the same JSON. Ask the user to
        // quit it first, rather than allowing two versions to overwrite each other.
        let other = NSRunningApplication.runningApplications(
            withBundleIdentifier: "local.stickytodos.app"
        ).first { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier
            && !$0.isTerminated }
        if let other {
            NSApplication.shared.setActivationPolicy(.regular)
            NSApplication.shared.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "请先退出正在运行的 StickyTodos"
            alert.informativeText = "为保护已有日程，请从旧版右上角的 … 菜单选择退出应用，再打开新版。"
            alert.addButton(withTitle: "知道了")
            alert.runModal()
            other.activate(options: [.activateAllWindows])
            exit(EXIT_SUCCESS)
        }
        _store = StateObject(wrappedValue: TodoStore())
    }

    var body: some Scene {
        WindowGroup("Todo 便签") {
            ContentView()
                .environmentObject(store)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 390, height: 610)
        .commands {
            CommandGroup(replacing: .newItem) { }
            CommandMenu("任务") {
                Button("新建重复待办…") {
                    NotificationCenter.default.post(
                        name: .createRepeatingTodo, object: nil
                    )
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            }
        }
    }
}

#endif
