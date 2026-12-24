import SwiftUI

extension Color {
    init(_ rgb: RGB) { self.init(red: rgb.red, green: rgb.green, blue: rgb.blue) }
    init(rgb: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((rgb >> 16) & 255) / 255,
                  green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255,
                  opacity: opacity)
    }
}

/// Common values for the menu panel, the app, settings and full-color widgets.
private struct ThemeColors {
    let surface, well, divider, secondary, muted, accent, onAccent: UInt32
    let reflection: UInt32
}

private extension CalendarTheme {
    var colors: ThemeColors {
        switch self {
        case .light:
            ThemeColors(surface: 0xfefffc, well: 0xeaf3ef, divider: 0xdee7e3, secondary: 0x516668,
                        muted: 0x687879, accent: 0x106964, onAccent: 0xffffff, reflection: 0xc3e2d9)
        case .blackGlass:
            ThemeColors(surface: 0x0e0e11, well: 0x252529, divider: 0x39393f, secondary: 0xc4c4cc,
                        muted: 0xa2a2ac, accent: 0xf2f2f5, onAccent: 0x111114, reflection: 0x999ba6)
        case .smokeGray:
            ThemeColors(surface: 0x36383d, well: 0x4a4d54, divider: 0x5d6067, secondary: 0xe1e2e6,
                        muted: 0xc6c8ce, accent: 0xfafafa, onAccent: 0x27292e, reflection: 0x999ca4)
        case .midnight:
            ThemeColors(surface: 0x101929, well: 0x1d2d45, divider: 0x30425d, secondary: 0xbacbe1,
                        muted: 0x99adc8, accent: 0x98caff, onAccent: 0x0b1a31, reflection: 0x597fb3)
        case .indigo:
            ThemeColors(surface: 0x1c1b30, well: 0x302e4d, divider: 0x474464, secondary: 0xcfcae9,
                        muted: 0xadaac9, accent: 0xc8bdff, onAccent: 0x211c3d, reflection: 0x8979b9)
        }
    }
}

struct CalendarPalette {
    let theme: CalendarTheme
    var highContrast = false
    var transparency = 0.0
    var dark: Bool { theme.isDark }
    private var values: ThemeColors { theme.colors }

    var ink: Color { highContrast ? .primary : Color(rgb: dark ? 0xf7f7fb : 0x17282b) }
    var secondary: Color { highContrast ? ink : Color(rgb: values.secondary) }
    var weekday: Color { secondary }
    var outside: Color { highContrast ? ink.opacity(0.88) : Color(rgb: values.muted) }
    var accent: Color { Color(rgb: values.accent) }
    // Native buttons and switches need contrast with their white labels and thumbs.
    var controlTint: Color {
        switch theme {
        case .light: accent
        case .blackGlass, .smokeGray: Color(rgb: 0x63636e)
        case .midnight: Color(rgb: 0x365f95)
        case .indigo: Color(rgb: 0x655a9c)
        }
    }
    var onAccent: Color { Color(rgb: values.onAccent) }
    var surface: Color { Color(rgb: values.surface) }
    var reflection: Color { Color(rgb: values.reflection) }
    var well: Color { Color(rgb: values.well) }

    // Use amber for today and a cooler red for holidays, including on warm backgrounds.
    var todayFill: Color { Color(rgb: dark ? 0xefaf62 : 0xffbb68) }
    static let onTodayFill = Color(rgb: 0x291e10)
    var current: Color { dark ? todayFill : Color(rgb: highContrast ? 0x743200 : 0x974b08) }
    var currentHeading: Color { dark && !highContrast ? Color(rgb: 0xffc37b) : current }
    var currentMark: Color { highContrast ? current : todayFill }
    var holiday: Color {
        if highContrast { return Color(rgb: dark ? 0xffb2bd : 0x9c0021) }
        if theme == .smokeGray { return Color(rgb: 0xff99a5) }
        return Color(rgb: dark ? 0xff7181 : 0xcf1235)
    }
    var accentFill: Color { highContrast ? ink.opacity(0.13) : well }
    var control: Color { highContrast ? ink.opacity(0.14) : well }
    var hover: Color { accent.opacity(highContrast ? 0.19 : 0.12) }
    var shade: Color { ink.opacity(dark ? 0.05 : 0.035) }
    var line: Color { highContrast ? ink.opacity(0.5) : Color(rgb: values.divider) }

    func dayFill(current: Bool, selected: Bool) -> Color {
        if selected { return current ? todayFill : accent }
        return current ? todayFill.opacity(highContrast ? 0.24 : 0.16) : .clear
    }

    func dayInk(current: Bool, selected: Bool, outside: Bool = false, holiday: Bool = false) -> Color {
        if selected {
            if !current { return onAccent }
            return holiday ? Color(rgb: highContrast ? 0x590019 : 0x820f2b) : Self.onTodayFill
        }
        if holiday { return self.holiday.opacity(outside ? 0.80 : 1) }
        if current { return ink }
        return outside ? self.outside : ink
    }
}

extension EnvironmentValues {
    @Entry var calendarPalette = CalendarPalette(theme: .light)
}
