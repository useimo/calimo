import AppKit
import EventKit
import SwiftUI
import UserNotifications

/// Handle pointer presses without starting NSStatusBarButton's highlighted tracking.
/// The underlying button still draws the system menu title and handles accessibility.
private final class StatusItemTarget: NSView {
    var onClick: ((NSEvent) -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func rightMouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?(event) }
    }
    override func rightMouseUp(with event: NSEvent) { mouseUp(with: event) }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }
}

final class CalendarPanel: NSPanel {
    let tips = PanelTips()
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func mouseExited(with event: NSEvent) {
        tips.dismiss()
        super.mouseExited(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .mouseMoved:
            let location = event.locationInWindow
            tips.mouseMoved(to: CGPoint(x: location.x, y: frame.height - location.y))
        case .leftMouseDown, .rightMouseDown, .keyDown, .scrollWheel: tips.dismiss()
        default: break
        }
        super.sendEvent(event)
    }
}

@main @MainActor final class MenuApp: NSObject, NSApplicationDelegate, NSWindowDelegate, UNUserNotificationCenterDelegate {
    private var status: NSStatusItem!
    private let panel = CalendarPanel(contentRect: .zero,
                                      styleMask: [.borderless, .fullSizeContentView], backing: .buffered, defer: false)
    private let p = Planner(demo: CommandLine.arguments.contains("--demo"))
    private let keys = Keyboard()
    private let hotKey = GlobalShortcut()
    private var keyMonitor: Any?
    private var timer: Timer?
    private var idleJob: Task<Void, Never>?
    private var panelLoaded = false
    private var lastClock = ""
    private let clock = DateFormatter()
    private var lastDateIcon: (text: String, style: MenuDateStyle)?
    private var startingLink: URL?

