import SwiftUI

struct CalendarTile: ViewModifier {
    let selected: Bool
    let current: Bool
    let hovered: Bool
    var day = false
    var muted = false
    var weekdayHoliday = false

    @Environment(\.calendarPalette) private var colors

    private var ink: Color {
        if day { return colors.dayInk(current: current, selected: selected, outside: muted, holiday: weekdayHoliday) }
        if current { return colors.current }
        if selected { return colors.accent }
        return muted ? colors.outside : colors.ink
    }

    func body(content: Content) -> some View {
        content
            .foregroundStyle(ink, current || selected || muted || weekdayHoliday ? ink : colors.secondary)
            .background {
                if day && (selected || current) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(colors.dayFill(current: current, selected: selected))
                        .frame(maxWidth: 39)
                } else if hovered && !selected {
                    RoundedRectangle(cornerRadius: day ? 10 : 7, style: .continuous).fill(colors.hover)
                }
            }
            .overlay(alignment: .bottom) {
                if selected && !day {
                    Capsule().fill(current ? colors.currentMark : colors.accent)
                        .frame(width: 20, height: colors.highContrast ? 3 : 2.5)
                        .offset(y: -1)
                }
            }
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
