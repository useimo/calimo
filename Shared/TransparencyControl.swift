import SwiftUI

struct TransparencyControl: View {
    @Binding var value: Double
    @Environment(\.accessibilityReduceTransparency) private var reduce
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let locked = reduce || contrast == .increased
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Transparency")
                Spacer()
                Text(locked ? 0 : value, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: locked ? .constant(0) : $value, in: 0...1, step: 0.05) {
                Text("Transparency")
            }
            .labelsHidden().disabled(locked)
            if locked {
                Text("Accessibility settings keep backgrounds opaque.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
