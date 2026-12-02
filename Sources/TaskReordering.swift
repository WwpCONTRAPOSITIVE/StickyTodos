import AppKit
import SwiftUI
import UniformTypeIdentifiers

private let taskDragType = UTType(exportedAs: "local.stickytodos.task", conformingTo: .data)

enum TaskDropPosition: Equatable {
    case before(UUID)
    case after(UUID)
    case end(TodoCategory)
}

@MainActor
final class TaskDragState: ObservableObject {
    var sourceID: UUID?
    @Published var destination: TaskDropPosition?

    func provider(for id: UUID) -> NSItemProvider {
        sourceID = id
        destination = nil
        let provider = NSItemProvider()
        provider.registerDataRepresentation(
            forTypeIdentifier: taskDragType.identifier, visibility: .ownProcess
        ) { completion in
            completion(Data(id.uuidString.utf8), nil)
            return nil
        }
        return provider
    }

    func reset() {
        destination = nil
        sourceID = nil
    }
}

/// A native drag source gives tasks an explicit, visible grip and avoids
/// competing with SwiftUI's double-click editor and context-menu gestures.
private final class TaskDragHandleView: NSView, NSDraggingSource {
    var taskID = UUID()
    var taskTitle = ""
    weak var drag: TaskDragState?
    private var pressPoint: NSPoint?
    private var dragging = false

    override var mouseDownCanMoveWindow: Bool { false }
    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.secondaryLabelColor.setFill()
        let centre = NSPoint(x: bounds.midX, y: bounds.midY)
        for x in [-3.0, 3.0] {
            for y in [-5.0, 0.0, 5.0] {
                NSBezierPath(ovalIn: NSRect(
                    x: centre.x + x - 1.2, y: centre.y + y - 1.2,
                    width: 2.4, height: 2.4
                )).fill()
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        pressPoint = event.locationInWindow
    }

    override func mouseUp(with event: NSEvent) {
        pressPoint = nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard !dragging, let pressPoint, let drag,
              hypot(event.locationInWindow.x - pressPoint.x,
                    event.locationInWindow.y - pressPoint.y) >= 3 else { return }

        drag.sourceID = taskID
        drag.destination = nil
        let item = NSPasteboardItem()
        item.setString(taskID.uuidString, forType: NSPasteboard.PasteboardType(taskDragType.identifier))
        let draggingItem = NSDraggingItem(pasteboardWriter: item)
        let preview = NSImage(size: NSSize(width: 240, height: 30))
        preview.lockFocus()
        NSColor.controlBackgroundColor.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 240, height: 30),
                     xRadius: 6, yRadius: 6).fill()
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        (taskTitle as NSString).draw(
            in: NSRect(x: 9, y: 7, width: 222, height: 18),
            withAttributes: [.font: AppTypography.roundedFont(size: 12, weight: .medium),
                             .foregroundColor: NSColor.labelColor,
                             .paragraphStyle: paragraph]
        )
        preview.unlockFocus()
        draggingItem.setDraggingFrame(NSRect(x: -216, y: 0, width: 240, height: 30),
                                     contents: preview)
        dragging = true
        self.pressPoint = nil
        let session = beginDraggingSession(with: [draggingItem], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    func draggingSession(
        _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        context == .withinApplication ? .move : []
    }

    func draggingSession(
        _ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation
    ) {
        dragging = false
        pressPoint = nil
        drag?.reset()
    }
}

struct TaskDragHandle: NSViewRepresentable {
    let task: TodoTask
    let drag: TaskDragState

    func makeNSView(context: Context) -> NSView {
        let view = TaskDragHandleView()
        configure(view)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        guard let view = view as? TaskDragHandleView else { return }
        configure(view)
    }

