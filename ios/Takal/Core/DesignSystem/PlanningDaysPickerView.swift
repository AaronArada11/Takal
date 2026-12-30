import SwiftUI

public struct PlanningDaysPickerView: View {
    @Binding public var selectedDays: Set<Int>

    private let dayItems: [(index: Int, short: String, full: String)] = [
        (0, "M", "Monday"),
        (1, "T", "Tuesday"),
        (2, "W", "Wednesday"),
        (3, "T", "Thursday"),
        (4, "F", "Friday"),
        (5, "S", "Saturday"),
        (6, "S", "Sunday")
    ]

    public init(selectedDays: Binding<Set<Int>>) {
        _selectedDays = selectedDays
    }

    private var isWeekdaysOnly: Bool {
        selectedDays == Set(0...4)
    }

    private var isEveryDay: Bool {
        selectedDays == Set(0...6)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                presetButton(title: "Mon – Fri", isActive: isWeekdaysOnly) {
                    selectedDays = Set(0...4)
                }
                .accessibilityIdentifier("planningDays.weekdaysPreset")

                presetButton(title: "Every Day", isActive: isEveryDay) {
                    selectedDays = Set(0...6)
                }
                .accessibilityIdentifier("planningDays.everyDayPreset")

                Spacer()

                Text("\(selectedDays.count) \(selectedDays.count == 1 ? "day" : "days")")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(TakalColors.inkSecondary)
            }

            HStack(spacing: 6) {
                ForEach(dayItems, id: \.index) { item in
                    let isSelected = selectedDays.contains(item.index)
                    Button {
                        toggleDay(item.index)
                    } label: {
                        Text(item.short)
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(isSelected ? TakalColors.accentOnPrimary : TakalColors.inkPrimary)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isSelected ? TakalColors.accentPrimary : TakalColors.surfaceSecondary)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(item.full), \(isSelected ? "included" : "excluded")")
                    .accessibilityIdentifier("planningDays.day.\(item.index)")
                }
            }
        }
    }

    private func toggleDay(_ index: Int) {
        if selectedDays.contains(index) {
            // Keep at least one day selected so the planner always has an active day
            guard selectedDays.count > 1 else { return }
            selectedDays.remove(index)
        } else {
            selectedDays.insert(index)
        }
    }

    private func presetButton(title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(isActive ? TakalColors.accentOnPrimary : TakalColors.inkPrimary)
            .background(
                Capsule()
                    .fill(isActive ? TakalColors.accentPrimary : TakalColors.surfaceSecondary)
            )
            .buttonStyle(.plain)
    }
}
