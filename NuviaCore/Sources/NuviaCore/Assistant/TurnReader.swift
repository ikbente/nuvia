import Foundation

/// What an answer was about, stored with it, so that the next message can build on it: "yes",
/// "what about yesterday?", "make it higher in protein".
public struct AnswerContext: Codable, Hashable, Sendable {
    /// Something the answer offered to do, read from its last question.
    public struct Offer: Codable, Hashable, Sendable {
        /// Nil when the answer asked something Nuvia cannot tell apart.
        public var kind: QuestionKind?
        public var meal: Meal?
        public var wish: FoodWish?

        public init(kind: QuestionKind?, meal: Meal? = nil, wish: FoodWish? = nil) {
            self.kind = kind
            self.meal = meal
            self.wish = wish
        }
    }

    public var kind: QuestionKind
    public var time: TimeFrame?
    public var meal: Meal?
    public var wish: FoodWish?
    /// Calories asked for, such as "600 kcal left".
    public var calories: Double?
    /// The question, for one that the next message continues.
    public var question: String
    public var offer: Offer?

    public init(
        kind: QuestionKind, time: TimeFrame? = nil, meal: Meal? = nil, wish: FoodWish? = nil, calories: Double? = nil,
        question: String = "", offer: Offer? = nil
    ) {
        self.kind = kind
        self.time = time
        self.meal = meal
        self.wish = wish
        self.calories = calories
        self.question = question
        self.offer = offer
    }

    /// Of a question as Nuvia read it, with what its answer offers.
    public init(_ question: AssistantQuestion, answer: String) {
        self.init(
            kind: question.reading.kind, time: question.time, meal: question.reading.meal, wish: question.reading.wish,
            calories: question.calories,
            question: question.reading.continues.map { question.text + " " + $0 } ?? question.text,
            offer: Self.offer(in: answer))
    }

    /// The last question of an answer, as in "Would you like a dinner idea?"
    public static func offer(in answer: String) -> Offer? {
        guard let mark = answer.lastIndex(where: { $0 == "?" }) else { return nil }
        let before = answer[..<mark]
        let start = before.lastIndex { ".!?\n".contains($0) }.map { before.index(after: $0) } ?? before.startIndex
        let sentence = String(answer[start...mark])
        let words = " " + SearchText.tokens(sentence).map(\.plain).joined(separator: " ") + " "
        func has(_ any: String...) -> Bool { any.contains { words.contains(" " + $0) } }
        let meal = AssistantQuestion.meal(in: sentence), wish = AssistantQuestion.wish(in: sentence)
        if has("alternative", "replace", "swap", "remplac", "version plus legere", "lighter version", "instead") {
            return Offer(kind: .alternative, wish: wish)
        }
        if meal != nil || has("meal", "repas", "idea", "idee", "suggest", "propos", "recipe", "recette", "eat", "manger", "plat", "dish") {
            return Offer(kind: .meal, meal: meal, wish: wish)
        }
        if has("week", "semaine", "month", "mois", "habit", "habitude") { return Offer(kind: .habits) }
        if has("today", "aujourd", "journee", "your day", "votre jour") { return Offer(kind: .today) }
        return Offer(kind: nil)
    }
}

/// Reads the messages whose meaning follows from their form or from the conversation, before
/// Apple's model is asked: small talk, replies to an offer, follow-ups, questions about the app and
/// the profile. Nil leaves the message to the model.
public enum TurnReader {
    public static func read(_ text: String, after previous: AnswerContext?, hasIdeas: Bool = false, today: DayKey) -> QuestionReading? {
        let words = SearchText.tokens(text).map(\.plain).filter { !$0.isEmpty }
        guard !words.isEmpty else { return QuestionReading(kind: .clarify) }
        let joined = " " + words.joined(separator: " ") + " "

        if let reply = Reply.read(words) {
            switch reply {
            case .yes, .okay:
                if let offer = previous?.offer {
                    guard let kind = offer.kind else { return QuestionReading(kind: .clarify) }
                    return QuestionReading(
                        kind: kind, meal: offer.meal ?? previous?.meal, wish: offer.wish, calories: previous?.calories)
                }
                return QuestionReading(kind: reply == .yes ? .clarify : .chat)
            case .no, .thanks, .greeting:
                return QuestionReading(kind: .chat)
            }
        }
        if let previous, let reading = followUp(text, words, joined, previous, hasIdeas: hasIdeas, today: today) { return reading }
        if isAboutApp(joined) { return QuestionReading(kind: .app) }
        if isAboutProfile(joined) { return QuestionReading(kind: .profile) }
        return nil
    }

    // MARK: Follow-ups

    private static let connectors: Set = ["and", "what", "how", "about", "for", "et", "puis", "pour", "quid", "sinon", "also", "aussi"]

