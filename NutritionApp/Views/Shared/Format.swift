import Foundation

/// Display formatting. Values are stored unrounded and rounded only here.
enum Format {
    static func whole(_ value: Double) -> String {
        Int(value.rounded()).formatted()
    }

    static func calories(_ value: Double) -> String { "\(whole(value)) cal" }

    static func grams(_ value: Double) -> String { "\(whole(value)) g" }

    /// Fluid ounces, with at most one decimal place.
    static func volume(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }

    /// Household quantities such as ½ cup.
    static func quantity(_ value: Double) -> String {
        let whole = value.rounded(.down)
        let fraction = value - whole
        let symbol: String? = switch fraction {
        case 0.24...0.26: "¼"
        case 0.32...0.34: "⅓"
        case 0.49...0.51: "½"
        case 0.65...0.67: "⅔"
        case 0.74...0.76: "¾"
        default: nil
        }
        if let symbol {
            return whole == 0 ? symbol : "\(Int(whole))\(symbol)"
        }
        return value.formatted(.number.precision(.fractionLength(0...1)))
    }

    static func portion(_ item: FoodItem) -> String {
        var text = "\(quantity(item.quantity)) \(item.unit)"
        if let grams = item.weightGrams, item.unit != "g" {
            text += " (\(Format.grams(grams)))"
        }
        return item.isEstimate ? "About \(text)" : text
    }

    // VoiceOver-friendly spoken forms.
    static func spokenGrams(_ value: Double) -> String { "\(whole(value)) grams" }
    static func spokenCalories(_ value: Double) -> String { "\(whole(value)) calories" }
    static func spokenVolume(_ value: Double) -> String { "\(volume(value)) fluid ounces" }
}
