import SwiftUI

private struct DesktopMaterial: NSViewRepresentable {
    let radius: CGFloat

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .menu
        view.blendingMode = .behindWindow
        view.state = .active
        // Blend the desktop independently of the tint, border and calendar text.
        view.alphaValue = 0.38
        let side = radius * 2 + 1
        let mask = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        mask.resizingMode = .stretch
        view.maskImage = mask
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

struct Surface<Content: View>: View {
    let theme: Appearance
    let darkTheme: CalendarTheme
    let transparency: Double?
    @ViewBuilder var content: () -> Content
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduce
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let level = Appearance.transparency(transparency, reduceTransparency: reduce, increasedContrast: contrast == .increased)
        let glass = level > 0
        let resolved = theme.resolved(systemDark: scheme == .dark, darkTheme: darkTheme)
        let palette = CalendarPalette(theme: resolved, highContrast: contrast == .increased, transparency: level)
        let radius: CGFloat = 21
        let shape = RoundedRectangle(cornerRadius: radius, style: .circular)
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .clipShape(shape)
            .background {
                if glass { DesktopMaterial(radius: radius) }
                ThemeBackdrop(colors: palette, desktop: true).clipShape(shape)
            }
            .overlay {
                shape.strokeBorder(glass ? AnyShapeStyle(palette.glassEdge) : AnyShapeStyle(palette.line),
                                   lineWidth: glass ? 1.5 : 1)
                    .allowsHitTesting(false)
            }
            .environment(\.colorScheme, palette.dark ? .dark : .light)
            .environment(\.calendarPalette, palette)
            .tint(palette.accent)
    }
}

struct Card: ViewModifier {
    var agenda = false
    @Environment(\.calendarPalette) private var colors
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        content.background {
            shape.fill(agenda ? colors.card.opacity(0.68) : colors.card)
                .overlay(shape.strokeBorder(colors.line))
        }
    }
}

struct ToolStrip<Content: View>: View {
    @Environment(\.calendarPalette) private var colors
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(spacing: 1) { content() }
            .padding(PanelLayout.stripInset)
            .background(colors.control, in: Capsule(style: .circular))
            .overlay {
                Capsule(style: .circular).strokeBorder(colors.line)
                    .allowsHitTesting(false)
            }
    }
}

private func hint(_ title: String, _ shortcut: String?) -> String {
    tr(title) + (shortcut.map { "  (\($0))" } ?? "")
}

struct PillTabs<Value: Hashable>: View {
    struct Option {
        let value: Value
        let title: String
        let symbol: String
        let help: String

        init(_ value: Value, _ title: String, _ symbol: String, help: String? = nil) {
            self.value = value
            self.title = title
            self.symbol = symbol
            self.help = help ?? title
        }
    }

    @Binding var selection: Value
    let options: [Option]
    @Environment(\.calendarPalette) private var colors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered: Value?
    @Namespace private var highlight

    var body: some View {
        ToolStrip {
            ForEach(options, id: \.value) { option in
                let active = selection == option.value
                Button {
                    selection = option.value
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: option.symbol)
                            .foregroundStyle(active ? colors.onAccent : colors.accent)
                        Text(tr(option.title))
                            .foregroundStyle(active ? colors.onAccent : colors.ink.opacity(hovered == option.value ? 1 : 0.8))
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                    .font(.system(size: 11.5, weight: .semibold))
                    .padding(.horizontal, 10)
                    .frame(height: PanelLayout.controlHeight)
                    .background {
                        if active {
                            Capsule().fill(colors.accent)
                                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                                .matchedGeometryEffect(id: "selection", in: highlight)
                        } else if hovered == option.value {
                            Capsule().fill(colors.hover)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    if inside { hovered = option.value }
                    else if hovered == option.value { hovered = nil }
                }
                .panelHelp(tr(option.help))
                .accessibilityLabel(tr(option.title))
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: selection)
        .accessibilityElement(children: .contain)
    }
}

struct IconButton: View {
    let name: String
    let symbol: String
    let selected: Bool
    let shortcut: String?
    let action: () -> Void
    @State private var hover = false

    init(_ name: String, _ symbol: String, selected: Bool = false, shortcut: String? = nil, action: @escaping () -> Void) {
        self.name = name
        self.symbol = symbol
        self.selected = selected
        self.shortcut = shortcut
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .frame(width: PanelLayout.controlHeight, height: PanelLayout.controlHeight)
                .background(Capsule().fill(.primary.opacity(hover ? 0.10 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .panelHelp(hint(name, shortcut))
        .accessibilityLabel(tr(name))
    }
}

struct ActionButton: View {
    let name: String
    let symbol: String
    let role: ButtonRole?
    let shortcut: String?
    let action: () -> Void

    init(_ name: String, _ symbol: String, role: ButtonRole? = nil, shortcut: String? = nil, action: @escaping () -> Void) {
        self.name = name
        self.symbol = symbol
        self.role = role
        self.shortcut = shortcut
        self.action = action
    }

    var body: some View {
        Button(role: role, action: action) {
            Label(tr(name), systemImage: symbol).labelStyle(.titleAndIcon)
        }
        .panelHelp(hint(name, shortcut))
    }
}

struct PageHeader: View {
    @Environment(Planner.self) var planner
    var title: String
    var body: some View {
        HStack {
            IconButton("Back", "chevron.left", shortcut: "Esc") { planner.back() }
            Text(tr(title)).font(.title3.bold())
            Spacer()
            if planner.loading || planner.isSaving { ProgressView().controlSize(.small) }
        }
    }
}
