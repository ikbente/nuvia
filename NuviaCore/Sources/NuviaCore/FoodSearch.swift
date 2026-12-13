import Foundation

/// Makes text comparable across French, Turkish and English spelling, accents and case.
public enum SearchText {
    struct Token: Hashable, Sendable {
        /// Comparable form: "chocolats" → "cocolat".
        let folded: String
        /// Without accents, otherwise as written: "chocolats".
        let plain: String
        /// Lowercased spelling as written: "chocolats".
        let written: String
    }

    /// "Şiş Kebap" → ["sis", "kebap"], "Jus d’orange" → ["jus", "d", "orange"]
    public static func words(_ text: String) -> [String] { tokens(text).map(\.folded) }

    static func tokens(_ text: String) -> [Token] {
        var tokens: [Token] = []
        var folded = "", written = ""

        func finish() {
            if !folded.isEmpty { tokens.append(Token(folded: simplify(folded), plain: folded, written: written)) }
            folded = ""
            written = ""
        }

        for character in text.lowercased() {
            switch character {
            case "'", "’":
                // A French elision ends a word (d’orange); other apostrophes do not (za'atar).
                if elisions.contains(folded) { finish() }
                continue
            case "&" where folded.count == 1:
                // M&M's
                written.append("&")
                continue
            default: break
            }
            var isWord = false
            // Decomposing separates accents (ç → c + cedilla), which are then dropped. The
            // letters listed here have no decomposition.
            for scalar in String(character).decomposedStringWithCanonicalMapping.unicodeScalars {
                switch scalar {
                case "ı": folded.append("i"); isWord = true
                case "œ": folded.append("oe"); isWord = true
                case "æ": folded.append("ae"); isWord = true
                case "ß": folded.append("ss"); isWord = true
                case _ where scalar.properties.generalCategory == .nonspacingMark: continue
                case _ where scalar.properties.isAlphabetic || scalar.properties.numericType != nil:
                    folded.unicodeScalars.append(scalar)
                    isWord = true
                default: continue
                }
            }
            if isWord { written.append(character) } else { finish() }
        }
        finish()
        return tokens
    }

    private static let elisions: Set<String> = ["l", "d", "j", "n", "s", "t", "c", "m", "qu"]

    /// Small words that rarely matter. They may be missing from a match.
    static let fillers: Set<String> = [
        "de", "du", "des", "d", "la", "le", "les", "l", "au", "aux", "a", "et", "en", "un", "une", "avec", "sans",
        "the", "of", "and", "with", "in", "an",
    ]

    /// Collapses common ways of writing ş, ç, ğ, ö and ü with plain letters ("doener" → "doner",
    /// "shish" → "sis", "yoghurt" → "yogurt") and drops plural endings ("frites" → "frite").
    private static func simplify(_ word: String) -> String {
        guard word.utf8.count > 2 else { return word }
        var result = word
        for (from, to) in [("sh", "s"), ("ch", "c"), ("gh", "g"), ("oe", "o"), ("ue", "u")] where result.contains(from) {
            result = result.replacingOccurrences(of: from, with: to)
        }
        if result.utf8.count > 3, let last = result.last, last == "s" || last == "x", !result.hasSuffix("ss") {
            result.removeLast()
        }
        return result
    }
}

/// In-memory ranked search over foods. Building the index does the slow text work once, and
/// every distinct word is compared only once per query, so searching keeps up with typing.
public struct FoodSearchIndex: Sendable {
    private struct Entry: Sendable {
        let item: FoodItem
        /// Positions in `vocabulary`.
        let name: [Int]
        let aliases: [[Int]]
        let detail: [Int]
        /// Added to the score: how likely this food is meant, all else being equal.
        let prior: Double
    }

    private struct Word: Sendable {
        let text: String
        /// Spellings that fold to `text`, without accents.
        var plains: [String]
        let written: String
        let bytes: [UInt8]
        /// One bit per letter, to rule out typos quickly.
        let letters: UInt32

        /// Whether `plain` is this word or its beginning, apart from accents and plural endings.
        func isSpelled(_ plain: String) -> Bool {
            plains.contains { $0.hasPrefix(plain) || plain.hasPrefix($0) }
        }
    }

    private enum Match: UInt8, Comparable {
        /// The loose ones hold only after folding, such as "choc" and "coco".
        case none, typo, partial, loosePrefix, prefix, looseExact, exact
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    private let entries: [Entry]
    private let vocabulary: [Word]
    private let positions: [String: Int]

