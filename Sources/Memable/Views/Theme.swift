import AppKit
import MemableCore
import SwiftUI

/// Quiet, print-like palette: paper white, sumi ink and hairline rules.
/// Color is reserved for the notes themselves and thin stage markers.
enum Theme {
    static let surface = Color(light: 0xF7F6F2, dark: 0x171716)
    static let surfaceContainer = Color(light: 0xECEBE6, dark: 0x242423)
    /// Sumi ink: selection, active group, focus.
    static let primary = Color(light: 0x1C1C1C, dark: 0xECEBE7)
    static let onPrimary = Color(light: 0xFFFFFF, dark: 0x1C1C1C)
    static let secondaryContainer = Color(light: 0xE2E0DA, dark: 0x353431)
    static let outline = Color(light: 0x8C8A85, dark: 0x8F8D88)
    static let error = Color(light: 0xB8322A, dark: 0xF2B8B5)
    static let hairline = Color.black.opacity(0.12)

    static let noteRadius: CGFloat = 4

    /// Notes keep their paper colors in dark mode, so their text is always dark.
    static let noteText = Color(hex: 0x222222)
    static let noteTextNS = NSColor(hex: 0x222222)
    static let internalLink = Color(hex: 0x2C4A73)

    static func columnBackground(_ role: KanbanColumnRole) -> Color {
        Color(light: 0xEFEEEA, dark: 0x1F1F1E)
    }

    static func columnHeader(_ role: KanbanColumnRole) -> Color {
        Color.clear
    }

    /// Thin rule above each Kanban column: ochre, indigo, green.
    static func columnAccent(_ role: KanbanColumnRole) -> Color {
        switch role {
        case .todo: return Color(light: 0xB07A2A, dark: 0xD9A653)
        case .progress: return Color(light: 0x2C4A73, dark: 0x7FA3D6)
        case .done: return Color(light: 0x3E6B4C, dark: 0x7DB48E)
        }
    }

    static func columnBorder(_ role: KanbanColumnRole) -> Color {
        outline.opacity(0.3)
    }
}

extension NoteColor {
    /// Muted, paper-like display tones (the stored value is still the color name).
    var displayHex: UInt32 {
        switch self {
        case .yellow: return 0xF3E7B2
        case .blue: return 0xDCE6EF
        case .green: return 0xDFE8D6
        case .red: return 0xF3DED7
        case .gray: return 0xE7E5E0
        case .pink: return 0xF0DFE5
        }
    }

    var swiftUIColor: Color { Color(hex: displayHex) }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(nsColor: NSColor(hex: hex))
    }

    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
    }
}
