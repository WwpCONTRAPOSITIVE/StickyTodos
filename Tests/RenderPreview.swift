import AppKit
import SwiftUI

/// Render synthetic data only. This never opens or writes the user's task file.
@main
@MainActor
struct RenderPreview {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("StickyTodos-preview-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = TodoStore(fileURL: root.appendingPathComponent("tasks.json"))
        let day = Calendar.current.startOfDay(for: Date())
        store.add("Review market news / 阅读市场新闻", to: .finance, on: day)
        store.add("Prepare spring week application", to: .finance, on: day)
        store.add("Complete probability problem sheet", to: .study, on: day)
        store.add("复习线性代数 · eigenvalues", to: .study, on: day)
        store.add("Weekly society event", to: .events, on: day)
        store.add("Buy groceries / 购买生活用品", to: .life, on: day)
        store.add("Write project notes", to: .work, on: day, repeatRule: .daily)
        store.toggle(store.tasks[1].id, on: day)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 390, height: 610),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for scheme in [ColorScheme.light, ColorScheme.dark] {
            let view = NSHostingView(rootView: ContentView().environmentObject(store)
                .environment(\.colorScheme, scheme))
            window.contentView = view
            view.frame = NSRect(x: 0, y: 0, width: 390, height: 610)
            view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
                fatalError("Could not render preview")
            }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            guard let png = bitmap.representation(using: .png, properties: [:]) else {
                fatalError("Could not encode preview")
            }
            let name = scheme == .light ? "light.png" : "dark.png"
            try png.write(to: output.appendingPathComponent(name))
        }
        print("Rendered light and dark previews using synthetic data")
    }
}