    public init(_ items: [FoodItem]) {
        var vocabulary: [Word] = []
        var positions: [String: Int] = [:]

        func position(_ token: SearchText.Token) -> Int {
            if let known = positions[token.folded] {
                if !vocabulary[known].plains.contains(token.plain) { vocabulary[known].plains.append(token.plain) }
                return known
            }
            let bytes = Array(token.folded.utf8)
            positions[token.folded] = vocabulary.count
            vocabulary.append(
                Word(
                    text: token.folded, plains: [token.plain], written: token.written, bytes: bytes,
                    letters: Self.letters(bytes)))
            return vocabulary.count - 1
        }

        entries = items.map { item in
            let name = SearchText.tokens(item.name)
            var extra = SearchText.tokens(item.detail) + SearchText.tokens(item.keywords)
            if item.source == .product, name.count >= 2 {
                // "redbull" for Red Bull
                let joined = name[0].folded + name[1].folded
                extra.append(.init(folded: joined, plain: name[0].plain + name[1].plain, written: joined))
            }
            return Entry(
                item: item, name: name.map(position), aliases: item.aliases.map { SearchText.tokens($0).map(position) },
                detail: extra.map(position), prior: item.source == .product ? item.popularity * 12 : 14)
        }
        self.vocabulary = vocabulary
        self.positions = positions
    }

    /// Foods matching `query`, best first. Every word has to match, apart from small words and
    /// numbers; when nothing does, one word may be missing. `boost` raises favourites and
    /// frequently used foods among otherwise similar matches.
    public func search(_ query: String, limit: Int = 60, boost: (String) -> Double = { _ in 0 }) -> [FoodItem] {
        Self.search(query, in: [self], limit: limit, boost: boost)
    }

    /// One ranked list from several indexes, so that a small one can change without rebuilding
    /// the large one.
    public static func search(
        _ query: String, in indexes: [FoodSearchIndex], limit: Int = 60, boost: (String) -> Double = { _ in 0 }
    ) -> [FoodItem] {
        guard let query = Query(query) else { return [] }
        let found = indexes.map { (index: $0, matches: $0.matches(query)) }
        // "kit kat" also means "kitkat"
        let joined = query.words.count == 2 ? Query(query.plains.joined()) : nil
        let spellings = joined.map { joined in
            indexes.filter { $0.positions[joined.words[0]] != nil }
                .flatMap { $0.scored(joined, $0.matches(joined), missing: 0, boost: boost) }
        } ?? []

        func ranked(missing allowed: Int) -> [FoodItem] {
            let asTyped = found.flatMap { $0.index.scored(query, $0.matches, missing: allowed, boost: boost) }
            var seen = Set<String>()
            return (asTyped + spellings)
                .sorted { ($1.score, $0.item.name, $0.item.id) < ($0.score, $1.item.name, $1.item.id) }
                .filter { seen.insert($0.item.id).inserted }
                .prefix(limit)
                .map(\.item)
        }

        let complete = ranked(missing: 0)
        return complete.isEmpty && query.optional.count(where: { !$0 }) > 1 ? ranked(missing: 1) : complete
    }

    private struct Query {
        let words: [String]
        let plains: [String]
        /// Small words and numbers, which may be missing.
        let optional: [Bool]

        init?(_ text: String) {
            let tokens = SearchText.tokens(text)
            let words = tokens.map(\.folded)
            let optional = words.map { SearchText.fillers.contains($0) || $0.first!.isNumber }
            guard let first = words.first else { return nil }
            let onlySmallWords = optional.allSatisfy { $0 }
            self.words = onlySmallWords ? [first] : words
            plains = onlySmallWords ? [tokens[0].plain] : tokens.map(\.plain)
            self.optional = onlySmallWords ? [false] : optional
        }
    }

    private func matches(_ query: Query) -> [[Match]] {
        query.words.indices.map { index in
            let word = query.words[index], plain = query.plains[index]
            if query.optional[index] { return vocabulary.map { $0.text == word ? Match.exact : Match.none } }
            let bytes = Array(word.utf8)
            return vocabulary.map { candidate in
                let match = Self.match(word, bytes, candidate)
                guard match >= .prefix, !candidate.isSpelled(plain) else { return match }
                return match == .exact ? .looseExact : .loosePrefix
            }
        }
    }

    private func scored(
        _ query: Query, _ matches: [[Match]], missing allowed: Int, boost: (String) -> Double
    ) -> [(item: FoodItem, score: Double)] {
        let known = zip(query.words, query.plains).compactMap { word, plain in
            positions[word].flatMap { vocabulary[$0].isSpelled(plain) ? $0 : nil }
        }
        let phrase = known.count == query.words.count ? known : nil
        return entries.compactMap { entry in
            guard var score = Self.score(entry, matches, query.optional, missing: allowed) else { return nil }
            score += entry.prior + min(max(boost(entry.item.id), 0), 20)
            if let phrase {
                let isProduct = entry.item.source == .product
                if entry.name == phrase {
                    score += isProduct ? 35 : 50
                } else if entry.name.starts(with: phrase) || entry.aliases.contains(phrase) {
                    score += 20
                } else if !isProduct, entry.aliases.contains(where: { $0.starts(with: phrase) }) {
                    score += 15
                }
            }
            return (entry.item, score)
        }
    }

