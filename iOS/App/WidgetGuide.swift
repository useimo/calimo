import SwiftUI
import WidgetKit

struct WidgetGuide: View {
    let revision: Int
    @Environment(\.calendarPalette) private var colors
    @Environment(\.accessibilityReduceTransparency) private var reduce
    @State private var day: WidgetDay?

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text("Touch and hold the Home Screen. Tap Edit, then Add Widget. Search for Calimo and choose a size.")
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let day {
                    preview(day, .systemSmall, width: 164, height: 164)
                    preview(day, .systemMedium, width: 350, height: 164)
                    preview(day, .systemLarge, width: 350, height: 350)
                    Text("On the Lock Screen, touch and hold, tap Customize, then tap the widget area below the time.")
                    preview(day, .accessoryRectangular, width: 180, height: 84)
                }
            }
            .padding(20).frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity)
        .calendarSurface()
        .navigationTitle("Widgets").navigationBarTitleDisplayMode(.inline)
        .task(id: revision) {
            let calendar = Calendar.civic()
            let now = Date()
            let agenda = await EventReader.shared.agenda(from: now, days: 1 + WidgetDay.previewDays, calendar: calendar)
            guard !Task.isCancelled else { return }
            day = WidgetDay(date: now, agenda: agenda, calendar: calendar)
        }
    }

    private func preview(_ day: WidgetDay, _ family: WidgetFamily, width: CGFloat, height: CGFloat) -> some View {
        let accessory = family == .accessoryRectangular
        let shape = RoundedRectangle(cornerRadius: accessory ? 16 : 24)
        let level = Appearance.transparency(nil, reduceTransparency: reduce, increasedContrast: colors.highContrast)
        let palette = CalendarPalette(theme: colors.theme, highContrast: colors.highContrast, transparency: level)
        return WidgetCard(day: day, family: family)
            .environment(\.calendarPalette, palette)
            .foregroundStyle(colors.ink)
            .padding(accessory ? 8 : 0)
            .frame(maxWidth: width)
            .frame(height: height)
            .background {
                if accessory { shape.fill(palette.card) }
                else { CalendarWidgetBackground(colors: palette) }
            }
            .containerShape(shape)
            .clipShape(shape)
            .allowsHitTesting(false)
    }
}