    private static func roundedMenuFont(_ weight: NSFont.Weight) -> NSFont {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 14, weight: weight)
        guard let descriptor = font.fontDescriptor.withDesign(.rounded) else { return font }
        return NSFont(descriptor: descriptor, size: font.pointSize) ?? font
    }
    private let menuFont = MenuApp.roundedMenuFont(.medium)
    private let dayFont = MenuApp.roundedMenuFont(.bold)

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        if let i = CommandLine.arguments.firstIndex(of: "--render"), i + 1 < CommandLine.arguments.count {
            Render.samples(at: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
            return
        }
        let delegate = MenuApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        installEditMenu()
        panel.delegate = self
        panel.title = "Calimo"
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.acceptsMouseMovedEvents = true
        p.resize = { [weak self] in self?.position() }
        p.hide = { [weak self] in self?.hide() }
        p.openDate = { [weak self] date in if let self { showInCalendar(date, planner: self.p) } }
        p.meetingChanged = { [weak self] in self?.updateStatus() }
        p.settingsChanged = { [weak self] old in self?.apply(old) }
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.autosaveName = "CalimoStatusItem"
        if let button = status.button {
            button.font = menuFont
            button.imageScaling = .scaleNone
            button.target = self
            button.action = #selector(toggle)
            button.showsBorderOnlyWhileMouseInside = false
            let target = StatusItemTarget(frame: button.bounds)
            target.autoresizingMask = [.width, .height]
            target.onClick = { [weak self] event in self?.clicked(event) }
            button.addSubview(target)
        }
        apply(nil)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .scrollWheel, .swipe]) { [weak self] event in
            guard let self, self.panel.isKeyWindow, event.window === self.panel, self.panel.attachedSheet == nil else { return event }
            if event.type == .keyDown { return self.keys.handle(event, with: self.p) ? nil : event }
            guard self.p.screen == .calendar else { return event }
            if event.type == .swipe || (event.phase == .began && abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)) {
                let dx = event.type == .swipe ? event.deltaX : event.scrollingDeltaX
                if dx != 0 { self.p.move(self.p.weekMode ? .weekOfYear : .month, dx < 0 ? 1 : -1); return nil }
            }
            return event
        }
        if !p.demo {
            let center = NotificationCenter.default
            for signal in [Notification.Name.EKEventStoreChanged, .NSSystemTimeZoneDidChange, .NSCalendarDayChanged,
                           NSLocale.currentLocaleDidChangeNotification, NSApplication.didChangeScreenParametersNotification] {
                center.addObserver(self, selector: #selector(changed), name: signal, object: nil)
            }
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(changed),
                                                              name: NSWorkspace.didWakeNotification, object: nil)
            UNUserNotificationCenter.current().delegate = self
            if !p.settings.anniversaries.isEmpty { p.scheduleAlerts() }
            p.suspendAgenda()
            p.updates.checkIfDue()
            scheduleClock()
        } else {
            #if DEBUG
            if CommandLine.arguments.contains("--self-test") {
                runPanelChecks()
                NSApp.terminate(nil)
                return
            }
            #endif
            show()
        }
        if let startingLink { openLink(startingLink) }
    }

    #if DEBUG
    private func runPanelChecks() {
        precondition(p.demo && !panel.isVisible && !panelLoaded)
        func key(_ letter: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                         timestamp: 0, windowNumber: panel.windowNumber, context: nil,
                                         characters: letter, charactersIgnoringModifiers: letter,
                                         isARepeat: false, keyCode: code)!
            precondition(keys.handle(event, with: p))
        }
        func layout() {
            position()
            panel.contentView?.layoutSubtreeIfNeeded()
            precondition(panel.frame.size.width > 0 && panel.frame.size.height > 0)
        }
        for appearance in Appearance.allCases {
            p.settings.theme = appearance
            layout()
            precondition((panel.appearance == nil) == (appearance == .system))
        }
        let menuDate = p.settings.menuDate(on: p.now, calendar: p.calendar)
        guard let button = status.button, let dayRange = menuDate.dayRange,
              let target = button.subviews.first(where: { $0 is StatusItemTarget }) else {
            preconditionFailure("The menu bar should show a clickable text date")
        }
        precondition(button.image == nil && button.toolTip == nil && !button.showsBorderOnlyWhileMouseInside)
        precondition(target.frame == button.bounds)
        precondition(button.hitTest(NSPoint(x: button.frame.midX, y: button.frame.midY)) === target)
        func pressStatusItem(releaseInside: Bool) {
            let center = NSPoint(x: target.bounds.midX, y: target.bounds.midY)
            func event(_ type: NSEvent.EventType, at point: NSPoint) -> NSEvent {
                NSEvent.mouseEvent(with: type, location: target.convert(point, to: nil),
                                   modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                   windowNumber: button.window!.windowNumber, context: nil, eventNumber: 1,
                                   clickCount: 1, pressure: 0)!
            }
            target.mouseDown(with: event(.leftMouseDown, at: center))
            precondition(!button.isHighlighted)
            target.mouseUp(with: event(.leftMouseUp, at: releaseInside ? center : NSPoint(x: -1, y: -1)))
            precondition(!button.isHighlighted)
        }
        pressStatusItem(releaseInside: false)
        precondition(!panel.isVisible)
        pressStatusItem(releaseInside: true)
        precondition(panel.isVisible)
        pressStatusItem(releaseInside: true)
        precondition(!panel.isVisible)
        precondition(panelLoaded)
        p.create()
        releaseIdleCalendar()
        precondition(panelLoaded && p.draft != nil)
        p.back()
        releaseIdleCalendar()
        precondition(!panelLoaded)
        pressStatusItem(releaseInside: true)
        precondition(panel.isVisible && panelLoaded)
        pressStatusItem(releaseInside: true)
        precondition(button.title == menuDate.text + " ◴ 10m")
        precondition(button.accessibilityLabel() == button.title)
        let title = button.attributedTitle
        precondition(title.attribute(.font, at: dayRange.location, effectiveRange: nil) as? NSFont == dayFont)
        precondition(title.attribute(.font, at: 0, effectiveRange: nil) as? NSFont == menuFont)
        title.enumerateAttribute(.backgroundColor, in: NSRange(location: 0, length: title.length)) { value, _, _ in
            precondition(value == nil)
        }
        p.settings.nextMeeting = false
        precondition(status.button?.title == menuDate.text)
        p.settings.showMonth = false
        precondition(status.button?.title == p.settings.menuDate(on: p.now, calendar: p.calendar).text)
        p.settings.showMonth = true
        for style in [MenuDateStyle.outline, .filled] {
            p.settings.iconStyle = style
            precondition(button.title.isEmpty && button.accessibilityLabel() == menuDate.text)
            precondition(button.image?.isTemplate == true && button.image!.size.width > MenuDateIcon.size.width)
            p.settings.showMonth = false
            precondition(button.accessibilityLabel() == p.settings.menuDate(on: p.now, calendar: p.calendar).text)
            p.settings.showWeekday = false
            precondition(button.image?.size == MenuDateIcon.size)
            p.settings.showMonth = true
            p.settings.showWeekday = true
            p.settings.nextMeeting = true
            precondition(button.accessibilityLabel() == menuDate.text + " ◴ 10m")
            p.settings.nextMeeting = false
        }
        p.settings.iconStyle = .none
        precondition(button.image == nil && button.title == p.settings.menuDate(on: p.now, calendar: p.calendar).text)
        p.settings.iconStyle = .text
        precondition(status.button?.image == nil)
        precondition(status.button?.title == menuDate.text)
        p.settings.nextMeeting = true
        // Exercise the floating window's event path without moving the user's pointer.
        func hover(x: CGFloat, y: CGFloat) {
            let event = NSEvent.mouseEvent(with: .mouseMoved, location: NSPoint(x: x, y: panel.frame.height - y),
                                           modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: panel.windowNumber, context: nil, eventNumber: 1,
                                           clickCount: 0, pressure: 0)!
            panel.sendEvent(event)
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        let headerY = (p.bannerHeight > 0 ? p.bannerHeight + PanelLayout.spacing : PanelLayout.inset) + PanelLayout.headerHeight / 2
        hover(x: 32, y: headerY)
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        precondition(panel.tips.visible?.text.hasPrefix(tr("Today")) == true)
        hover(x: 144, y: headerY)
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        precondition(panel.tips.visible?.text.hasPrefix(tr("Choose month")) == true)
        hover(x: 2, y: 2)
        precondition(panel.tips.visible == nil)
        key("t", 17, [.command, .shift])
        precondition(p.screen == .months && p.grid.count == 42)
        p.choosePeriod(month: 4)
        precondition(p.screen == .calendar && p.calendar.component(.month, from: p.selection) == 4)
        p.navigate(.years)
        let first = p.firstVisibleYear
        p.yearPage += 1
        precondition(p.firstVisibleYear == first + 12)
        p.back()
        p.navigate(.years)
        precondition(p.firstVisibleYear == first)
        p.choosePeriod(year: 2031)
        precondition(p.screen == .calendar && p.calendar.component(.year, from: p.selection) == 2031)
        p.select(p.today)
        let date = p.selection
        key("2", 19)
        key("l", 37)
        precondition(p.selection == p.calendar.adding(.day, 2, to: date))
        key(" ", 49)
        precondition(p.selection == p.today)
        key("w", 13)
        key("p", 35)
        precondition(p.settings.isoWeeks && p.settings.pinned)
        let desktop = CGSize(width: 1280, height: 900)
        let month = PanelLayout(p, available: desktop)
        precondition(month.width <= 360 && month.bannerHeight > 0 && month.height <= 700 && month.gridLimit == nil)
        p.hovered = p.calendar.adding(.day, 1, to: p.today)
        key("v", 9)
        precondition(p.weekMode && p.hovered == nil && p.grid.count == 7)
        precondition(PanelLayout(p, available: desktop).width > month.width)
        layout()
        p.navigate(.years)
        precondition(p.grid.count == 42)
        key("", 53)
        precondition(p.weekMode && p.grid.count == 7)
        key("v", 9)
        precondition(!p.weekMode && PanelLayout(p, available: desktop).height == month.height)
        p.settings.lunar = false
        precondition(PanelLayout(p, available: desktop).height < month.height)
        p.settings.lunar = true
        p.settings.weeks = 10
        p.settings.largerText = true
        p.settings.zones = ["Asia/Ho_Chi_Minh", "Europe/Paris", "America/New_York"]
        layout()
        let bounds = NSRect(x: -1280, y: 10, width: 1280, height: 540)
        let small = PanelLayout(p, available: bounds.size)
        guard let limit = small.gridLimit else { preconditionFailure("The ten-week grid should scroll") }
        let rows = (limit + PanelLayout.rowSpacing) / PanelLayout.rowHeight(p.settings)
        precondition(small.height == 540 && rows >= 1 && rows == rows.rounded())
        for x in [-1300.0, -650.0, 24.0] {
            let anchor = NSRect(x: x, y: bounds.maxY, width: 25, height: 22)
            precondition(bounds.contains(small.frame(below: anchor, in: bounds, upperRight: false)))
        }
        key("n", 45, [.command,.shift])
        precondition(p.draft?.kind == .reminder && p.screen == .add)
        layout()
        key("", 53)
        precondition(p.screen == .calendar)
        for screen in [Screen.settings, .months, .years, .search, .freeTime, .timer, .shortcuts, .about] {
            p.navigate(screen)
            layout()
            p.back()
        }
        precondition(p.error == nil)
        print("Menu date, tooltips, month and year selection, appearance modes and keyboard navigation passed")
    }
    #endif

    private func scheduleClock() {
        guard !p.demo else { return }
        timer?.invalidate()
        let preferences = p.settings
        let ticking = preferences.countdown.map { $0.pausedAt == nil } ?? false
        let period: TimeInterval = ticking || preferences.clock.contains(where: { "sSA".contains($0) }) ? 1 : 60
        let next = (floor(Date().timeIntervalSinceReferenceDate / period) + 1) * period
        let timer = Timer(fire: Date(timeIntervalSinceReferenceDate: next), interval: period, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.p.tick(Date())
                self?.updateStatus()
            }
        }
        timer.tolerance = period == 1 ? 0.08 : 0.4
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func installEditMenu() {
        let bar = NSMenu()
        let edit = NSMenu(title: tr("Edit"))
        let root = bar.addItem(withTitle: tr("Edit"), action: nil, keyEquivalent: "")
        root.submenu = edit
        let actions = [("Undo","undo:","z"),("Redo","redo:","Z"),("Cut","cut:","x"),
                       ("Copy","copy:","c"),("Paste","paste:","v"),("Select all","selectAll:","a")]
        for (label, selector, key) in actions {
            edit.addItem(withTitle: tr(label), action: NSSelectorFromString(selector), keyEquivalent: key)
        }
        NSApp.mainMenu = bar
    }

    private func apply(_ old: Preferences?) {
        let prefs = p.settings
        if old?.theme != prefs.theme {
            panel.appearance = prefs.theme.forcedDark.flatMap { NSAppearance(named: $0 ? .darkAqua : .aqua) }
        }
        if !p.demo, old == nil || old?.shortcut != prefs.shortcut {
            if !hotKey.install(prefs.shortcut) {
                p.error = tr("That shortcut is in use. Try another combination.")
                if prefs.shortcut != nil {
                    Task { @MainActor in self.p.settings.shortcut = nil }
                }
            }
        }
        if old?.countdown != prefs.countdown || old?.clock != prefs.clock { scheduleClock() }
        updateStatus()
        position()
    }

    private func updateStatus() {
        guard let button = status?.button else { return }
        let prefs = p.settings
        let now = p.demo ? p.now : Date()
        let cal = p.calendar
        var pieces = [String]()
        let date = prefs.menuDate(on: now, calendar: cal)
        let badge = prefs.iconStyle == .outline || prefs.iconStyle == .filled
        if !badge && !date.text.isEmpty { pieces.append(date.text) }
        if !prefs.clock.isEmpty {
            if prefs.clock != lastClock {
                clock.dateFormat = String(prefs.clock.prefix(80))
                lastClock = prefs.clock
            }
            pieces.append(String(clock.string(from: now).prefix(60)))
        }
        if let timer = prefs.countdown {
            let seconds = timer.remaining(now)
            pieces.append(String(format: "%@ %02d:%02d", timer.pausedAt == nil ? "◷" : "Ⅱ", seconds / 60, seconds % 60))
        } else if prefs.nextMeeting, let event = p.latestMeeting, event.end > now {
            let mins = Int(ceil(event.start.timeIntervalSince(now) / 60))
            if mins <= 60 { pieces.append(mins > 0 ? "◴ \(mins)m" : "● " + tr("Now")) }
        }
        let text = pieces.filter { !$0.isEmpty }.joined(separator: " ")
        let needsImage = badge || text.isEmpty
        let iconChanged = lastDateIcon?.text != date.text || lastDateIcon?.style != prefs.iconStyle
            || (button.image != nil) != needsImage
        if iconChanged {
            if badge, let range = date.dayRange {
                button.image = MenuDateIcon.image(date: date.text, dayRange: range, font: menuFont,
                                                  filled: prefs.iconStyle == .filled)
            } else if text.isEmpty {
                // Keep a way to reopen Settings when all date and clock fields are hidden.
                button.image = NSImage(systemSymbolName: "calendar", accessibilityDescription: tr("Calimo"))
            } else {
                button.image = nil
            }
            button.imagePosition = needsImage ? .imageLeading : .noImage
            lastDateIcon = (date.text, prefs.iconStyle)
        }
        if text != button.title || iconChanged {
            let title = NSMutableAttributedString(string: text, attributes: [.font: menuFont])
            if !badge, let range = date.dayRange { title.addAttribute(.font, value: dayFont, range: range) }
            button.attributedTitle = title
            button.setAccessibilityLabel([button.image?.accessibilityDescription, text]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " "))
            if panel.isVisible { position() }
        }
        button.setAccessibilityHelp("Calimo · " + now.formatted(date: .complete, time: .omitted))
    }

    private func position() {
        guard let anchor = status?.button?.window, let screen = anchor.screen ?? NSScreen.main else { return }
        let limits = screen.visibleFrame.insetBy(dx: 6, dy: 6)
        let layout = PanelLayout(p, available: limits.size)
        if p.bannerHeight != layout.bannerHeight { p.bannerHeight = layout.bannerHeight }
        if p.gridHeightLimit != layout.gridLimit { p.gridHeightLimit = layout.gridLimit }
        let frame = layout.frame(below: anchor.frame, in: limits, upperRight: p.settings.upperRight)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }


    private func clicked(_ event: NSEvent) {
        guard let button = status.button else { return }
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            let menu = NSMenu()
            for (title, symbol, action) in [("Open Calimo", "calendar", #selector(showCalendar)),
                                            ("Timer", "timer", #selector(openTimer)),
                                            ("Settings", "gearshape", #selector(openSettings)),
                                            ("Quit", "power", #selector(quit))] {
                let item = menu.addItem(withTitle: tr(title), action: action, keyEquivalent: "")
                item.target = self
                item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
                item.toolTip = tr(title)
            }
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height), in: button)
        } else { toggle() }
    }

    @objc private func openSettings() { p.navigate(.settings); show() }
    @objc private func openTimer() { p.navigate(.timer); show() }
    @objc private func showCalendar() { p.navigate(.calendar); show() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc func toggle() {
        if panel.isVisible { hide() } else { show() }
    }

    private func checkAccess() {
        if !p.demo {
            p.checkAccess(events: EKEventStore.authorizationStatus(for: .event) == .fullAccess,
                          reminders: EKEventStore.authorizationStatus(for: .reminder) == .fullAccess)
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        checkAccess()
    }

    private func loadPanel() {
        guard !panelLoaded else { return }
        panelLoaded = true
        let host = NSHostingView(rootView: Panel(planner: p, tips: panel.tips))
        host.sizingOptions = []
        panel.contentView = host
        host.addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited],
                                            owner: panel, userInfo: nil))
    }

    // Only discard the ordinary calendar. Editors own unsaved form values in
    // SwiftUI state and must survive switching apps, even for long periods.
    private func releaseIdleCalendar() {
        guard panelLoaded, !panel.isVisible, panel.attachedSheet == nil,
              p.screen == .calendar, !p.isSaving, p.pending == nil, p.error == nil else { return }
        panel.contentView = nil
        panelLoaded = false
        panel.tips.reset()
        p.suspendAgenda()
    }

    private func show() {
        idleJob?.cancel()
        idleJob = nil
        p.resumeAgenda()
        if !p.demo {
            checkAccess()
            p.tick(Date())
            if !p.loading, p.lastRefresh.map({ -$0.timeIntervalSinceNow > 60 }) ?? true { p.refresh() }
        }
        position()
        loadPanel()
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
    }

    private func hide() {
        panel.tips.dismiss()
        p.hovered = nil
        p.recording = false
        panel.orderOut(nil)
        idleJob?.cancel()
        guard !p.demo, p.screen == .calendar else { return }
        idleJob = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(12)) } catch { return }
            self?.releaseIdleCalendar()
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        if !p.settings.pinned && panel.attachedSheet == nil && !NSApp.isActive { hide() }
    }

    func applicationDidResignActive(_ notification: Notification) {
        if !p.settings.pinned && panel.attachedSheet == nil { hide() }
    }

    @objc private func changed(_ notification: Notification) {
        checkAccess()
        if notification.name == .NSSystemTimeZoneDidChange || notification.name == NSLocale.currentLocaleDidChangeNotification {
            lastClock = ""
            clock.timeZone = .autoupdatingCurrent
            p.select(p.now)
            p.scheduleAlerts()
        }
        p.tick(Date())
        updateStatus()
        p.refresh()
        position()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if let link = urls.last {
            if status == nil { startingLink = link } else { openLink(link) }
        }
    }

    private func openLink(_ link: URL) {
        if let date = p.calendar.resolve(link, scheme: URLScheme.current) {
            p.select(date)
            showCalendar()
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard p.pending != nil || p.isSaving else { return .terminateNow }
        Task {
            await p.flushPending()
            while p.isSaving { try? await Task.sleep(for: .milliseconds(100)) }
            sender.reply(toApplicationShouldTerminate: p.error == nil)
        }
        return .terminateLater
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                              willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