    private func configure(_ view: TaskDragHandleView) {
        view.taskID = task.id
        view.taskTitle = task.title
        view.drag = drag
        view.toolTip = "按住六个点上下拖动，蓝线处松开即可排序"
        view.setAccessibilityElement(true)
        view.setAccessibilityLabel("拖动任务以调整顺序")
        view.setAccessibilityHelp(view.toolTip)
    }
}

/// Reorder only on release. Leaving the app or cancelling a drag changes no data.
private struct TaskDropDelegate: DropDelegate {
    let store: TodoStore
    let drag: TaskDragState
    let category: TodoCategory
    let taskID: UUID?
    var rowHeight: CGFloat = 24
    var didDrop: (() -> Void)?

    func validateDrop(info: DropInfo) -> Bool {
        guard info.hasItemsConforming(to: [taskDragType]),
              let source = drag.sourceID,
              store.tasks.contains(where: { $0.id == source }) else { return false }
        return taskID != source
    }

    private func position(at info: DropInfo) -> TaskDropPosition {
        guard let taskID else { return .end(category) }
        return info.location.y < rowHeight / 2 ? .before(taskID) : .after(taskID)
    }

    func dropEntered(info: DropInfo) {
        if validateDrop(info: info) { drag.destination = position(at: info) }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard validateDrop(info: info) else { return DropProposal(operation: .cancel) }
        drag.destination = position(at: info)
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        switch drag.destination {
        case .before(let id), .after(let id):
            if id == taskID { drag.destination = nil }
        case .end(let group):
            if taskID == nil && group == category { drag.destination = nil }
        case nil:
            break
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        guard validateDrop(info: info), let source = drag.sourceID else { return false }
        let destination = position(at: info)
        withAnimation(.easeInOut(duration: 0.16)) {
            switch destination {
            case .before(let target):
                store.move(source, to: category, relativeTo: target, after: false)
            case .after(let target):
                store.move(source, to: category, relativeTo: target, after: true)
            case .end:
                store.move(source, to: category)
            }
            didDrop?()
        }
        drag.reset()
        return true
    }
}

private struct ReorderableTask: ViewModifier {
    @EnvironmentObject private var store: TodoStore
    @ObservedObject var drag: TaskDragState
    let task: TodoTask
    @State private var rowHeight: CGFloat = 24

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .background {
                GeometryReader { geometry in
                    Color.clear
                        .onAppear { rowHeight = geometry.size.height }
                        .onChange(of: geometry.size.height) { rowHeight = $0 }
                }
            }
            .overlay(alignment: .top) {
                if drag.destination == .before(task.id) { insertionLine.offset(y: -3) }
            }
            .overlay(alignment: .bottom) {
                if drag.destination == .after(task.id) { insertionLine.offset(y: 3) }
            }
            .onDrop(of: [taskDragType], delegate: TaskDropDelegate(
                store: store, drag: drag, category: task.category,
                taskID: task.id, rowHeight: rowHeight
            ))
    }

    private var insertionLine: some View {
        Capsule().fill(Color.accentColor).frame(height: 2).allowsHitTesting(false)
    }
}

private struct CategoryDropTarget: ViewModifier {
    @EnvironmentObject private var store: TodoStore
    @ObservedObject var drag: TaskDragState
    let category: TodoCategory
    let didDrop: () -> Void

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: 5)
                    .fill(drag.destination == .end(category)
                          ? Color.accentColor.opacity(0.18) : .clear)
                    .padding(-4)
            }
            .onDrop(of: [taskDragType], delegate: TaskDropDelegate(
                store: store, drag: drag, category: category,
                taskID: nil, didDrop: didDrop
            ))
    }
}

extension View {
    func reorderableTask(_ task: TodoTask, drag: TaskDragState) -> some View {
        modifier(ReorderableTask(drag: drag, task: task))
    }

    func taskCategoryDropTarget(
        _ category: TodoCategory, drag: TaskDragState, didDrop: @escaping () -> Void
    ) -> some View {
        modifier(CategoryDropTarget(drag: drag, category: category, didDrop: didDrop))
    }
}
