//
//  MarketingScreenshotFixtures.swift
//  SwiftBible
//

#if DEBUG
import SwiftUI

/// Reader settings for the DEBUG-only `-marketingScreenshots` launch argument (see `AppEnvironment`),
/// set by `MarketingScreenshotTests`. Annotations come from `LibrarySeedFixtures`.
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

    /// Text size steps per theme (0 = system size)
    private static let textSizeSteps: [ReaderTheme: Int] = [.linen: 1, .folio: -1, .ember: 3]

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
