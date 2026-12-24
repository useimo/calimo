import EventKitUI
import SwiftUI

/// Delegate invitations, changes to a recurring series and advanced options
/// to Calendar, which presents the account-specific choices.
@MainActor struct SystemEvent: Identifiable {
    let id = UUID()
    let store: EKEventStore
    let event: EKEvent
    let showDetails: Bool
}

struct SystemEventSheet: UIViewControllerRepresentable {
    @Environment(\.calendarPalette) private var colors
    let session: SystemEvent
    let finish: (Bool, Date?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(finish) }

    func makeUIViewController(context: Context) -> UINavigationController {
        if !session.showDetails {
            let editor = EKEventEditViewController()
            editor.eventStore = session.store
            editor.event = session.event
            editor.editViewDelegate = context.coordinator
            return editor
        }
        let detail = EKEventViewController()
        detail.event = session.event
        detail.allowsEditing = true
        detail.delegate = context.coordinator
        detail.navigationItem.leftBarButtonItem = UIBarButtonItem(
            systemItem: .close, primaryAction: UIAction { [weak coordinator = context.coordinator] _ in
                coordinator?.finish(true, nil)
            })
        return UINavigationController(rootViewController: detail)
    }

    func updateUIViewController(_ controller: UINavigationController, context: Context) {
        controller.overrideUserInterfaceStyle = colors.dark ? .dark : .light
        controller.view.tintColor = UIColor(colors.accent)
    }

    @MainActor final class Coordinator: NSObject, @MainActor EKEventEditViewDelegate, @MainActor EKEventViewDelegate {
        let finish: (Bool, Date?) -> Void

        init(_ finish: @escaping (Bool, Date?) -> Void) { self.finish = finish }

        func eventEditViewController(_ controller: EKEventEditViewController,
                                     didCompleteWith action: EKEventEditViewAction) {
            finish(action != .canceled, action == .saved ? controller.event?.startDate : nil)
        }

        func eventViewController(_ controller: EKEventViewController, didCompleteWith action: EKEventViewAction) {
            finish(true, nil)
        }
    }
}
