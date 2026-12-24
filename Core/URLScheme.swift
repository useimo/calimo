import Foundation

enum URLScheme {
    static var current: String {
        Bundle.main.object(forInfoDictionaryKey: "CalimoURLScheme") as? String ?? "calimo"
    }
}
