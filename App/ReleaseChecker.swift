import Foundation
import Observation

/// Checks the public stable release on request or once a day after opt-in.
/// The user opens a fixed GitHub page. No downloaded code runs in the app.
@MainActor @Observable
final class ReleaseChecker {
    enum State: Equatable {
        case idle, checking, current, unavailable, failed
        case available(String)
    }

    private struct Release: Decodable {
        let tag_name: String
        let draft: Bool
        let prerelease: Bool
    }

    static let installedVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    static let page = URL(string: "https://github.com/useimo/calimo/releases/latest")!
    private static let endpoint = URL(string: "https://api.github.com/repos/useimo/calimo/releases/latest")!
    private let defaults: UserDefaults
    private let version: String
    private var nextCheck: Date
    private(set) var state = State.idle
    var automatic: Bool {
        didSet {
            defaults.set(automatic, forKey: "checkForUpdates")
            if automatic { checkIfDue() }
        }
    }

    init(defaults: UserDefaults, version: String) {
        self.defaults = defaults
        self.version = version
        automatic = defaults.bool(forKey: "checkForUpdates")
        nextCheck = defaults.object(forKey: "nextUpdateCheck") as? Date ?? .distantPast
        if let tag = defaults.string(forKey: "availableVersion"), Self.newer(tag, than: version) {
            state = .available(tag)
        }
    }

    func checkIfDue() {
        if automatic && Date() >= nextCheck { check() }
    }

    func check() {
        guard state != .checking else { return }
        state = .checking
        nextCheck = Date().addingTimeInterval(86400)
        defaults.set(nextCheck, forKey: "nextUpdateCheck")
        Task {
            var request = URLRequest(url: Self.endpoint, timeoutInterval: 15)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("Calimo", forHTTPHeaderField: "User-Agent")
            let session = URLSession(configuration: .ephemeral)
            defer { session.finishTasksAndInvalidate() }
            do {
                let (data, response) = try await session.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                state = Self.result(status: status, data: data, installed: version)
                if case .available(let tag) = state { defaults.set(tag, forKey: "availableVersion") }
                else if state == .current { defaults.removeObject(forKey: "availableVersion") }
            } catch { state = .failed }
        }
    }

    static func result(status: Int, data: Data, installed: String) -> State {
        if status == 404 { return .unavailable }
        guard status == 200, let release = try? JSONDecoder().decode(Release.self, from: data),
              !release.draft, !release.prerelease,
              components(release.tag_name) != nil, components(installed) != nil else { return .failed }
        return newer(release.tag_name, than: installed) ? .available(release.tag_name) : .current
    }

    private static func components(_ version: String) -> [Int]? {
        guard version.wholeMatch(of: /[vV]?[0-9]{1,9}(\.[0-9]{1,9}){0,2}/) != nil else { return nil }
        var values = version.drop(while: { $0 == "v" || $0 == "V" }).split(separator: ".").compactMap { Int($0) }
        while values.count < 3 { values.append(0) }
        return values
    }

    private static func newer(_ tag: String, than version: String) -> Bool {
        guard let release = components(tag), let local = components(version) else { return false }
        return local.lexicographicallyPrecedes(release)
    }
}
