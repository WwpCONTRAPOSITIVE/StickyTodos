import Combine
import Foundation

/// Display names are kept separately from tasks; category identifiers stay stable.
final class PersonalizationStore: ObservableObject {
    static let defaultMotto = "把今天过成喜欢的样子"
    private static let namesKey = "StickyTodos.customCategoryNames"
    private static let mottoKey = "StickyTodos.customMotto"

    @Published private(set) var names: [String: String]
    @Published private(set) var motto: String
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        names = defaults.dictionary(forKey: Self.namesKey) as? [String: String] ?? [:]
        let saved = defaults.string(forKey: Self.mottoKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        motto = saved.isEmpty ? Self.defaultMotto : saved
    }

    func name(for category: TodoCategory) -> String {
        let saved = names[category.rawValue]?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return saved.isEmpty ? category.title : saved
    }

    func setName(_ text: String, for category: TodoCategory) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty || value == category.title {
            names.removeValue(forKey: category.rawValue)
        } else {
            names[category.rawValue] = value
        }
        defaults.set(names, forKey: Self.namesKey)
    }

    func setMotto(_ text: String) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        motto = value.isEmpty ? Self.defaultMotto : value
        defaults.set(motto, forKey: Self.mottoKey)
    }
}