    private static func followUp(
        _ text: String, _ words: [String], _ joined: String, _ previous: AnswerContext, hasIdeas: Bool, today: DayKey
    ) -> QuestionReading? {
        func has(_ any: String...) -> Bool { any.contains { joined.contains(" \($0) ") } }
        let isShort = words.count <= 8
        let continues = isShort && (connectors.contains(words[0]) || words.count <= 3)

        let meal = AssistantQuestion.meal(in: text)
        let aboutEating = meal != nil || has("eat", "cook", "suggest", "idea", "manger", "cuisiner", "propose", "idee")
        // "What about yesterday?" asks the same about another time.
        if continues, !aboutEating, [.today, .day, .habits].contains(previous.kind), TimeFrame.read(text, today: today) != nil {
            return QuestionReading(kind: .today)
        }
        // "And in 60 days?" after a weight estimate.
        if continues, previous.kind == .weight,
            WeightForecast.days(in: text) != nil || Figure.scan(text).contains(where: { $0.unit == .kilocalories })
        {
            return QuestionReading(kind: .weight, continues: previous.question)
        }

        guard hasIdeas || previous.kind == .meal else { return nil }
        func again(_ edit: MealEdit? = nil, wish: FoodWish? = nil, foods: [String] = [], without: [String] = []) -> QuestionReading {
            QuestionReading(
                kind: .meal, foods: foods, without: without, meal: meal ?? previous.meal, wish: wish ?? previous.wish,
                calories: previous.calories, edit: edit)
        }
        // "How many calories does that have?", "Calculate the new totals"
        let asksValues = has("how many calories", "how much protein", "how many grams", "combien de calories", "combien de proteines", "combien de kcal")
            || joined.contains(" total") || has("calculate", "calcule", "calcul", "macros", "nutrition facts", "valeurs nutritionnelles", "new values")
        if hasIdeas, asksValues, isShort || has("that", "it", "this", "ca", "cela", "ce repas", "the meal", "le repas", "new", "nouveau", "nouvelles") {
            return QuestionReading(kind: .suggestion, meal: previous.meal, calories: previous.calories)
        }
        if let swap = replacement(joined) {
            return again(.replace(swap.food, with: swap.instead), foods: swap.instead.map { [$0] } ?? [], without: [swap.food])
        }
        if has("cheaper", "less expensive", "budget", "inexpensive", "moins cher", "moins chere", "pas cher", "economique", "bon marche") {
            return again(.cheaper)
        }
        if let wish = AssistantQuestion.wish(in: text), words.count <= 12, meal == nil || meal == previous.meal {
            return again(.wish(wish), wish: wish)
        }
        if has("something else", "anything else", "another", "other idea", "other ideas", "autre chose", "une autre", "un autre", "autre idee", "autres idees") {
            return again()
        }
        // "And for lunch?"
        if continues, let meal, meal != previous.meal { return again() }
        return nil
    }

    /// The food to take out of the last idea and the one to put in, as named.
    static func replacement(_ joined: String) -> (food: String, instead: String?)? {
        let article = "(?:the |a |an |some |my |le |la |les |l |du |de la |des |de l |un |une |mon |ma )?"
        let patterns: [(String, swapped: Bool)] = [
            (" (?:replace|change|swap|switch) \(article)(.+?) (?:with|by|for|to) \(article)(.+?) $", false),
            (" (?:use|put|take|have|give me) \(article)(.+?) instead of \(article)(.+?) $", true),
            (" remplace[rz]? \(article)(.+?) (?:par|avec) \(article)(.+?) $", false),
            (" (?:mets|mettez|prends|prenez) \(article)(.+?) a la place (?:du |de la |des |de l |de )?(.+?) $", true),
            (" (.+?) instead of \(article)(.+?) $", true),
            (" (?:without|no|remove|drop|take out|sans|enleve|retire|pas de) \(article)(.+?) $", false),
            (" (?:replace|change|swap|remplace[rz]?) \(article)(.+?) $", false),
        ]
        let trimmed = joined.replacingOccurrences(
            of: #" (please|instead|plutot|stp|svp|s il te plait|s il vous plait|thanks|merci)(?= )"#, with: "", options: .regularExpression)
        for (pattern, swapped) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed))
            else { continue }
            let groups = (1..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: trimmed).map { String(trimmed[$0]) } }
            guard let first = groups.first else { continue }
            if groups.count == 2 { return swapped ? (groups[1], first) : (first, groups[1]) }
            // "No beef" is only a change of a meal when it is short.
            guard first.split(separator: " ").count <= 3 else { continue }
            return (first, nil)
        }
        return nil
    }

    // MARK: Questions about Nuvia and the profile

    static func isAboutApp(_ joined: String) -> Bool {
        let phrases = [
            "can you see", "can you access", "can you read", "do you see", "do you have access", "have access to", "what do you know about",
            "what information do you", "what data do you", "which data do you", "how do you calculate", "how do you work", "how does nuvia",
            "how does this app", "how does the app", "how does the assistant", "are you guessing", "do you guess", "just guessing",
            "are you calculating", "do you calculate", "who are you", "what are you", "are you an ai", "are you a bot", "are you chatgpt",
            "which model", "what model", "is my data", "do you send", "do you upload", "who made you", "who created you",
            "or guessing", "or just guessing", "nuvias database", "the database", "ou tu devines", "ou vous devinez", "ou deviner",
            "tu vois", "vous voyez", "peux tu voir", "pouvez vous voir", "tu peux voir", "as tu acces", "avez vous acces", "tu as acces",
            "vous avez acces", "acces a mon", "acces a mes", "que sais tu", "que savez vous", "quelles informations", "quelles donnees",
            "comment calcules", "comment calculez", "comment tu calcules", "comment vous calculez", "comment fonctionne", "comment marche",
            "tu devines", "vous devinez", "qui es tu", "qui etes vous", "quel modele", "tu es une ia", "es tu une ia", "mes donnees sont",
            "qui t a cree", "qui vous a cree",
        ]
        if phrases.contains(where: { joined.contains(" \($0) ") }) { return true }
        // "Where do the nutritional values come from?"
        let asksSource = ["where do", "where does", "d ou viennent", "d ou vient", "source of", "source des", "sources des"].contains { joined.contains(" \($0) ") }
        let aboutValues = ["value", "values", "number", "numbers", "figures", "data", "calories", "nutritional", "valeurs", "chiffres", "donnees"]
            .contains { joined.contains(" \($0) ") }
        return asksSource && aboutValues
    }

    static func isAboutProfile(_ joined: String) -> Bool {
        let fields = [
            "my target", "my targets", "my daily target", "my calorie target", "my calorie goal", "my daily calorie", "my goal", "my goals",
            "my objective", "my maintenance", "my bmi", "my pace", "my profile", "my weight", "my current weight", "my current goal",
            "mon objectif", "mes objectifs", "ma cible", "mon profil", "mon poids", "mon imc", "mon rythme", "mon maintien", "mon besoin",
        ]
        guard fields.contains(where: { joined.contains(" \($0) ") }) else { return false }
        // "Am I close to my calorie target?" is about today.
        let aboutToday = [
            "today", "eaten", "left", "close", "remaining", "consumed", "so far", "aujourd", "mange", "reste", "proche", "consomme",
        ].contains { joined.contains(" \($0)") }
        let asks = ["what", "whats", "which", "tell", "show", "remind", "quel", "quelle", "quels", "quelles", "c est quoi", "rappelle", "combien", "how much is"]
            .contains { joined.contains(" \($0) ") }
        return asks && !aboutToday
    }
}

