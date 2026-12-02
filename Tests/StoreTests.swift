import AppKit
import SwiftUI

@main
@MainActor
struct StoreTests {
    static var checks = 0

    static func check(_ condition: @autoclosure () -> Bool, _ message: String) {
        checks += 1
        guard condition() else { fatalError("FAIL: " + message) }
    }

    static func data(_ tasks: [TodoTask]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(tasks)
    }

    static func records(_ tasks: [TodoTask]) throws -> [String: NSDictionary] {
        let array = try JSONSerialization.jsonObject(with: data(tasks)) as! [[String: Any]]
        return Dictionary(uniqueKeysWithValues: array.map { ($0["id"] as! String, $0 as NSDictionary) })
    }

    static func main() throws {
        check(TodoCategory.allCases == [.finance, .study, .events, .work, .life],
              "work appears above life without changing category values")
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("StickyTodos-tests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let day = Calendar.current.startOfDay(for: Date())
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: day)!
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: day)!
        let a = TodoTask(title: "Read 数学", category: .study, scheduledFor: day,
                         boldSpans: [BoldSpan(location: 5, length: 2)])
        let b = TodoTask(title: "Completed task", category: .study, isDone: true,
                         completedAt: day, scheduledFor: day)
        let c = TodoTask(title: "Daily task", category: .study, scheduledFor: yesterday,
                         repeatRule: .daily, completedOn: [yesterday])
        let hidden = TodoTask(title: "Another date", category: .study, scheduledFor: tomorrow)
        let other = TodoTask(title: "Work", category: .work, scheduledFor: day)
        let initial = [a, hidden, b, other, c]
        let file = root.appendingPathComponent("normal/tasks.json")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let original = try data(initial)
        try original.write(to: file)

        let store = TodoStore(fileURL: file)
        check(store.saveError == nil, "old format loads")
        check(store.tasks.count == initial.count, "all dates load")
        check(try! Data(contentsOf: file) == original, "opening does not rewrite old file")
        check(store.backupURL != nil, "automatic backup exists")
        check(try! Data(contentsOf: store.backupURL!) == original, "backup is byte exact")
        let metadata = try records(store.tasks)

        store.move(c.id, to: .study, relativeTo: a.id)
        check(store.tasks.first?.id == c.id, "move upwards before first row")
        store.move(c.id, to: .study, relativeTo: b.id, after: true)
        check(store.tasks.map(\.id) == [a.id, hidden.id, b.id, c.id, other.id],
              "move downwards after row without losing hidden dates")
        check(try! records(store.tasks) == metadata, "reordering preserves every field")
        let savedOrder = store.tasks.map(\.id)
        let reopened = TodoStore(fileURL: file)
        check(reopened.tasks.map(\.id) == savedOrder, "order survives restart")
        check(reopened.isDone(c, on: yesterday), "recurrence completion history retained")
        check(!reopened.isDone(c, on: day), "recurrence days remain independent")
        check(reopened.isScheduled(c, on: tomorrow), "recurrence schedule retained")

        store.move(a.id, to: .life)
        check(store.tasks.first(where: { $0.id == a.id })?.category == .life,
              "drop into empty category")
        var expected = metadata
        let moved = metadata[a.id.uuidString]!.mutableCopy() as! NSMutableDictionary
        moved["category"] = "life"
        expected[a.id.uuidString] = moved
        check(try! records(store.tasks) == expected, "cross-category move changes category only")
        let beforeInvalid = try data(store.tasks)
        store.move(a.id, to: .life, relativeTo: a.id)
        store.move(UUID(), to: .life)
        store.move(a.id, to: .life, relativeTo: UUID())
        store.move(a.id, to: .life, relativeTo: b.id)
        check(try! data(store.tasks) == beforeInvalid, "invalid/self drops are no-ops")
        check(store.tasks.count == initial.count, "moves never duplicate or delete tasks")

        // Another process changing the file must not be silently overwritten.
        let external = Data("[]".utf8)
        try external.write(to: file, options: .atomic)
        store.toggle(b.id, on: day)
        check(store.saveError != nil, "concurrent modification detected")
        check(try! Data(contentsOf: file) == external, "other writer's file preserved")

