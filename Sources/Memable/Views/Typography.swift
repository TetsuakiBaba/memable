import AppKit
import SwiftUI

/// User-adjustable typesetting for note text (preview and editor share these values).
struct TypographySettings: Codable, Hashable {
    /// Latin (欧文) font family; empty = system font.
    var latinFamily = "Helvetica Neue"
    /// Japanese (和文) font family used for kana/kanji; empty = system fallback.
    var japaneseFamily = "Hiragino Sans"
    /// Monospaced family for `code`; empty = system monospaced (SF Mono).
    var monoFamily = ""
    /// Body size in points.
    var fontSize: Double = 13
    /// Line pitch (行送り) as a multiple of the font size.
    var lineHeight: Double = 1.7
    /// Letter spacing (字間) in em.
    var letterSpacing: Double = 0.04
    /// OpenType `palt`: proportional widths for Japanese punctuation and kana (約物詰め).
    var proportionalJapanese = true

    static let `default` = TypographySettings()

    static let fontSizeRange: ClosedRange<Double> = 10...24
    static let lineHeightRange: ClosedRange<Double> = 1.0...2.4
    static let letterSpacingRange: ClosedRange<Double> = -0.05...0.2

    init() {}

    /// Tolerates missing keys so settings saved by older versions keep loading.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = TypographySettings()
        latinFamily = try container.decodeIfPresent(String.self, forKey: .latinFamily) ?? fallback.latinFamily
        japaneseFamily = try container.decodeIfPresent(String.self, forKey: .japaneseFamily) ?? fallback.japaneseFamily
        monoFamily = try container.decodeIfPresent(String.self, forKey: .monoFamily) ?? fallback.monoFamily
        fontSize = (try container.decodeIfPresent(Double.self, forKey: .fontSize) ?? fallback.fontSize)
            .clamped(to: Self.fontSizeRange)
        lineHeight = (try container.decodeIfPresent(Double.self, forKey: .lineHeight) ?? fallback.lineHeight)
            .clamped(to: Self.lineHeightRange)
        letterSpacing = (try container.decodeIfPresent(Double.self, forKey: .letterSpacing) ?? fallback.letterSpacing)
            .clamped(to: Self.letterSpacingRange)
        proportionalJapanese = try container.decodeIfPresent(Bool.self, forKey: .proportionalJapanese)
            ?? fallback.proportionalJapanese
    }

    @MainActor var resolved: ResolvedTypography { ResolvedTypography.for(self) }
}

/// Fonts and metrics derived from `TypographySettings`, cached per settings value.
struct ResolvedTypography {
    let settings: TypographySettings
    let body: NSFont
    let bold: NSFont
    let heading: NSFont
    let subheading: NSFont
    let code: NSFont
    /// Exact line pitch in points.
    let lineHeight: CGFloat
    /// Extra leading for systems without exact line height in SwiftUI (macOS < 26).
    let lineSpacing: CGFloat
    /// Letter spacing in points.
    let tracking: CGFloat
    /// TextKit puts the extra leading of a fixed line height above the glyphs, SwiftUI puts it below:
    /// the editor shifts its text up by this much so editing does not make the text jump.
    let editorOriginShift: CGFloat

    /// SwiftUI `Text` gained exact line heights in macOS 26; older systems fall back to line spacing.
    static var supportsExactLineHeight: Bool {
        if #available(macOS 26, *) { return true }
        return false
    }

    @MainActor private static var cache: [TypographySettings: ResolvedTypography] = [:]

    @MainActor
    static func `for`(_ settings: TypographySettings) -> ResolvedTypography {
        if let cached = cache[settings] { return cached }
        let value = ResolvedTypography(settings)
        if cache.count > 8 { cache.removeAll() }
        cache[settings] = value
        return value
    }

    private init(_ settings: TypographySettings) {
        self.settings = settings
        let size = CGFloat(settings.fontSize)
        body = Self.font(settings, size: size, bold: false)
        bold = Self.font(settings, size: size, bold: true)
        heading = Self.font(settings, size: (size * 1.16).rounded(), bold: true)
        subheading = Self.font(settings, size: (size * 1.08).rounded(), bold: true)
        code = Self.monoFont(settings.monoFamily, size: (size * 0.92).rounded())
        lineHeight = (size * CGFloat(settings.lineHeight)).rounded()

        let layout = NSLayoutManager()
        var natural = layout.defaultLineHeight(for: body)
        if let japanese = Self.familyFont(settings.japaneseFamily.isEmpty ? "Hiragino Sans" : settings.japaneseFamily,
                                          size: size, bold: false) {
            natural = max(natural, layout.defaultLineHeight(for: japanese))
        }
        lineSpacing = max(0, lineHeight - natural)
        tracking = size * CGFloat(settings.letterSpacing)
        editorOriginShift = Self.supportsExactLineHeight
            ? max(0, lineHeight - (body.ascender - body.descender + body.leading)).rounded() : 0
    }

