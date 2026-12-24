import SwiftUI

struct CalendarCard: View {
    let radius: CGFloat
    @Environment(\.calendarPalette) private var colors

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        shape.fill(colors.card.opacity(0.72))
            .overlay { shape.strokeBorder(colors.line) }
    }
}

private struct CalendarSurface: ViewModifier {
    @Environment(\.calendarPalette) private var colors

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background { ThemeBackdrop(colors: colors).ignoresSafeArea() }
            .foregroundStyle(colors.ink, colors.secondary)
            .tint(colors.accent)
    }
}

extension View {
    func calendarSurface() -> some View {
        modifier(CalendarSurface())
    }
}
