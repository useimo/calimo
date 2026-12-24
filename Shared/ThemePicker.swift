import SwiftUI

/// Appearance and palette are independent so switching to light never forgets the night colors.
struct ThemePicker: View {
    @Binding var appearance: Appearance
    @Binding var darkTheme: CalendarTheme
    @Environment(\.calendarPalette) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        #if os(iOS)
        Picker("Appearance", selection: $appearance) {
            Text("System").tag(Appearance.system)
            Text("Light").tag(Appearance.light)
            Text("Dark").tag(Appearance.dark)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .accessibilityLabel("Appearance")
        #endif

        if appearance != .light {
            VStack(alignment: .leading, spacing: 9) {
                Text("Dark theme").font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10),
                                         count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 10) {
                    ForEach(CalendarTheme.darkChoices) { theme in
                        option(theme)
                    }
                }
                if appearance == .system {
                    Text("Uses Light in light mode and your chosen theme in dark mode.")
                        .font(.caption).foregroundStyle(colors.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func option(_ theme: CalendarTheme) -> some View {
        let selected = theme == darkTheme
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        let preview = CalendarPalette(theme: theme, transparency: Appearance.defaultTransparency)
        return Button {
            darkTheme = theme
        } label: {
            HStack(spacing: 4) {
                Text(LocalizedStringKey(theme.rawValue))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1).minimumScaleFactor(0.78)
                Spacer(minLength: 1)
                if selected { Image(systemName: "checkmark.circle.fill").font(.callout.bold()) }
            }
            .foregroundStyle(preview.ink)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background { ThemeBackdrop(colors: preview) }
            .padding(.top, 33)
            .background(alignment: .top) { MoonriseSky(theme: theme, lunarDay: 15).frame(height: 34) }
            .clipShape(shape)
            .overlay(shape.strokeBorder(selected ? colors.accent : colors.line, lineWidth: selected ? 2 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(LocalizedStringKey(theme.rawValue)))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
