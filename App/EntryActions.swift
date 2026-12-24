import SwiftUI

extension View {
    func entryActions(_ item: Entry) -> some View {
        modifier(EntryActions(item: item))
    }

    func entryDeletion(_ item: Entry, isPresented: Binding<Bool>) -> some View {
        modifier(EntryDeletion(item: item, deleting: isPresented))
    }
}

private struct EntryDeletion: ViewModifier {
    @Environment(Planner.self) var p
    let item: Entry
    @Binding var deleting: Bool

    func body(content: Content) -> some View {
        content
            .confirmationDialog(tr("Delete this item?"), isPresented: $deleting, titleVisibility: .visible) {
                Button(tr(item.kind == .reminder && item.recurring ? "Delete repeating reminder" : "Delete"), role: .destructive) {
                    p.delete(item, following: false)
                }
                if item.kind == .event && item.recurring {
                    Button(tr("Delete this and future events"), role: .destructive) { p.delete(item, following: true) }
                }
                Button(tr("Cancel"), role: .cancel) {}
            }
    }
}

@MainActor func copyToClipboard(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}

private struct EntryActions: ViewModifier {
    @Environment(Planner.self) var p
    @State private var deleting = false
    let item: Entry

    private var summary: String {
        let start = item.start.formatted(date: .abbreviated, time: item.allDay ? .omitted : .shortened)
        var when = start
        if item.kind == .event {
            let end = item.allDay ? p.calendar.adding(.day, -1, to: item.end) : item.end
            if end > item.start {
                when += " – " + end.formatted(date: p.calendar.isDate(end, inSameDayAs: item.start) ? .omitted : .abbreviated,
                                              time: item.allDay ? .omitted : .shortened)
            }
        }
        return [item.title, when, item.location].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    func body(content: Content) -> some View {
        content.contextMenu {
            if let link = item.meeting {
                Button(tr("Join meeting")) { p.join(item) }
                    .disabled(p.demo || !item.joinable(at: p.now, includeEnded: p.settings.allowEnded))
                Button(tr("Copy meeting link")) { copyToClipboard(link.absoluteString) }
                Divider()
            }
            Button(tr("Copy summary")) { copyToClipboard(summary) }
            Button(tr("Open Calendar")) { p.openDate?(item.start) }
            if item.writable && !item.projected {
                Divider()
                if item.kind == .reminder {
                    Button(tr(item.completed || p.pending?.id == item.id ? "Mark incomplete" : "Mark complete")) {
                        p.toggle(item)
                    }.disabled(p.demo || p.isSaving)
                }
                Button(tr("Edit")) { p.edit(item) }.disabled(p.isSaving)
                if !item.kind.isLocal {
                    Button(tr("Delete"), role: .destructive) { deleting = true }.disabled(p.demo || p.isSaving)
                }
            }
        }
        .entryDeletion(item, isPresented: $deleting)
    }
}
