import Foundation

/// An amount of energy, of a nutrient or of body weight in a text.
public struct Figure: Hashable, Sendable {
    public enum Unit: Sendable { case kilocalories, grams, bodyWeight }

    public let value: Double
    public let unit: Unit
    /// As written: "62 g".
    public let text: String

    // A space, point or comma before exactly three digits separates thousands.
    private static let number = #"(?:\d{1,3}(?:[   .,]\d{3})+(?!\d)|\d+)(?:[.,]\d+)?"#
    private static let amount = try! NSRegularExpression(
        pattern: "(?<![\\d.,])(\(number))(?:\\s*(?:-|–|—|à|a|to|et|and|ou|or)\\s*(\(number)))?[\\s\\u00A0\\u202F*]*(kcal|kilocalories?|calories?|cal|g|gr|grams?|grammes?)(?![\\p{L}\\d])",
        options: [.caseInsensitive])
    private static let weight = try! NSRegularExpression(
        pattern: "(?<![\\d.,])(\(number))(?:\\s*(?:-|–|—|à|a|to|et|and|ou|or)\\s*(\(number)))?[\\s\\u00A0\\u202F*]*(kg|kilos?|kilogram(?:me)?s?|lbs?|pounds?|livres?)(?![\\p{L}\\d])",
        options: [.caseInsensitive])
    private static let anyNumber = try! NSRegularExpression(pattern: "(?<![\\d.,])\(number)")

    /// Energy and nutrients; `bodyWeights` adds amounts in kilograms and pounds.
    public static func scan(_ text: String, bodyWeights: Bool = false) -> [Figure] {
        let source = text as NSString, all = NSRange(location: 0, length: source.length)
        func figures(_ match: NSTextCheckingResult, isWeight: Bool) -> [Figure] {
            let word = source.substring(with: match.range(at: 3))
            let unit: Unit = isWeight ? .bodyWeight : word.lowercased().hasPrefix("g") ? .grams : .kilocalories
            return [1, 2].compactMap { group in
                let range = match.range(at: group)
                guard range.location != NSNotFound, let value = parse(source.substring(with: range)) else { return nil }
                return Figure(value: value, unit: unit, text: "\(source.substring(with: range)) \(word)")
            }
        }
        let weights = bodyWeights ? weight.matches(in: text, range: all).flatMap { figures($0, isWeight: true) } : []
        return amount.matches(in: text, range: all).flatMap { figures($0, isWeight: false) } + weights
    }

    /// Every number in a text, with or without a unit.
    static func numbers(in text: String) -> [Double] {
        let source = text as NSString
        return anyNumber.matches(in: text, range: NSRange(location: 0, length: source.length))
            .compactMap { parse(source.substring(with: $0.range)) }
    }

    /// "1 240", "1,240", "12,5", "0.125"
    static func parse(_ text: String) -> Double? {
        var digits = text.filter { !$0.isWhitespace }
        let separators = digits.filter { $0 == "." || $0 == "," }
        if let last = digits.lastIndex(where: { $0 == "." || $0 == "," }) {
            let decimals = digits.distance(from: last, to: digits.endIndex) - 1
            let isThousands = decimals == 3 && !digits.hasPrefix("0") && Set(separators).count == 1
            if isThousands {
                digits.removeAll { $0 == "." || $0 == "," }
            } else {
                let whole = digits[..<last].filter(\.isNumber), rest = digits[digits.index(after: last)...]
                digits = "\(whole).\(rest)"
            }
        }
        return Double(digits)
    }
}

/// Finds energy and nutrient figures in an answer that do not come from Nuvia.
public enum FigureCheck {
    /// Energy per gram of the nutrients and the amount food tables refer to: common knowledge.
    private static let constants = [1.0, 4, 9, 2, 7, 100]

    /// `sources`: the facts the model was given, and the question. Returns the figures as written,
    /// each one once.
    public static func unsupported(in answer: String, sources: [String]) -> [String] {
        let known = sources.flatMap(Figure.numbers) + constants
        var seen = Set<String>()
        return Figure.scan(answer, bodyWeights: true)
            .filter { figure in !known.contains { isSame(figure.value, $0) } }
            .map(\.text)
            .filter { seen.insert($0).inserted }
    }

    /// Rounding is fine: 1,238 may be written as 1,240 or "about 1,200".
    private static func isSame(_ written: Double, _ fact: Double) -> Bool {
        if abs(written - fact) <= max(0.6, abs(fact) * 0.01) { return true }
        guard abs(written - fact) <= abs(fact) * 0.05 else { return false }
        return [5.0, 10, 50, 100].contains { (fact / $0).rounded() * $0 == written }
    }
}
