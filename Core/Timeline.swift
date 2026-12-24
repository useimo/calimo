import Foundation

/// Allocate horizontal lanes per connected group. A long meeting may overlap
/// multiple shorter ones even when those shorter meetings do not overlap.
struct TimelineBlock: Identifiable, Sendable {
    let item: Entry
    let startMinute: Int
    let endMinute: Int
    var lane: Int
    var laneCount: Int
    var id: String { item.id }

    static func layout(items: [Entry], on day: Date, in calendar: Calendar) -> [TimelineBlock] {
        let first = calendar.startOfDay(for: day)
        let next = calendar.adding(.day, 1, to: first)
        func minute(_ date: Date) -> Int {
            if date <= first { return 0 }
            if date >= next { return 1440 }
            return 60 * calendar.component(.hour, from: date) + calendar.component(.minute, from: date)
        }
        var result = [TimelineBlock]()
        var lanes = [Int]()
        var group = 0
        func finishGroup() {
            for i in group..<result.count { result[i].laneCount = lanes.count }
            group = result.count
            lanes.removeAll(keepingCapacity: true)
        }
        for item in items.sorted(by: { $0.start < $1.start }) where !item.allDay && item.start < next &&
            (item.start >= first || item.end > first) {
            let start = minute(item.start)
            let end = min(1440, max(start + 24, minute(item.end)))
            if lanes.allSatisfy({ $0 <= start }) { finishGroup() }
            let index = lanes.firstIndex(where: { $0 <= start }) ?? lanes.count
            if index == lanes.count { lanes.append(end) }
            else { lanes[index] = end }
            result.append(TimelineBlock(item: item, startMinute: start, endMinute: end, lane: index, laneCount: 1))
        }
        finishGroup()
        return result
    }
}
