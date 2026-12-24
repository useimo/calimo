import Foundation

/// Extract just the recognized tokens. The editor always opens for review before a write.
enum QuickEntry {
    static func draft(_ input: String, on selection: Date, calendar: Calendar, now: Date = .now, duration: Int = 60) -> Draft {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        func take(_ pattern: String) -> [String]? {
            guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                  let hit = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let range = Range(hit.range, in: text) else { return nil }
            let values = (0..<hit.numberOfRanges).map { i in
                Range(hit.range(at: i), in: text).map { String(text[$0]).lowercased() } ?? ""
            }
            text.replaceSubrange(range, with: " ")
            return values
        }

        let task = take(#"^(?:remind me to|reminder|remind|todo|nhắc tôi|nhắc)(?:\s+|:\s*)"#) != nil
        var cadence: Cadence = .none
        var interval = 1
        if let every = take(#"\b(?:every|mỗi|hàng|hằng)\s+(?:([1-9]\d?)\s+)?(days?|weeks?|months?|years?|ngày|tuần|tháng|năm)\b"#) {
            interval = Int(every[1]) ?? 1
            switch every[2] {
            case "day", "days", "ngày": cadence = .daily
            case "week", "weeks", "tuần": cadence = .weekly
            case "month", "months", "tháng": cadence = .monthly
            default: cadence = .yearly
            }
        }
        var day = selection
        var exact: Date?
        if let relative = take(#"\b(?:in|sau)\s+([1-9]\d{0,2})\s*(hours?|hrs?|h|minutes?|mins?|m|giờ|phút|days?|ngày|weeks?|tuần)(?:\s+nữa)?\b"#) {
            let unit: Calendar.Component
            switch relative[2] {
            case "day", "days", "ngày": unit = .day
            case "week", "weeks", "tuần": unit = .weekOfYear
            case "hour", "hours", "hr", "hrs", "h", "giờ": unit = .hour
            default: unit = .minute
            }
            day = calendar.adding(unit, Int(relative[1]) ?? 1, to: now)
            if unit == .hour || unit == .minute { exact = calendar.dateInterval(of: .minute, for: day)?.start }
        } else if let match = take(#"\b(today|tomorrow|hôm nay|ngày mai|(?-i:mai))\b"#) {
            day = ["today", "hôm nay"].contains(match[1]) ? now : calendar.adding(.day, 1, to: now)
        } else if let match = take(#"\b\d{4}-\d{2}-\d{2}\b"#) {
            if let date = calendar.parseDate(match[0]) { day = date }
            else { text += " " + match[0] }
        } else if let match = take(#"\b(?:next |on )?(sunday|monday|tuesday|wednesday|thursday|friday|saturday|chủ nhật|thứ hai|thứ ba|thứ tư|thứ năm|thứ sáu|thứ bảy)\b"#) {
            let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday",
                         "chủ nhật", "thứ hai", "thứ ba", "thứ tư", "thứ năm", "thứ sáu", "thứ bảy"]
            if let index = names.firstIndex(of: match[1]) {
                let ahead = (index % 7 + 7 - calendar.component(.weekday, from: now)) % 7 + 1
                day = calendar.adding(.day, ahead, to: now)
            }
        }
        var result = Draft(kind: task ? .reminder : .event, day: day, calendar: calendar, now: now)
        result.cadence = cadence
        result.interval = interval
        if cadence != .none, let count = take(#"\b(?:for\s+)?([2-9]|[1-9]\d{1,2})\s*(?:times|lần)\b"#) {
            result.repeatCount = Int(count[1])
        }
        var minutes = duration
        if let duration = take(#"\b(?:for|trong)\s+(\d{1,3})\s*(hours?|hrs?|h|minutes?|mins?|m|giờ|phút)\b"#) {
            let hours = duration[2].hasPrefix("h") || duration[2] == "giờ"
            minutes = min(1440, max(1, (Int(duration[1]) ?? 1) * (hours ? 60 : 1)))
        }
        if let exact {
            result.start = exact
        } else if let time = take(#"\b(?:at |lúc )?([01]?\d|2[0-3])(?::([0-5]\d)\s*(am|pm)?|\s*(am|pm)|h([0-5]\d)?)\b"#) {
            let meridiem = time[3] + time[4]
            var h = Int(time[1]) ?? 9
            let m = Int(time[2] + time[5]) ?? 0
            if !meridiem.isEmpty { h = h % 12 + (meridiem == "pm" ? 12 : 0) }
            result.start = calendar.date(bySettingHour: h, minute: m, second: 0, of: day) ?? result.start
        } else {
            result.allDay = take(#"\b(?:all day|cả ngày)\b"#) != nil || task
        }
        result.end = calendar.adding(.minute, minutes, to: result.start)
        result.title = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return result
    }
}

struct Countdown: Codable, Equatable, Sendable {
    enum Stage: String, Codable, Sendable { case timer = "Timer", focus = "Focus", rest = "Break" }

    var stage: Stage
    var finish: Date
    var seconds: Int
    var focusMinutes: Int
    var breakMinutes: Int
    var pausedAt: Date?

    init(minutes: Int, focus: Bool, rest: Int = 5, now: Date = .now) {
        stage = focus ? .focus : .timer
        focusMinutes = min(180, max(1, minutes))
        breakMinutes = min(60, max(1, rest))
        seconds = 60 * focusMinutes
        finish = now.addingTimeInterval(Double(seconds))
    }

    func remaining(_ now: Date) -> Int { max(0, Int(ceil(finish.timeIntervalSince(pausedAt ?? now)))) }

    mutating func togglePause(_ now: Date) {
        if let pausedAt {
            finish = finish.addingTimeInterval(now.timeIntervalSince(pausedAt))
            self.pausedAt = nil
        } else { pausedAt = now }
    }

    func next(at now: Date) -> Countdown? {
        guard remaining(now) == 0 else { return self }
        guard stage != .timer else { return nil }
        var copy = self
        copy.stage = stage == .focus ? .rest : .focus
        copy.seconds = 60 * (stage == .focus ? breakMinutes : focusMinutes)
        copy.finish = now.addingTimeInterval(Double(copy.seconds))
        copy.pausedAt = nil
        return copy
    }
}