/// Messages made only of courtesy words.
enum Reply: Hashable {
    case yes, okay, no, thanks, greeting

    private static let phrases: [Reply: [String]] = [
        .yes: [
            "yes", "yeah", "yep", "yup", "sure", "yes please", "go ahead", "go on", "why not", "of course", "please do", "do it", "sounds good",
            "oui", "ouais", "volontiers", "avec plaisir", "bien sur", "je veux bien", "vas y", "allez y", "pourquoi pas", "carrement",
        ],
        .okay: ["ok", "okay", "okey", "k", "alright", "all right", "d accord", "dac", "ca marche", "entendu", "tres bien", "fine", "got it", "compris"],
        .no: ["no", "nope", "nah", "no thanks", "not now", "non", "non merci", "pas besoin", "pas maintenant", "c est bon", "ca ira"],
        .thanks: [
            "thanks", "thank you", "thx", "ty", "cheers", "cool", "great", "nice", "perfect", "awesome", "super", "excellent", "amazing",
            "merci", "merci beaucoup", "parfait", "genial", "top", "nickel", "bye", "goodbye", "see you", "good night", "au revoir",
            "a plus", "a bientot", "bonne nuit", "bonne soiree", "bonne journee",
        ],
        .greeting: [
            "hello", "hi", "hey", "hiya", "yo", "good morning", "good afternoon", "good evening", "morning", "hello there", "hi there",
            "bonjour", "salut", "coucou", "bonsoir", "hey there", "how are you", "how are you doing", "how is it going", "hows it going",
            "how r u", "whats up", "sup", "ca va", "comment ca va", "comment vas tu", "comment allez vous", "tu vas bien",
            "vous allez bien", "quoi de neuf",
        ],
    ]
    /// Words that change nothing in a reply.
    private static let fillers: Set = ["please", "stp", "svp", "nuvia", "assistant", "very", "much", "so", "really", "lot", "a", "you", "toi", "vous", "and", "et"]

    /// Nil when the message says more than courtesy words.
    static func read(_ words: [String]) -> Reply? {
        let all = phrases.flatMap { reply, list in list.map { (reply, $0.split(separator: " ").map(String.init)) } }
            .sorted { $0.1.count > $1.1.count }
        var found: Set<Reply> = [], index = 0
        while index < words.count {
            if let (reply, phrase) = all.first(where: { Array(words[index...].prefix($0.1.count)) == $0.1 }) {
                found.insert(reply)
                index += phrase.count
            } else if fillers.contains(words[index]) {
                index += 1
            } else {
                return nil
            }
        }
        for reply in [Reply.yes, .okay, .no, .thanks, .greeting] where found.contains(reply) { return reply }
        return nil
    }
}