    // MARK: Paragraph attributes for the plain-text editor and measurement

    var paragraphStyle: NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        if Self.supportsExactLineHeight {
            style.minimumLineHeight = lineHeight
            style.maximumLineHeight = lineHeight
        } else {
            style.lineSpacing = lineSpacing
        }
        return style
    }

    var editorAttributes: [NSAttributedString.Key: Any] {
        [.font: body, .paragraphStyle: paragraphStyle, .tracking: tracking, .foregroundColor: Theme.noteTextNS]
    }

    /// Height of `text` laid out in the editor at `width`.
    func editorTextHeight(_ text: String, width: CGFloat) -> CGFloat {
        let measured = text.isEmpty ? " " : text + (text.hasSuffix("\n") ? " " : "")
        return ceil(NSAttributedString(string: measured, attributes: editorAttributes)
            .boundingRect(with: NSSize(width: max(40, width), height: .greatestFiniteMagnitude),
                          options: [.usesLineFragmentOrigin, .usesFontLeading]).height)
    }

    // MARK: Font construction

    static func familyFont(_ family: String, size: CGFloat, bold: Bool) -> NSFont? {
        guard !family.isEmpty else { return nil }
        let manager = NSFontManager.shared
        if bold, let font = manager.font(withFamily: family, traits: .boldFontMask, weight: 9, size: size) { return font }
        // Weight 4 picks the lighter text face where one exists (e.g. Hiragino Sans W3).
        return manager.font(withFamily: family, traits: [], weight: 4, size: size)
            ?? manager.font(withFamily: family, traits: [], weight: 5, size: size)
    }

    private static let paltFeature: [[NSFontDescriptor.FeatureKey: Int]] = [
        [.typeIdentifier: kTextSpacingType, .selectorIdentifier: kAltProportionalTextSelector]
    ]

    private static func font(_ settings: TypographySettings, size: CGFloat, bold: Bool) -> NSFont {
        let base = familyFont(settings.latinFamily, size: size, bold: bold)
            ?? .systemFont(ofSize: size, weight: bold ? .bold : .regular)
        guard let japanese = familyFont(settings.japaneseFamily, size: size, bold: bold) else { return base }
        var japaneseDescriptor = japanese.fontDescriptor
        var descriptor = base.fontDescriptor
        if settings.proportionalJapanese {
            japaneseDescriptor = japaneseDescriptor.addingAttributes([.featureSettings: paltFeature])
            descriptor = descriptor.addingAttributes([.featureSettings: paltFeature])
        }
        descriptor = descriptor.addingAttributes([.cascadeList: [japaneseDescriptor]])
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    private static func monoFont(_ family: String, size: CGFloat) -> NSFont {
        familyFont(family, size: size, bold: false) ?? .monospacedSystemFont(ofSize: size, weight: .regular)
    }
}

extension NSFont {
    var swiftUIFont: Font { Font(self as CTFont) }
}

/// Font families offered in Settings (computed once; scanning glyph coverage takes ~0.1 s).
@MainActor
enum FontCatalog {
    struct Family: Hashable, Identifiable {
        let name: String
        let displayName: String
        var id: String { name }
    }

    static let all: [Family] = NSFontManager.shared.availableFontFamilies
        .filter { !$0.hasPrefix(".") }
        .map(family)

    static let japanese: [Family] = all.filter { family in
        guard let font = NSFont(descriptor: NSFontDescriptor(fontAttributes: [.family: family.name]), size: 12) else { return false }
        let set = font.coveredCharacterSet
        // Hiragana あ, katakana ア and a common kanji 漢; excludes Chinese-only and Korean fonts.
        return [0x3042, 0x30A2, 0x6F22].allSatisfy { Unicode.Scalar($0).map(set.contains) ?? false }
            && !family.name.hasSuffix(" SC") && !family.name.hasSuffix(" TC") && !family.name.hasSuffix(" HK")
    }

    static let monospaced: [Family] = {
        let names = NSFontManager.shared.availableFontNames(with: .fixedPitchFontMask) ?? []
        let families = Set(names.compactMap { NSFont(name: $0, size: 12)?.familyName }.filter { !$0.hasPrefix(".") })
        return families.sorted().map(family)
    }()

    private static func family(_ name: String) -> Family {
        Family(name: name, displayName: NSFontManager.shared.localizedName(forFamily: name, face: nil))
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self { min(max(self, range.lowerBound), range.upperBound) }
}
