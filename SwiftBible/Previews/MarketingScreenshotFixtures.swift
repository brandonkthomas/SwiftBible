//
//  MarketingScreenshotFixtures.swift
//  SwiftBible
//

#if DEBUG
import SwiftUI

/// Reader settings for the DEBUG-only `-marketingScreenshots` launch argument (see `AppEnvironment`),
/// set by `MarketingScreenshotTests`. Annotations come from `LibrarySeedFixtures`
/// (plus a few for the search results image).
///
/// Scripture is NOT included here: it is licensed and this repo is public. The app reads its normal
/// passage cache and only requests chapters which that cache is missing
enum MarketingScreenshotFixtures {

    // MARK: Properties (Private)

    // Launch arguments, passed as "-name value"; UserDefaults reads those too
    private static let bookArgument = "marketingScreenshotBook"
    private static let chapterArgument = "marketingScreenshotChapter"
    private static let themeArgument = "marketingScreenshotTheme"

    /// Customizations per theme; Ink and Ember are captured in dark mode, the others in light mode
    private static let themeChanges: [ReaderTheme: ReaderThemeCustom] = [
        .classic: ReaderThemeCustom(
            backgroundColorLight: Color.Resolved(red: 0.9215546, green: 0.9215546, blue: 0.91371155)),
        .linen: ReaderThemeCustom(backgroundColorLight: color(0xF4ECDD),
                                  primaryTextColorLight: color(0x3A2E22),
                                  secondaryTextColorLight: color(0x8A7A66),
                                  lineSpacingPercent: 165,
                                  marginPoints: 28),
        .ink: ReaderThemeCustom(backgroundColorDark: color(0x10182B),
                                primaryTextColorDark: color(0xE8E4D8),
                                secondaryTextColorDark: color(0x8C93A8),
                                fontWeight: .regular,
                                lineSpacingPercent: 140),
        .folio: ReaderThemeCustom(backgroundColorLight: color(0xDFE9DF),
                                  primaryTextColorLight: color(0x1F3327),
                                  secondaryTextColorLight: color(0x66796C),
                                  lineSpacingPercent: 125,
                                  marginPoints: 20),
        .ember: ReaderThemeCustom(backgroundColorDark: color(0x1E1410),
                                  primaryTextColorDark: color(0xF0D9B8),
                                  secondaryTextColorDark: color(0xA1866B),
                                  lineSpacingPercent: 155,
                                  marginPoints: 32)
    ]

    /// `-marketingScreenshotTheme paper`: Classic in warm paper colors, light and dark; for the
    /// App Store search results image
    private static let paperArgumentValue = "paper"
    private static let paperChanges = ReaderThemeCustom(backgroundColorLight: color(0xF2EDE3),
                                                        backgroundColorDark: color(0x221C19),
                                                        primaryTextColorLight: color(0x2A2622),
                                                        primaryTextColorDark: color(0xE9E2D6),
                                                        secondaryTextColorLight: color(0x7A7066),
                                                        secondaryTextColorDark: color(0x9C9184))

    /// Added to John 1 with the paper colors: more highlight colors, and a note's marker
    private static let paperAnnotations: [VerseAnnotation] = [
        (verse: 2, content: AnnotationContent.highlight(.blue)),
        (verse: 4, content: .note("Life and light, together.")),
        (verse: 8, content: .highlight(.green))
    ].map { verse, content in
        VerseAnnotation(id: UUID(),
                        translationID: 111, // NIV
                        bookCode: "JHN",
                        chapter: 1,
                        startVerse: verse,
                        endVerse: nil,
                        content: content,
                        createdAt: Date(timeIntervalSinceReferenceDate: 814186800))
    }

    private static var usesPaperColors: Bool {
        UserDefaults.standard.string(forKey: themeArgument) == paperArgumentValue
    }

    /// Text size steps per theme (0 = system size)
    private static let textSizeSteps: [ReaderTheme: Int] = [.linen: 1, .folio: -1, .ember: 3]

    // MARK: Properties

    /// Library contents
    static var annotations: [VerseAnnotation] {
        LibrarySeedFixtures.annotations + (usesPaperColors ? paperAnnotations : [])
    }

    // MARK: Functions

    /// Opens the passage and theme from the launch arguments (default: John 1, NIV, Classic)
    static func apply(to preferencesStore: PreferencesStore) {
        let arguments = UserDefaults.standard
        let theme = arguments.string(forKey: themeArgument).flatMap(ReaderTheme.preset(withID:)) ?? .classic

        preferencesStore.readerPosition = ReaderPosition(
            translationID: 111, // NIV
            bookCode: arguments.string(forKey: bookArgument) ?? "JHN",
            chapter: max(arguments.integer(forKey: chapterArgument), 1)) // 0 = not provided
        preferencesStore.readerTheme = theme
        preferencesStore.readerTextSizeStep = textSizeSteps[theme] ?? 0
        preferencesStore.readerThemeCustomChanges = Dictionary(
            uniqueKeysWithValues: themeChanges.map { ($0.key.rawValue, $0.value) })
        if usesPaperColors {
            preferencesStore.readerThemeCustomChanges[ReaderTheme.classic.rawValue] = paperChanges
        }
    }

    // MARK: Functions (Private)

    /// 0xRRGGBB
    private static func color(_ hex: Int) -> Color.Resolved {
        Color.Resolved(red: Float((hex >> 16) & 0xFF) / 255,
                       green: Float((hex >> 8) & 0xFF) / 255,
                       blue: Float(hex & 0xFF) / 255)
    }
}
#endif