    /// The query with misspelled words replaced by known ones, or nil when there is nothing to
    /// correct. Used before asking a server that does not tolerate typos.
    public func corrected(_ query: String) -> String? {
        var changed = false
        let uses = uses
        let words = SearchText.tokens(query).map { token -> String in
            guard token.folded.count >= 4, !token.folded.first!.isNumber else { return token.written }
            let bytes = Array(token.folded.utf8)
            var best: Int?
            for (position, word) in vocabulary.enumerated() {
                switch Self.match(token.folded, bytes, word) {
                // Known, or the beginning of something known.
                case .exact, .prefix: return token.written
                // A whole word with one mistake, not merely the beginning of a longer one.
                case .typo where abs(word.bytes.count - bytes.count) <= 1:
                    if best.map({ uses[$0] < uses[position] }) ?? true { best = position }
                default: continue
                }
            }
            guard let best else { return token.written }
            changed = true
            return vocabulary[best].written
        }
        return changed ? words.joined(separator: " ") : nil
    }

    /// How many foods contain each word, weighted by popularity.
    private var uses: [Double] {
        var uses = Array(repeating: 0.0, count: vocabulary.count)
        for entry in entries {
            for position in Set(entry.name + entry.aliases.joined()) { uses[position] += entry.prior + 1 }
        }
        return uses
    }

    // MARK: Scoring

    private static func score(_ entry: Entry, _ matches: [[Match]], _ optional: [Bool], missing allowed: Int) -> Double? {
        // Other names of our own foods are chosen with care and often are the name in the other
        // language. The only other name of a product is its brand.
        let isProduct = entry.item.source == .product
        var total = 0.0, counted = 0.0
        var missing = 0
        for (match, isOptional) in zip(matches, optional) {
            let best = max(
                points(entry.name, match, exact: 100, prefix: 80, partial: 40, typo: 25),
                entry.aliases.reduce(0) {
                    max($0, points($1, match, exact: isProduct ? 75 : 95, prefix: isProduct ? 60 : 76, partial: 25, typo: 20))
                },
                points(entry.detail, match, exact: 45, prefix: 35, partial: 0, typo: 15))
            if isOptional {
                // A small word that does match is a weak hint, and one that does not is ignored.
                if best > 0 { total += best * 0.25; counted += 0.25 }
                continue
            }
            if best == 0 {
                missing += 1
                if missing > allowed { return nil }
            }
            total += best
            counted += 1
        }
        guard total > 0 else { return nil }
        return total / counted - Double(entry.name.count)
    }

    private static func points(
        _ field: [Int], _ match: [Match], exact: Double, prefix: Double, partial: Double, typo: Double
    ) -> Double {
        var best = Match.none
        for position in field { best = max(best, match[position]) }
        return switch best {
        case .exact: exact
        case .looseExact: exact - 25
        case .prefix: prefix
        case .loosePrefix: prefix - 25
        case .partial: partial
        case .typo: typo
        case .none: 0
        }
    }

    private static func match(_ word: String, _ bytes: [UInt8], _ candidate: Word) -> Match {
        if candidate.bytes.starts(with: bytes) { return candidate.bytes.count == bytes.count ? .exact : .prefix }
        if bytes.count >= 3, candidate.bytes.count > bytes.count, candidate.text.contains(word) { return .partial }
        return isTypo(bytes, of: candidate) ? .typo : .none
    }

    private static func letters(_ bytes: [UInt8]) -> UInt32 {
        bytes.reduce(0) { $0 | 1 << UInt32($1 & 31) }
    }

    /// Allows one mistake in words of 4+ letters and two in 8+, also while still typing.
    private static func isTypo(_ a: [UInt8], of candidate: Word) -> Bool {
        let allowed = a.count >= 8 ? 2 : a.count >= 4 ? 1 : 0
        guard allowed > 0, candidate.bytes.count + allowed >= a.count,
            (letters(a) & ~candidate.letters).nonzeroBitCount <= allowed
        else { return false }
        let b = candidate.bytes.prefix(a.count + allowed)
        var beforePrevious: [Int] = []
        var previous = Array(0...b.count)
        for i in 1...a.count {
            var current = [i] + Array(repeating: 0, count: b.count)
            var lowest = i
            for j in stride(from: 1, through: b.count, by: 1) {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] {
                    current[j] = min(current[j], beforePrevious[j - 2] + 1)
                }
                lowest = min(lowest, current[j])
            }
            if lowest > allowed { return false }
            beforePrevious = previous
            previous = current
        }
        return (previous.min() ?? .max) <= allowed
    }
}
