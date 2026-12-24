import SwiftUI
import WidgetKit

/// The app preview and the extension render the same content.
struct WidgetCard: View {
    let day: WidgetDay
    let family: WidgetFamily
    var showsArtwork = true
    @Environment(\.calendarPalette) private var colors

    var body: some View {
        let lunar = LunarCalendar().day(on: day.date, in: .civic())
        if family == .accessoryRectangular {
            VStack(alignment: .leading, spacing: 1) {
                MenuDateLabel(date: day.date).font(.headline)
                LunarLabel(lunar: lunar).font(.caption.weight(.medium))
                compactEvent
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            GeometryReader { area in
                VStack(spacing: 0) {
                    header(lunar, size: area.size)
                    if family == .systemSmall {
                        smallAgenda(height: area.size.height)
                    } else {
                        calendarAgenda(height: area.size.height)
                    }
                }
                .frame(width: area.size.width, height: area.size.height, alignment: .top)
            }
        }
    }

    private func header(_ lunar: LunarDay, size: CGSize) -> some View {
        let small = family == .systemSmall
        let large = family == .systemLarge
        // Reserve space for six lunar weeks and the agenda on the shortest large widgets.
        let height = large ? min(size.height * 0.237, max(54, size.height - 238))
                           : size.height * (small ? 0.36 : 0.33)
        let dateSize: CGFloat = small ? 15 : large ? 23 : 19
        let lunarSize: CGFloat = small ? 11 : large ? 14 : 12
        let stackFestival = small && lunar.festival != nil
        return VStack(alignment: .leading, spacing: stackFestival ? 1 : 2) {
            MenuDateLabel(date: day.date)
                .font(.system(size: dateSize, weight: .semibold, design: .rounded)).tracking(-0.4)
            HStack(spacing: 4) {
                Image(systemName: "moon.stars")
                Text("Lunar \(lunar.short)").layoutPriority(1)
                if !small, let festival = lunar.festival {
                    Text(festival).foregroundStyle(colors.holiday)
                }
            }
            .font(.system(size: lunarSize, weight: .semibold))
            if small, let festival = lunar.festival {
                Text(festival).font(.system(size: 10, weight: .semibold)).foregroundStyle(colors.holiday)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.72)
        .foregroundStyle(colors.ink)
        .frame(width: size.width * (small ? 0.57 : 0.52), alignment: .leading)
        .padding(.leading, small ? 12 : 17)
        .offset(y: stackFestival ? 0 : large && height > 65 ? -4 : -2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: height)
        .background {
            if showsArtwork && !colors.highContrast {
                MoonriseSky(theme: colors.theme, lunarDay: lunar.day)
                    .overlay {
                        // On the small widget, the date reaches the brighter part of the sky.
                        if small {
                            let mist = colors.dark ? colors.surface : Color(rgb: 0xedf5e8)
                            LinearGradient(stops: [
                                .init(color: mist.opacity(0.2), location: 0),
                                .init(color: mist.opacity(0.42), location: 0.56),
                                .init(color: mist.opacity(0), location: 0.675)
                            ], startPoint: .leading, endPoint: .trailing)
                        }
                    }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func smallAgenda(height: CGFloat) -> some View {
        let tight = height < 156
        return VStack(alignment: .leading, spacing: 0) {
            nextDates
            Spacer(minLength: 3)
            if let first = day.events.first {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Circle().fill(Color(first.color)).frame(width: 6, height: 6)
                        eventTime(first)
                        Spacer(minLength: 0)
                        overflow(after: 1)
                    }
                    Text(first.title).lineLimit(height >= 185 ? 2 : 1)
                        .font(.system(size: 14, weight: .semibold))
                }.privacySensitive()
            } else {
                emptyLabel.font(.system(size: 14, weight: .medium)).lineLimit(2)
            }
        }
        .minimumScaleFactor(0.78)
        .padding(.horizontal, tight ? 12 : 14)
        .padding(.top, tight ? 4 : 8)
        .padding(.bottom, tight ? 9 : 13)
    }

    private func calendarAgenda(height: CGFloat) -> some View {
        let large = family == .systemLarge
        let tight = height < (large ? 340 : 160)
        return VStack(spacing: large && !tight ? 8 : 4) {
            if large { DualMonth(selection: day.date, today: day.date) }
            else { CurrentWeek(today: day.date) }
            colors.line.frame(height: 0.6)
            eventRows(limit: large || tight ? 2 : 3)
                .frame(maxHeight: large ? (tight ? 40 : 48) : .infinity)
        }
        .padding(.horizontal, 16)
        .padding(.top, large && !tight ? 10 : 6)
        .padding(.bottom, tight ? 9 : large ? 13 : 11)
    }

    private var nextDates: some View {
        let calendar = Calendar.civic()
        return HStack(spacing: 4) {
            ForEach(day.nextDays) { preview in
                if let url = calendar.dateLink(for: preview.date, scheme: URLScheme.current) {
                    let weekend = calendar.isDateInWeekend(preview.date)
                    Link(destination: url) {
                        VStack(spacing: 0) {
                            Text(preview.date, format: .dateTime.weekday(.short))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(weekend ? colors.accent : colors.weekday)
                            Text(preview.date, format: .dateTime.day())
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(colors.ink)
                            HStack(spacing: 2) {
                                ForEach(preview.dots.indices, id: \.self) { index in
                                    Circle().fill(Color(preview.dots[index])).frame(width: 3, height: 3)
                                }
                            }
                            .frame(height: 3).privacySensitive()
                        }
                        .lineLimit(1).padding(.vertical, 3)
                        .frame(maxWidth: .infinity)
                        .background(weekend ? colors.accentFill : colors.control, in: .rect(cornerRadius: 9))
                        .contentShape(Rectangle())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(preview.date, format: .dateTime.weekday(.wide).month(.wide).day()))
                    }
                }
            }
        }
    }

    private var compactEvent: some View {
        Group {
            if let first = day.events.first {
                HStack(spacing: 4) {
                    eventTime(first).layoutPriority(1)
                    Text(first.title)
                }.privacySensitive()
            } else {
                emptyLabel
            }
        }
        .font(.caption).lineLimit(1).minimumScaleFactor(0.75)
    }

    @ViewBuilder private func eventRows(limit: Int) -> some View {
        if day.events.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: day.hasAccess ? "calendar" : "calendar.badge.plus")
                    .foregroundStyle(colors.current)
                emptyLabel.font(.subheadline.weight(.medium))
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: family == .systemMedium ? 2 : 3) {
                ForEach(day.events.prefix(limit)) { item in
                    HStack(spacing: 8) {
                        Capsule().fill(Color(item.color)).frame(width: 3, height: 15)
                        eventTime(item).frame(width: 66, alignment: .leading)
                        Text(item.title).font(.system(size: family == .systemMedium ? 14 : 15, weight: .semibold))
                        Spacer(minLength: 0)
                        if item.id == day.events.prefix(limit).last?.id { overflow(after: limit) }
                    }
                    .lineLimit(1)
                    .frame(maxHeight: 26)
                    .accessibilityElement(children: .combine)
                }
            }
            .privacySensitive()
        }
    }

    @ViewBuilder private func eventTime(_ item: Entry) -> some View {
        Group {
            if item.allDay {
                Text("All day")
            } else if item.start <= day.date && day.date < item.end {
                Text("Now").foregroundStyle(colors.current)
            } else {
                Text(item.start, style: .time)
            }
        }
        .font(.system(size: 13, weight: .medium).monospacedDigit())
        .foregroundStyle(colors.secondary)
        .lineLimit(1).minimumScaleFactor(0.75)
    }

    @ViewBuilder private func overflow(after count: Int) -> some View {
        if day.total > count {
            Text("+\(day.total - count)").font(.system(size: 12, weight: .semibold))
                .foregroundStyle(colors.secondary)
                .accessibilityLabel(Text("\(day.total - count) more events"))
        }
    }

    private var emptyLabel: some View {
        Group {
            if day.hasAccess { Text("No events today") }
            else { Text("Open Calimo to show events") }
        }
        .foregroundStyle(colors.secondary)
    }
}
