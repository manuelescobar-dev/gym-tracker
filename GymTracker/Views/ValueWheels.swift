import SwiftUI

/// Inline wheels for one config row: minutes and seconds for times, a number for counts.
struct ValueWheels: View {
    let field: ConfigField
    @Binding var value: Int

    var body: some View {
        Group {
            switch field.kind {
            case .duration:
                HStack(spacing: 0) {
                    wheel(range: 0..<60, selection: minutes, unit: "min")
                    wheel(range: 0..<60, selection: seconds, unit: "sec")
                }
            case .count:
                wheel(range: 1..<100, selection: $value, unit: field == .sets ? "sets" : "cycles")
                    .padding(.horizontal, 40)
            }
        }
        .frame(height: 150)
        .sensoryFeedback(.selection, trigger: value)
    }

    private func wheel(range: Range<Int>, selection: Binding<Int>, unit: String) -> some View {
        Picker(unit, selection: selection) {
            ForEach(range, id: \.self) { n in
                Text("\(n)  \(unit)").monospacedDigit().tag(n)
            }
        }
        .pickerStyle(.wheel)
    }

    private var minutes: Binding<Int> {
        Binding(get: { value / 60 }, set: { value = $0 * 60 + value % 60 })
    }

    private var seconds: Binding<Int> {
        Binding(get: { value % 60 }, set: { value = (value / 60) * 60 + $0 })
    }
}
