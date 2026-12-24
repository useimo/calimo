import SwiftUI

/// Draw once behind the strip and the visible rows so scrolling never breaks a band.
struct WeekdayBands: View {
    let columns: IndexSet
    @Environment(\.calendarPalette) private var colors

    var body: some View {
        GeometryReader { area in
            let width = area.size.width / 7
            ForEach(Array(columns.rangeView), id: \.self) { range in
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(colors.accentFill)
                    .frame(width: width * CGFloat(range.count), height: area.size.height)
                    .offset(x: width * CGFloat(range.lowerBound))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
