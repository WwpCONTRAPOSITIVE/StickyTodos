import SwiftUI

/// Shared editor for creation and edits. Save reads the live NSTextView.
struct TaskTextForm: View {
    let heading: String
    let categoryName: String
    let onCancel: () -> Void
    let onSave: (String, [BoldSpan], [BoldSpan], [BoldSpan]) -> Void

    @State private var title: String
    @State private var bold: [BoldSpan]
    @State private var red: [BoldSpan]
    @State private var highlight: [BoldSpan]
    @State private var handle = RichTextEditorHandle()
    @State private var showEmptyMessage = false

    init(heading: String, categoryName: String, title: String,
         bold: [BoldSpan] = [], red: [BoldSpan] = [], highlight: [BoldSpan] = [],
         onCancel: @escaping () -> Void,
         onSave: @escaping (String, [BoldSpan], [BoldSpan], [BoldSpan]) -> Void) {
        self.heading = heading
        self.categoryName = categoryName
        self.onCancel = onCancel
        self.onSave = onSave
        _title = State(initialValue: title)
        _bold = State(initialValue: bold)
        _red = State(initialValue: red)
        _highlight = State(initialValue: highlight)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text(heading)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                Spacer()
                Text(categoryName)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background(StickyPalette.lavender.opacity(0.18), in: Capsule())
            }
            Text("选中文字后用下方按钮或右键调整格式；光标处点按钮可设置接下来输入的文字")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            RichTextEditor(text: $title, spans: $bold, redSpans: $red,
                           highlightSpans: $highlight, handle: handle)
                .frame(height: 150)
                .background(StickyPalette.paper, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(StickyPalette.ink.opacity(0.13)))
            HStack(spacing: 7) {
                formatButton("B", color: StickyPalette.ink) { handle.toggleBold() }
                    .help("加粗，⌘B")
                formatButton("红字", color: StickyPalette.coral) { handle.toggleRed() }
                formatButton("高亮", color: StickyPalette.amber) { handle.toggleHighlight() }
                Spacer()
            }
            if showEmptyMessage {
                Text("请先输入任务内容")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(StickyPalette.coral)
            }
            HStack {
                Spacer()
                Button("取消", action: onCancel)
                Button("保存") {
                    let value = handle.snapshot() ?? (title, bold, red, highlight)
                    guard !value.0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        showEmptyMessage = true
                        return
                    }
                    onSave(value.0, value.1, value.2, value.3)
                }
                .buttonStyle(.borderedProminent)
                .tint(StickyPalette.ink)
            }
        }
        .padding(20)
        .frame(width: 390)
        .background(StickyPalette.canvas)
    }

    private func formatButton(_ label: String, color: Color,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .padding(.horizontal, 10).frame(height: 28)
        }
        .buttonStyle(.plain)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
    }
}
