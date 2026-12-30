import Foundation
import SwiftUI

public enum TakalFormatters {
    public static func php(_ amount: Double) -> String {
        let rounded = Int(amount.rounded())
        let formatted = rounded.formatted(.number.grouping(.automatic))
        return "₱\(formatted)"
    }

    public static func phpExact(_ amount: Double) -> String {
        let formatted = amount.formatted(.number.precision(.fractionLength(2)))
        return "₱\(formatted)"
    }

    public static func calories(_ value: Double) -> String {
        "\(Int(value.rounded()).formatted(.number.grouping(.automatic))) kcal"
    }

    public static func grams(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.05 {
            return "\(Int(value.rounded())) g"
        }
        return "\(value.formatted(.number.precision(.fractionLength(1)))) g"
    }

    public static func quantity(_ amount: Double, unit: String) -> String {
        let numberText: String
        if abs(amount.rounded() - amount) < 0.05 {
            numberText = "\(Int(amount.rounded()))"
        } else {
            numberText = amount.formatted(.number.precision(.fractionLength(1)))
        }
        return "\(numberText) \(unit)"
    }
}

public extension View {
    func takalTabularMetric(_ style: Font.TextStyle = .body, weight: Font.Weight = .semibold) -> some View {
        self
            .font(.system(style, design: .default).weight(weight))
            .monospacedDigit()
    }
}
