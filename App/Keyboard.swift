import AppKit
import Carbon.HIToolbox

@MainActor final class GlobalShortcut {
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { (NSApp.delegate as? MenuApp)?.toggle() }
            return noErr
        }, 1, &spec, nil, &handler)
    }

    func install(_ shortcut: Shortcut?) -> Bool {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        guard let shortcut else { return true }
        let flags = NSEvent.ModifierFlags(rawValue: shortcut.modifiers)
        var modifiers = 0
        if flags.contains(.command) { modifiers |= cmdKey }
        if flags.contains(.control) { modifiers |= controlKey }
        if flags.contains(.option) { modifiers |= optionKey }
        if flags.contains(.shift) { modifiers |= shiftKey }
        let name = EventHotKeyID(signature: 0x43414C32, id: 1)
        return RegisterEventHotKey(shortcut.code, UInt32(modifiers), name,
                                   GetApplicationEventTarget(), 0, &hotKey) == noErr
    }
}

@MainActor final class Keyboard {
    private var digits = ""
    private var lastKey = Date.distantPast

    func handle(_ event: NSEvent, with p: Planner) -> Bool {
        let flags = event.modifierFlags.intersection([.control,.command,.option,.shift])
        let letter = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if p.recording {
            p.recording = false
            guard event.keyCode != 53 else { return true }
            guard !flags.intersection([.control,.command,.option]).isEmpty, !letter.isEmpty else {
                p.error = tr("Include Command, Control or Option in the shortcut.")
                return true
            }
            let label = [(NSEvent.ModifierFlags.control,"⌃"),(.option,"⌥"),(.shift,"⇧"),(.command,"⌘")]
                .filter { flags.contains($0.0) }.map(\.1).joined() + (letter == " " ? "Space" : letter.uppercased())
            p.settings.shortcut = Shortcut(code: UInt32(event.keyCode), modifiers: flags.rawValue, label: label)
            return true
        }
        if event.keyCode == 53 { p.back(); return true }
        if flags == .command && letter == "q" { NSApp.terminate(nil); return true }
        if event.window?.firstResponder is NSTextView { return false }
        if flags.contains(.command) {
            switch letter {
            case ",": p.navigate(.settings)
            case "k","f": p.navigate(.search)
            case "n": p.create(flags.contains(.shift) ? .reminder : .event)
            case "t" where flags.contains(.shift): p.navigate(.months)
            case "r" where flags.contains(.option): p.refresh()
            case "o": p.openDate?(p.selection)
            case "z": if flags.contains(.shift) { p.redo() } else { p.undo() }
            case "j":
                if let item = p.agenda.all.first(where: {
                    $0.start >= p.selection && $0.start < p.calendar.adding(.day, max(p.settings.days, 1), to: p.selection) &&
                    $0.joinable(at: p.now, includeEnded: p.settings.allowEnded)
                }), !p.demo { p.join(item) }
                else { NSSound.beep() }
            default: return false
            }
            return true
        }
        guard p.screen == .calendar else { return false }
        if -lastKey.timeIntervalSinceNow > 1.5 { digits = "" }
        lastKey = Date()
        if letter.count == 1, let digit = Int(letter), flags.isEmpty {
            if digits.count < 3 { digits.append(String(digit)) }
            return true
        }
        let n = max(1, Int(digits) ?? 1)
        digits = ""
        let shift = flags.contains(.shift)
        if flags.contains(.control), ["j","k"].contains(letter) {
            p.settings.weeks = min(10, max(6, p.settings.weeks + (letter == "j" ? n : -n)))
            return true
        }
        if event.characters == "#" { p.showOffset.toggle(); return true }
        switch event.keyCode {
        case 123, 124: p.move(shift ? .day : .month, event.keyCode == 123 ? -n : n)
        case 125, 126: p.move(shift ? .weekOfYear : .year, event.keyCode == 126 ? -n : n)
        case 49: p.select(p.today)
        default:
            switch letter {
            case "p": p.settings.pinned.toggle()
            case "w": p.settings.isoWeeks.toggle()
            case "v": p.weekMode.toggle()
            case ".": p.settings.locations.toggle()
            case "h","l": p.move(shift ? .month : .day, letter == "h" ? -n : n)
            case "j","k": p.move(shift ? .year : .weekOfYear, letter == "k" ? -n : n)
            default: return false
            }
        }
        return true
    }
}

@MainActor func showInCalendar(_ day: Date, planner: Planner) {
    let cal = planner.calendar
    guard let stamp = cal.dateLink(for: day)?.lastPathComponent, !planner.demo else { return }
    let workspace = NSWorkspace.shared
    let owner = workspace.urlForApplication(toOpen: URL(string: "webcal://localhost/")!)
    let name = owner.flatMap { Bundle(url: $0)?.bundleIdentifier }?.lowercased() ?? ""
    if name.contains("fantastical"), let url = URL(string: "x-fantastical3://show?date=\(stamp)"), workspace.open(url) { return }
    if name.contains("busycal"), let url = URL(string: "busycalevent://date/\(stamp)"), workspace.open(url) { return }
    let c = cal.dateComponents([.year,.month,.day], from: day)
    let command = """
        set targetDate to current date
        set day of targetDate to 1
        set year of targetDate to \(c.year!)
        set month of targetDate to \(c.month!)
        set day of targetDate to \(c.day!)
        set time of targetDate to 43200
        tell application id "com.apple.iCal"
            activate
            view calendar at targetDate
        end tell
        """
    var error: NSDictionary?
    NSAppleScript(source: command)?.executeAndReturnError(&error)
    if error != nil { planner.error = tr("Allow Calendar automation in System Settings → Privacy & Security.") }
}