        let corruptFile = root.appendingPathComponent("corrupt.json")
        let corrupt = Data("not valid JSON".utf8)
        try corrupt.write(to: corruptFile)
        let corruptStore = TodoStore(fileURL: corruptFile)
        corruptStore.add("Do not overwrite", to: .work, on: day)
        check(corruptStore.saveError != nil, "corrupt input reported")
        check(try! Data(contentsOf: corruptFile) == corrupt, "failed read cannot overwrite source")

        let blocked = root.appendingPathComponent("blocked/tasks.json")
        try FileManager.default.createDirectory(at: blocked.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try original.write(to: blocked)
        try Data("not a directory".utf8).write(
            to: blocked.deletingLastPathComponent().appendingPathComponent("Backups")
        )
        let blockedStore = TodoStore(fileURL: blocked)
        blockedStore.add("Do not overwrite", to: .work, on: day)
        check(blockedStore.saveError != nil, "backup failure blocks writes")
        check(try! Data(contentsOf: blocked) == original, "backup failure preserves source")

        let fresh = TodoStore(fileURL: root.appendingPathComponent("new/tasks.json"))
        fresh.add("New task", to: .finance, on: day)
        check(fresh.saveError == nil && fresh.tasks.count == 1, "fresh installation still works")

        let growthFile = root.appendingPathComponent("growth/tasks.json")
        let growth = TodoStore(fileURL: growthFile)
        growth.add("One-off task", to: .work, on: day)
        let oneOffID = growth.tasks[0].id
        growth.add("Daily task", to: .work, on: yesterday, repeatRule: .daily)
        let repeatingID = growth.tasks[1].id
        check(growth.completedOccurrenceCount == 0, "new tree starts at zero")
        growth.toggle(oneOffID, on: day)
        growth.toggle(repeatingID, on: yesterday)
        growth.toggle(repeatingID, on: day)
        check(growth.completedOccurrenceCount == 3,
              "each completed recurring date grows the shared tree once")
        growth.toggle(repeatingID, on: day)
        check(growth.completedOccurrenceCount == 2,
              "undoing a recurring completion reduces tree progress")
        check(ForestProgress(completedCount: 0).plantedTrees == 0
              && ForestProgress(completedCount: 99).nextTreeProgress == 99
              && ForestProgress(completedCount: 100).plantedTrees == 1
              && ForestProgress(completedCount: 100).nextTreeProgress == 0
              && ForestProgress(completedCount: 201).plantedTrees == 2,
              "each hundred completed occurrences grows exactly one tree")

        let bold = BoldSpan(location: 0, length: 7)
        let red = BoldSpan(location: 8, length: 4)
        let highlight = BoldSpan(location: 0, length: 12)
        growth.rename(oneOffID, to: "One-off task", boldSpans: [bold],
                      redSpans: [red], highlightSpans: [highlight])
        let reloadedGrowth = TodoStore(fileURL: growthFile)
        let decorated = reloadedGrowth.tasks.first { $0.id == oneOffID }!
        check(decorated.boldSpans == [bold] && decorated.redSpans == [red]
              && decorated.highlightSpans == [highlight],
              "bold, red, and highlight ranges survive reopening")
        let styled = RichTextFormatting.attributed(
            title: decorated.title, boldSpans: decorated.boldSpans ?? [],
            redSpans: decorated.redSpans ?? [],
            highlightSpans: decorated.highlightSpans ?? []
        )
        check(RichTextFormatting.spans(from: styled) == [bold]
              && RichTextFormatting.redSpans(from: styled) == [red]
              && RichTextFormatting.highlightSpans(from: styled) == [highlight],
              "editor restores all partial styles")

        let formattedFile = root.appendingPathComponent("formatted-create/tasks.json")
        let formatted = TodoStore(fileURL: formattedFile)
        formatted.add("Draft 🍎 now", to: .life, on: day,
                      boldSpans: [BoldSpan(location: 0, length: 5)],
                      redSpans: [BoldSpan(location: 6, length: 2)],
                      highlightSpans: [BoldSpan(location: 9, length: 3)])
        let created = TodoStore(fileURL: formattedFile).tasks.first!
        check(created.redSpans == [BoldSpan(location: 6, length: 2)]
              && created.highlightSpans == [BoldSpan(location: 9, length: 3)],
              "formatting during creation persists with UTF-16 ranges")

        let preferencesSuite = "StickyTodos-tests-" + UUID().uuidString
        let preferences = UserDefaults(suiteName: preferencesSuite)!
        defer { preferences.removePersistentDomain(forName: preferencesSuite) }
        let personalization = PersonalizationStore(defaults: preferences)
        check(personalization.name(for: .work) == "工作", "default category name")
        personalization.setName("My Projects", for: .work)
        personalization.setMotto("One step at a time")
        let reopenedPersonalization = PersonalizationStore(defaults: preferences)
        check(reopenedPersonalization.name(for: .work) == "My Projects"
              && reopenedPersonalization.motto == "One step at a time",
              "custom names and motto persist after reopening")
        check(try! String(data: data([other]), encoding: .utf8)!.contains("\"work\""),
              "renaming keeps the stable category value in task data")
        reopenedPersonalization.setName(" ", for: .work)
        reopenedPersonalization.setMotto(" ")
        check(reopenedPersonalization.name(for: .work) == "工作"
              && reopenedPersonalization.motto == PersonalizationStore.defaultMotto,
              "blank values restore defaults")

        // Genuine pre-date / pre-category-rename records still migrate losslessly.
        let legacyFile = root.appendingPathComponent("legacy/tasks.json")
        try FileManager.default.createDirectory(at: legacyFile.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        var legacyRecord = try JSONSerialization.jsonObject(with: data([other])) as! [[String: Any]]
        legacyRecord[0].removeValue(forKey: "scheduledFor")
        legacyRecord[0]["category"] = "content"
        let legacyData = try JSONSerialization.data(withJSONObject: legacyRecord)
        try legacyData.write(to: legacyFile)
        let legacy = TodoStore(fileURL: legacyFile)
        check(legacy.tasks.first?.category == .work, "legacy category migration")
        check(legacy.tasks.first?.scheduledFor == day, "legacy date migration")
        check(try! Data(contentsOf: legacy.backupURL!) == legacyData,
              "pre-migration backup preserves original bytes")

        // Optional private fixture: report counts only, never titles or schedule data.
        if CommandLine.arguments.count > 1 {
            let fixture = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
            let fixtureFile = root.appendingPathComponent("fixture/tasks.json")
            try FileManager.default.createDirectory(at: fixtureFile.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try fixture.write(to: fixtureFile)
            let existing = try JSONDecoder().decode([TodoTask].self, from: fixture)
            let fixtureStore = TodoStore(fileURL: fixtureFile)
            check(fixtureStore.saveError == nil, "real v1.5 data loads")
            check(try! records(fixtureStore.tasks) == records(existing),
                  "real schedules retain all fields")
            check(try! Data(contentsOf: fixtureFile) == fixture, "real fixture unchanged on load")
            check(try! Data(contentsOf: fixtureStore.backupURL!) == fixture,
                  "real fixture backed up exactly")
            if let last = fixtureStore.tasks.last, let first = fixtureStore.tasks.first,
               last.id != first.id {
                fixtureStore.move(last.id, to: first.category, relativeTo: first.id)
                let reload = TodoStore(fileURL: fixtureFile)
                check(reload.tasks.count == existing.count, "real data count retained after save/reload")
                let before = try records(existing)
                let after = try records(reload.tasks)
                check(Set(before.keys) == Set(after.keys), "real task IDs retained")
                for (id, value) in before {
                    let expectedRecord = value.mutableCopy() as! NSMutableDictionary
                    if id == last.id.uuidString { expectedRecord["category"] = first.category.rawValue }
                    check(after[id] == expectedRecord, "real task metadata retained")
                }
            }
            print("Private fixture: \(existing.count) schedules verified")
        }
        check(RichTextFormatting.fontSize == 12, "editor font size unchanged")
        print("PASS: \(checks) persistence and reordering checks")
    }
}
