import SwiftUI

struct ConfigView: View {
    @Binding var config: WorkoutConfig
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(ConfigField.allCases) { field in
                        NavigationLink {
                            DurationPicker(field: field, value: binding(for: field))
                        } label: {
                            row(field)
                        }
                    }
                } header: {
                    Text("Exercise")
                } footer: {
                    Text("Total exercise time: \(Format.short(Timeline.exerciseTime(config)))")
                        .monospacedDigit()
                }
            }
            .navigationTitle("Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDragIndicator(.visible)
    }

    private func binding(for field: ConfigField) -> Binding<Int> {
        Binding(
            get: { config[keyPath: field.keyPath] },
            set: { config[keyPath: field.keyPath] = $0 }
        )
    }

    private func row(_ field: ConfigField) -> some View {
        HStack(spacing: 16) {
            Image(systemName: field.symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(field.tint)
                .frame(width: 28)
            Text(field.title)
            Spacer()
            Text(field.formatted(config[keyPath: field.keyPath]))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, 6)
    }
}
