import SwiftUI

extension CalendarPalette {
    /// Keep small type legible even with the slider at maximum transparency.
    var glassOpacity: Double { 1 - transparency * (dark ? 0.52 : 0.42) }
    var card: Color { well.opacity(1 - transparency * 0.46) }
    var glassEdge: LinearGradient {
        LinearGradient(colors: [
            .white.opacity(dark ? 0.38 : 0.9), line.opacity(0.55),
            .white.opacity(dark ? 0.08 : 0.55), line.opacity(0.75)
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Soft reflections on a stable backing. The Mac additionally blends the blurred desktop.
struct ThemeBackdrop: View {
    let colors: CalendarPalette
    var desktop = false

    var body: some View {
        let amount = colors.transparency
        let glass = colors.theme == .blackGlass
        colors.surface.opacity(desktop ? colors.glassOpacity : 1)
            .overlay {
                if amount > 0 {
                    LinearGradient(stops: [
                        .init(color: .white.opacity(glass ? 0.14 : 0.05), location: 0),
                        .init(color: .clear, location: 0.34),
                        .init(color: colors.dark ? .black.opacity(glass ? 0.35 : 0.10) : .clear, location: 0.56),
                        .init(color: colors.reflection.opacity(glass ? 0.10 : 0.06), location: 1)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .opacity(amount)
                    EllipticalGradient(colors: [colors.reflection, .clear], center: .topTrailing,
                                       endRadiusFraction: 0.65)
                        .opacity(amount * (glass ? 0.48 : 0.18))
                }
            }
    }
}
