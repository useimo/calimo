import Foundation

/// Keep the header and action buttons in reach even on shorter screens.
struct PanelLayout {
    static let inset: CGFloat = 12
    static let spacing: CGFloat = 6
    static let controlHeight: CGFloat = 26
    static let stripInset: CGFloat = 3
    private static let stripHeight = controlHeight + 2 * stripInset
    static let headerHeight: CGFloat = 28
    static let handleHeight: CGFloat = 8
    static let weekdayHeight: CGFloat = 24
    static let rowSpacing: CGFloat = 2
    static let chooserBottomInset: CGFloat = 5

    static func chooserHeight(_ screen: Screen) -> CGFloat {
        let rows: CGFloat = screen == .years ? 3 : 6
        let rowHeight: CGFloat = screen == .years ? 43 : 27
        return 16 + rows * rowHeight + (rows - 1) * 3 + (screen == .months ? 30 : 0)
    }

    static func rowHeight(_ settings: Preferences) -> CGFloat {
        (settings.lunar ? 41 : 33) + (settings.largerText ? 4 : 0)
    }

    let width: CGFloat
    let height: CGFloat
    let gridLimit: CGFloat?
    let bannerHeight: CGFloat

    @MainActor init(_ planner: Planner, available: CGSize) {
        let settings = planner.settings
        let monthly = planner.choosingDate || (planner.screen == .calendar && !planner.weekMode)
        let normalWidth: CGFloat = settings.largerText ? 390 : 352
        let statusHeight: CGFloat = (planner.notice == nil ? 0 : 45) + (planner.pending == nil ? 0 : 52)
        guard monthly else {
            let size: CGSize
            switch planner.screen {
            case .calendar: size = CGSize(width: 580, height: 620)
            case .timer: size = CGSize(width: normalWidth, height: settings.countdown == nil ? 288 : 356)
            default: size = CGSize(width: 400, height: 560)
            }
            width = min(available.width, size.width)
            height = min(available.height, size.height + statusHeight)
            gridLimit = nil
            bannerHeight = 0
            return
        }
        width = min(available.width, normalWidth)
        let row = Self.rowHeight(settings)
        let grid = Self.weekdayHeight + row * CGFloat(planner.visibleWeeks)
        let extras: CGFloat = (settings.zones.isEmpty ? 0 : 48) + (planner.showOffset ? 22 : 0)
        var fixed = 2 * Self.inset + Self.headerHeight + statusHeight + (planner.choosingDate
            ? Self.chooserHeight(planner.screen) + Self.chooserBottomInset + 2 * Self.spacing
            : Self.stripHeight + Self.handleHeight + 3 * Self.spacing + extras)
        let agenda: CGFloat = !planner.choosingDate && settings.days > 0 ? 214 + Self.spacing : 0
        // Prioritize the grid and the agenda on short screens. Compact mode stays compact.
        let room = available.height - fixed - Self.weekdayHeight - 4 * row - 116
        bannerHeight = agenda > 0 && room >= 76 ? min(104, room) : 0
        if bannerHeight > 0 { fixed += bannerHeight - Self.inset + Self.spacing }
        height = min(available.height, fixed + grid + agenda)
        let space = height - fixed - (agenda > 0 ? 116 : 0)
        let visibleRows = max(1, Int((space - Self.weekdayHeight) / row))
        gridLimit = visibleRows < planner.visibleWeeks ? CGFloat(visibleRows) * row - Self.rowSpacing : nil
    }

    func frame(below anchor: NSRect, in bounds: NSRect, upperRight: Bool) -> NSRect {
        let x = upperRight ? bounds.maxX - width : max(bounds.minX, min(anchor.midX - width / 2, bounds.maxX - width))
        return NSRect(x: x.rounded(), y: bounds.maxY - height, width: width, height: height)
    }
}
