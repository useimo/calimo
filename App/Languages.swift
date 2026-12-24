import Foundation

func tr(_ english: String) -> String {
    Bundle.main.localizedString(forKey: english, value: english, table: nil)
}
