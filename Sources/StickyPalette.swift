import SwiftUI

enum StickyPalette {
    static let canvas = Color(red: 0.992, green: 0.977, blue: 0.945)
    static let paper = Color(red: 1.0, green: 0.995, blue: 0.977)
    static let ink = Color(red: 0.16, green: 0.23, blue: 0.27)
    static let lavender = Color(red: 0.45, green: 0.43, blue: 0.82)
    static let coral = Color(red: 0.81, green: 0.33, blue: 0.32)
    static let amber = Color(red: 0.86, green: 0.57, blue: 0.16)
    static let mint = Color(red: 0.74, green: 0.90, blue: 0.79)
    static let leaf = Color(red: 0.40, green: 0.70, blue: 0.45)
    static let leafDark = Color(red: 0.20, green: 0.48, blue: 0.34)
    static let bark = Color(red: 0.57, green: 0.36, blue: 0.25)

    static func category(_ category: TodoCategory) -> Color {
        switch category {
        case .finance: return lavender
        case .study: return Color(red: 0.29, green: 0.57, blue: 0.79)
        case .events: return amber
        case .work: return leafDark
        case .life: return coral
        }
    }
}
