import SwiftUI

/// Wheel picker for one config row: minutes and seconds for times, a number for counts.
struct DurationPicker: View {
    let field: ConfigField
    @Binding var value: Int

    var body: some View {
        VStack(spacing: 28) {
            Image(systemName: field.symbol)
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(field.tint)
                .padding(.top, 32)

            Text(field.formatted(value))
                .font(.system(.title2, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.snappy, value: value)

            switch field.kind {
            case .duration: durationWheels
            case .count: countWheel
            }

            Spacer()
        }
        .frame(maxWidth: .infinity)
        .navigationTitle(field.title)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: value)
    }

    private var durationWheels: some View {
        HStack(spacing: 0) {
            wheel(range: 0..<60, selection: minutes, unit: "min")
            wheel(range: 0..<60, selection: seconds, unit: "sec")
        }
        .padding(.horizontal, 24)
    }

    private var countWheel: some View {
        wheel(range: 1..<100, selection: $value, unit: field == .sets ? "sets" : "cycles")
            .padding(.horizontal, 80)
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
