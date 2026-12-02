import SwiftUI

struct PersonalizationForm: View {
    @ObservedObject var settings: PersonalizationStore
    @Environment(\.dismiss) private var dismiss
    @State private var drafts: [String: String]
    @State private var mottoDraft: String

    init(settings: PersonalizationStore) {
        self.settings = settings
        _drafts = State(initialValue: Dictionary(uniqueKeysWithValues:
            TodoCategory.allCases.map { ($0.rawValue, settings.name(for: $0)) }
        ))
        _mottoDraft = State(initialValue: settings.motto)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("自定义 StickyTodos")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(StickyPalette.ink)
            Text("修改五个板块的显示名称，不会移动或删除已有任务。")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(.secondary)
            ForEach(TodoCategory.allCases) { category in
                HStack(spacing: 10) {
                    Image(systemName: category.symbol)
                        .foregroundStyle(StickyPalette.category(category))
                        .frame(width: 22)
                    Text(category.title)
                        .font(.system(size: 12, design: .rounded))
                        .frame(width: 65, alignment: .leading)
                    TextField("板块名称", text: Binding(
                        get: { drafts[category.rawValue] ?? "" },
                        set: { drafts[category.rawValue] = $0 }
                    ))
                    .textFieldStyle(.roundedBorder)
                }
            }
            Divider()
            Text("标题下方的激励语")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
            TextField("写一句鼓励自己的话", text: $mottoDraft)
                .textFieldStyle(.roundedBorder)
            Text("留空可恢复默认名称或激励语。")
                .font(.system(size: 10, design: .rounded))
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("取消") { dismiss() }
                Button("保存") {
                    for category in TodoCategory.allCases {
                        settings.setName(drafts[category.rawValue] ?? "", for: category)
                    }
                    settings.setMotto(mottoDraft)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(StickyPalette.ink)
            }
        }
        .padding(20)
        .frame(width: 390)
        .background(StickyPalette.canvas)
    }
}
