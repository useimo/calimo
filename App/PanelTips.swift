import SwiftUI

/// One non-interactive overlay for the whole panel, including controls inside scroll views.
@MainActor @Observable final class PanelTips {
    struct Tip {
        let text: String
        let point: CGPoint
    }

    private(set) var visible: Tip?
    @ObservationIgnored private var targets: [TipTarget] = []
    @ObservationIgnored private var active: TipTarget?
    @ObservationIgnored private var pending: Task<Void, Never>?

    fileprivate func update(_ targets: [TipTarget]) {
        self.targets = targets
        if let active, !targets.contains(active) { dismiss() }
    }

    func mouseMoved(to point: CGPoint) {
        let target = targets.first { $0.frame.contains(point) }
        guard target != active else { return }
        dismiss()
        guard let target else { return }
        active = target
        pending = Task { [weak self] in
            do { try await Task.sleep(for: target.delay) } catch { return }
            guard self?.active == target else { return }
            self?.visible = Tip(text: target.text, point: point)
        }
    }

    func reset() {
        dismiss()
        targets.removeAll()
    }

    func dismiss() {
        guard active != nil else { return }
        pending?.cancel()
        pending = nil
        active = nil
        visible = nil
    }
}

private struct TipTarget: Equatable {
    let text: String
    let frame: CGRect
    let delay: Duration

    init(text: String, geometry: GeometryProxy, delay: Duration) {
        self.text = text
        self.delay = delay
        let bounds = geometry.frame(in: .named("CalimoPanel"))
        if let viewport = geometry.bounds(of: .scrollView) {
            frame = bounds.intersection(viewport.offsetBy(dx: bounds.minX, dy: bounds.minY))
        } else {
            frame = bounds
        }
    }
}

private struct TipTargets: PreferenceKey {
    static let defaultValue: [TipTarget] = []
    static func reduce(value: inout [TipTarget], nextValue: () -> [TipTarget]) {
        value.append(contentsOf: nextValue())
    }
}

private struct ActionPointer: ViewModifier {
    @Environment(\.isEnabled) private var enabled
    let style: PointerStyle

    func body(content: Content) -> some View {
        content.pointerStyle(enabled ? style : nil)
    }
}

extension View {
    func actionPointer(_ style: PointerStyle = .link) -> some View {
        modifier(ActionPointer(style: style))
    }

    func panelHelp(_ text: String, delay: Duration = .milliseconds(260), pointer: PointerStyle = .link) -> some View {
        actionPointer(pointer)
            .accessibilityHint(Text(text))
            .background {
                GeometryReader { proxy in
                    let target = TipTarget(text: text, geometry: proxy, delay: delay)
                    Color.clear.preference(key: TipTargets.self, value: target.frame.isEmpty ? [] : [target])
                }.allowsHitTesting(false)
            }
    }

    func panelTooltips(_ tips: PanelTips) -> some View {
        coordinateSpace(name: "CalimoPanel")
            .onPreferenceChange(TipTargets.self) { tips.update($0) }
            .overlay {
                if let tip = tips.visible {
                    TipLayout(point: tip.point) {
                        Text(tip.text)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white)
                            .lineLimit(5)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Color(white: 0.12), in: .rect(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.25)))
                            .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
    }
}

private struct TipLayout: Layout {
    let point: CGPoint

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let label = subviews.first else { return }
        let inset = bounds.insetBy(dx: 10, dy: 10)
        let size = label.sizeThatFits(ProposedViewSize(width: min(260, inset.width), height: inset.height))
        let x = min(inset.maxX - size.width, max(inset.minX, bounds.minX + point.x - size.width / 2))
        let y = bounds.minY + point.y
        let top = y + 19 + size.height <= inset.maxY ? y + 19 : y - 14 - size.height
        label.place(at: CGPoint(x: x, y: max(inset.minY, top)), proposal: ProposedViewSize(size))
    }
}
