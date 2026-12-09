import SwiftUI

struct ConfigView: View {
    @Bindable var model: WorkoutModel
    @Environment(\.dismiss) private var dismiss

    /// The row that is open, its quick picks, and its value when it opened.
    @State private var open: ConfigField?
    @State private var picks: [Int] = []
    @State private var valueWhenOpened = 0
    @State private var showWheels = false
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            List {
                Section("Name") {
                    TextField("Name", text: $model.routineName, prompt: Text(model.config.summary))
                        .submitLabel(.done)
                }

                Section {
                    ForEach(ConfigField.allCases) { field in
                        row(field)
                    }
                } header: {
                    Text("Exercise")
                } footer: {
                    Text("Total exercise time: \(Format.short(Timeline.exerciseTime(model.config)))")
                        .monospacedDigit()
                }

                if model.store.routines.count > 1 {
                    Section {
                        Button("Delete Routine", role: .destructive) { confirmDelete = true }
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle(model.store.selected.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .confirmationDialog("Delete \(model.store.selected.displayName)?",
                                isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete Routine", role: .destructive) {
                    model.deleteSelectedRoutine()
                    dismiss()
                }
            }
        }
        .presentationDragIndicator(.visible)
        .onDisappear { recordUsage() }
        #if DEBUG
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("-openRest") { toggle(.rest) }
        }
        #endif
    }

    // MARK: Rows

    private func row(_ field: ConfigField) -> some View {
        let isOpen = open == field
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                Image(systemName: field.symbol)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(field.tint)
                    .frame(width: 28)
                Text(field.title)
                Spacer()
                Text(field.formatted(value(field).wrappedValue))
                    .foregroundStyle(isOpen ? field.tint : .secondary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
            }
            .contentShape(Rectangle())
            .onTapGesture { toggle(field) }

            if isOpen {
                chips(field)
                if showWheels {
                    ValueWheels(field: field, value: value(field))
                }
            }
        }
        .padding(.vertical, 6)
    }

    private func chips(_ field: ConfigField) -> some View {
        let current = value(field)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(picks, id: \.self) { pick in
                    Chip(label: field.chipLabel(pick), tint: field.tint,
                         selected: current.wrappedValue == pick && !showWheels) {
                        withAnimation(.snappy) {
                            current.wrappedValue = pick
                            showWheels = false
                        }
                    }
                }
                Chip(label: "Custom", symbol: "slider.horizontal.3", tint: field.tint,
                     selected: showWheels || !picks.contains(current.wrappedValue)) {
                    withAnimation(.snappy) { showWheels.toggle() }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: current.wrappedValue)
    }

    private func toggle(_ field: ConfigField) {
        recordUsage()
        withAnimation(.snappy(duration: 0.3)) {
            if open == field {
                open = nil
            } else {
                open = field
                picks = model.usage.quickPicks(for: field)
                valueWhenOpened = value(field).wrappedValue
                showWheels = false
            }
        }
    }

    /// Counts the value a row settled on, if it changed while the row was open.
    private func recordUsage() {
        guard let open else { return }
        let settled = value(open).wrappedValue
        if settled != valueWhenOpened { model.usage.record(settled, for: open) }
        valueWhenOpened = settled
    }

    private func value(_ field: ConfigField) -> Binding<Int> {
        Binding(
            get: { model.config[keyPath: field.keyPath] },
            set: { model.config[keyPath: field.keyPath] = $0 }
        )
    }
}

private struct Chip: View {
    let label: String
    var symbol: String?
    let tint: Color
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let symbol {
                    Image(systemName: symbol).frame(width: 18)
                } else {
                    Text(label).monospacedDigit()
                }
            }
            .font(.system(.subheadline, design: .rounded, weight: .semibold))
            .foregroundStyle(selected ? .black : .white)
            .padding(.horizontal, 13)
            .frame(height: 34)
            .background(selected ? tint : .white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
