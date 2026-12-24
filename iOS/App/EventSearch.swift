import SwiftUI

struct EventSearch: View {
    let day: Date
    let revision: Int
    let open: (Entry) -> Void
    @Environment(\.calendar) private var calendar
    @Environment(\.calendarPalette) private var colors
    @State private var query = ""
    @State private var results: [Entry]?
    @FocusState private var focused: Bool

    private struct Search: Equatable {
        let text: String
        let range: Range<Date>
        let revision: Int
    }

    var body: some View {
        let start = calendar.adding(.year, -1, to: day)
        let last = calendar.adding(.year, 1, to: day)
        let search = Search(text: query.trimmingCharacters(in: .whitespacesAndNewlines),
                            range: start..<calendar.adding(.day, 1, to: last), revision: revision)
        List {
            Section {
                if search.text.isEmpty {
                    Label("Search titles, locations, notes and links.", systemImage: "magnifyingglass")
                        .foregroundStyle(colors.secondary)
                } else if let results {
                    if results.isEmpty {
                        Text("No matching events").foregroundStyle(colors.secondary)
                    } else {
                        let future = results.filter { $0.start >= day }
                        let past = results.filter { $0.start < day }.reversed()
                        ForEach(future) { row($0) }
                        ForEach(past) { row($0) }
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            } header: {
                Text(start..<last, format: .interval.year().month(.abbreviated).day())
            }
            .listRowBackground(colors.card)
        }
        .scrollDismissesKeyboard(.immediately)
        .calendarSurface()
        .navigationTitle("Search events")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search events")
        .searchFocused($focused)
        .onAppear { focused = true }
        .task(id: search) {
            results = nil
            guard !search.text.isEmpty else { return }
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            let matches = await EventReader.shared.search(search.text, in: search.range)
            guard !Task.isCancelled else { return }
            results = matches
        }
    }

    private func row(_ item: Entry) -> some View {
        Button { open(item) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(item.start, format: .dateTime.weekday().month().day().year())
                    .font(.subheadline.weight(.semibold)).foregroundStyle(colors.accent)
                EventRow(item: item, day: calendar.startOfDay(for: item.start))
            }
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
