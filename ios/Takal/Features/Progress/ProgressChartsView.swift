import Charts
import SwiftData
import SwiftUI

public struct ProgressChartsView: View {
    public enum RangeFilter: String, CaseIterable, Identifiable {
        case weekly = "7 Days"
        case monthly = "30 Days"
        public var id: String { rawValue }
    }

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WeightLogRecord.recordedAt, order: .forward) private var weightLogs: [WeightLogRecord]
    @Query private var foodLogs: [FoodLogRecord]
    @Query private var profiles: [UserProfileRecord]

    @State private var rangeFilter: RangeFilter = .weekly
    @State private var showAddWeight = false
    @State private var newWeightText = ""

    public init() {}

    private var profile: UserProfileRecord {
        profiles.first ?? UserProfileRecord()
    }

    private var filteredWeights: [WeightLogRecord] {
        let days = rangeFilter == .weekly ? 7 : 30
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .distantPast
        let subset = weightLogs.filter { $0.recordedAt >= cutoff }
        return subset.isEmpty ? weightLogs : subset
    }

    private struct DailyNutritionPoint: Identifiable {
        let id: String
        let dayLabel: String
        let calories: Double
        let proteinG: Double
    }

    private var dailyIntakePoints: [DailyNutritionPoint] {
        let calendar = Calendar.current
        let dayCount = rangeFilter == .weekly ? 7 : 14
        let grouped = Dictionary(grouping: foodLogs, by: \.dateKey)

        return (0..<dayCount).reversed().map { offset in
            let date = calendar.date(byAdding: .day, value: -offset, to: .now) ?? .now
            let key = FoodLogRecord.dateKey(for: date)
            let logs = grouped[key] ?? []
            let kcal = logs.reduce(0) { $0 + $1.calories }
            let pro = logs.reduce(0) { $0 + $1.proteinG }
            let label = date.formatted(.dateTime.weekday(.abbreviated))
            return DailyNutritionPoint(id: key, dayLabel: label, calories: kcal, proteinG: pro)
        }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TakalSpacing.large) {
                Picker("Range", selection: $rangeFilter) {
                    ForEach(RangeFilter.allCases) { range in
                        Text(range.rawValue).tag(range)
                    }
                }
                .pickerStyle(.segmented)

                weightChartCard
                caloriesChartCard
                proteinChartCard
            }
            .padding(TakalSpacing.standard)
        }
        .background(TakalColors.canvas.ignoresSafeArea())
        .navigationTitle("Progress")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Log Weight", systemImage: "plus") {
                    newWeightText = "\(profile.weightKg.formatted(.number.precision(.fractionLength(1))))"
                    showAddWeight = true
                }
                .tint(TakalColors.accentPrimary)
            }
        }
        .alert("Log Weight (kg)", isPresented: $showAddWeight) {
            TextField("e.g. 69.5", text: $newWeightText)
                .keyboardType(.decimalPad)
            Button("Save") {
                if let kg = Double(newWeightText), kg >= 30, kg <= 250 {
                    modelContext.insert(WeightLogRecord(recordedAt: .now, weightKg: kg))
                    profile.weightKg = kg
                    try? modelContext.save()
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var weightChartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Weight Trend")
                    .font(.headline)
                    .foregroundStyle(TakalColors.inkPrimary)
                Spacer()
                if let latest = weightLogs.last {
                    Text("\(latest.weightKg.formatted(.number.precision(.fractionLength(1)))) kg")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(TakalColors.accentPrimary)
                }
            }

            Chart(filteredWeights, id: \.id) { entry in
                LineMark(
                    x: .value("Date", entry.recordedAt),
                    y: .value("Weight", entry.weightKg)
                )
                .foregroundStyle(TakalColors.accentPrimary)
                .interpolationMethod(.catmullRom)

                PointMark(
                    x: .value("Date", entry.recordedAt),
                    y: .value("Weight", entry.weightKg)
                )
                .foregroundStyle(TakalColors.accentPrimary)
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 180)
        }
        .takalCard()
    }

    private var caloriesChartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Daily Calories vs. Target")
                    .font(.headline)
                    .foregroundStyle(TakalColors.inkPrimary)
                Spacer()
                Text("\(profile.dailyCalorieTarget) kcal")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(TakalColors.inkSecondary)
            }

            Chart {
                ForEach(dailyIntakePoints) { point in
                    BarMark(
                        x: .value("Day", point.dayLabel),
                        y: .value("Calories", point.calories)
                    )
                    .foregroundStyle(TakalColors.accentPrimary)
                    .cornerRadius(4)
                }
                RuleMark(y: .value("Target", profile.dailyCalorieTarget))
                    .foregroundStyle(TakalColors.accentWarm)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
            .frame(height: 170)
        }
        .takalCard()
    }

    private var proteinChartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Daily Protein vs. Target")
                    .font(.headline)
                    .foregroundStyle(TakalColors.inkPrimary)
                Spacer()
                Text("\(Int(profile.dailyProteinTargetG.rounded())) g")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(TakalColors.inkSecondary)
            }

            Chart {
                ForEach(dailyIntakePoints) { point in
                    BarMark(
                        x: .value("Day", point.dayLabel),
                        y: .value("Protein", point.proteinG)
                    )
                    .foregroundStyle(TakalColors.pandan)
                    .cornerRadius(4)
                }
                RuleMark(y: .value("Target", profile.dailyProteinTargetG))
                    .foregroundStyle(TakalColors.accentPrimary)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
            .frame(height: 170)
        }
        .takalCard()
    }
}
