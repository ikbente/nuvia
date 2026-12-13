import Foundation

/// Makes text comparable across Turkish spelling, English transliteration and case.
public enum SearchText {
    /// "Şiş Kebap" → ["sis", "kebap"]
    public static func words(_ text: String) -> [String] {
        var folded = ""
        // Decomposing separates accents (ç → c + cedilla), which are then dropped. Only the
        // dotless ı has no decomposition.
        for scalar in text.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars {
            switch scalar {
            case "ı": folded.append("i")
            case "'", "’": continue
            case _ where scalar.properties.generalCategory == .nonspacingMark: continue
            case _ where scalar.properties.isAlphabetic || scalar.properties.numericType != nil:
                folded.unicodeScalars.append(scalar)
            default: folded.append(" ")
            }
        }
        return folded.split(separator: " ").map { transliterate(String($0)) }
    }

    /// Collapses common ways of writing ş, ç, ğ, ö and ü with plain letters:
    /// "doener" → "doner", "shish" → "sis", "yoghurt" → "yogurt".
    private static func transliterate(_ word: String) -> String {
        guard word.count > 2 else { return word }
        var result = word
        for (from, to) in [("sh", "s"), ("ch", "c"), ("gh", "g"), ("oe", "o"), ("ue", "u")] {
            result = result.replacingOccurrences(of: from, with: to)
        }
        return result
    }
}

/// In-memory ranked search over foods. Building the index does the slow text work once, so
/// searching is cheap enough for every keystroke.
public struct FoodSearchIndex: Sendable {
    private struct Entry: Sendable {
        let item: FoodItem
        let name: [String]
        let aliases: [[String]]
        let detail: [String]
    }

    private let entries: [Entry]

    public init(_ items: [FoodItem]) {
        entries = items.map { item in
            Entry(
                item: item, name: SearchText.words(item.name),
                aliases: item.aliases.map(SearchText.words), detail: SearchText.words(item.detail))
        }
    }

    /// Foods matching every word of `query`, best first. `boost` raises favourites and
    /// frequently used foods among otherwise similar matches.
    public func search(_ query: String, limit: Int = 60, boost: (String) -> Double = { _ in 0 }) -> [FoodItem] {
        let words = SearchText.words(query)
        guard !words.isEmpty else { return [] }
        return entries
            .compactMap { entry -> (item: FoodItem, score: Double)? in
                guard let score = Self.score(entry, words) else { return nil }
                return (entry.item, score + min(max(boost(entry.item.id), 0), 20))
            }
            .sorted { ($1.score, $0.item.name) < ($0.score, $1.item.name) }
            .prefix(limit)
            .map(\.item)
    }

    private static func score(_ entry: Entry, _ query: [String]) -> Double? {
        var total = 0.0
        for word in query {
            let best = max(
                score(word, in: entry.name, exact: 100, prefix: 80, partial: 40, typo: 25),
                entry.aliases.map { score(word, in: $0, exact: 75, prefix: 60, partial: 25, typo: 20) }.max() ?? 0,
                score(word, in: entry.detail, exact: 45, prefix: 35, partial: 0, typo: 0))
            guard best > 0 else { return nil }
            total += best
        }
        total /= Double(query.count)
        if entry.name.starts(with: query) { total += 20 }
        if entry.name == query || entry.aliases.contains(query) { total += 30 }
        return total - Double(entry.name.count)
    }

    private static func score(
        _ word: String, in candidates: [String], exact: Double, prefix: Double, partial: Double, typo: Double
    ) -> Double {
        var best = 0.0
        for candidate in candidates {
            if candidate == word { return exact }
            if candidate.hasPrefix(word) {
                best = max(best, prefix)
            } else if word.count >= 3, candidate.contains(word) {
                best = max(best, partial)
            } else if typo > best, isTypo(word, of: candidate) {
                best = typo
            }
        }
        return best
    }

    /// Allows one mistake in words of 4+ letters and two in 8+, also while still typing.
    private static func isTypo(_ word: String, of candidate: String) -> Bool {
        let allowed = word.count >= 8 ? 2 : word.count >= 4 ? 1 : 0
        guard allowed > 0, candidate.count + allowed >= word.count else { return false }
        let a = Array(word.utf8), b = Array(candidate.utf8.prefix(word.utf8.count + allowed))
        var beforePrevious: [Int] = []
        var previous = Array(0...b.count)
        for i in 1...a.count {
            var current = [i] + Array(repeating: 0, count: b.count)
            for j in stride(from: 1, through: b.count, by: 1) {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] {
                    current[j] = min(current[j], beforePrevious[j - 2] + 1)
                }
            }
            beforePrevious = previous
            previous = current
        }
        return (previous.min() ?? .max) <= allowed
    }
}
