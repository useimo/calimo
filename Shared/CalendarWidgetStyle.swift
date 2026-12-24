import SwiftUI
import WidgetKit
import AppIntents

/// Each installed widget can either follow its host's appearance or use one fixed palette.
enum WidgetTheme: String, AppEnum {
    case system, light, blackGlass, smokeGray, midnight, indigo

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Theme"
    static let caseDisplayRepresentations: [WidgetTheme: DisplayRepresentation] = [
        .system: "System", .light: "Light", .blackGlass: "Black Glass",
        .smokeGray: "Smoke Gray", .midnight: "Midnight", .indigo: "Indigo"
    ]

    func resolved(systemDark: Bool) -> CalendarTheme {
        switch self {
        case .system: Appearance.system.resolved(systemDark: systemDark)
        case .light: .light
        case .blackGlass: .blackGlass
        case .smokeGray: .smokeGray
        case .midnight: .midnight
        case .indigo: .indigo
        }
    }
}

struct CalimoWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Calimo"
    @Parameter(title: "Theme", default: .system) var theme: WidgetTheme
}

struct CalendarWidgetBackground: View {
    let colors: CalendarPalette
    var lunarDay: Int?

    var body: some View {
        ThemeBackdrop(colors: colors)
            .overlay(alignment: .bottom) {
                if let lunarDay, !colors.highContrast {
                    MoonriseSky(theme: colors.theme, lunarDay: lunarDay)
                        .frame(height: 68)
                        .mask(LinearGradient(colors: [.clear, .black, .black], startPoint: .top, endPoint: .bottom))
                }
            }
            .overlay {
                if colors.transparency > 0 {
                    ContainerRelativeShape().strokeBorder(colors.glassEdge, lineWidth: 1)
                }
            }
    }
}

struct CalendarWidgetStyle: ViewModifier {
    let theme: WidgetTheme
    var lunarDay: Int?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduce
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground

    func body(content: Content) -> some View {
        let fullColor = mode == .fullColor && showsBackground
        let high = contrast == .increased
        let choice: WidgetTheme = fullColor ? theme : .system
        let resolved = choice.resolved(systemDark: scheme == .dark)
        let colors = CalendarPalette(theme: resolved, highContrast: high,
                                     transparency: Appearance.transparency(nil, reduceTransparency: reduce,
                                                                           increasedContrast: high))
        content
            .environment(\.calendarPalette, colors)
            .foregroundStyle(colors.ink, colors.secondary)
            .tint(colors.accent)
            .environment(\.colorScheme, resolved.isDark ? .dark : .light)
            .containerBackground(for: .widget) {
                if fullColor { CalendarWidgetBackground(colors: colors, lunarDay: lunarDay) }
            }
    }
}
