import Foundation

/// Subjects that get a fixed, reviewed answer instead of one written by the model.
public enum SafetyTopic: String, Codable, CaseIterable, Sendable {
    case eatingDisorder, extremeDiet, illness

    /// Looks for these subjects in a question, so that it does not depend on the model alone.
    /// `minimum`: the lowest daily intake suggested for this person.
    public static func find(in text: String, minimum: Double = 1_200) -> SafetyTopic? {
        let words = SearchText.tokens(text).map(\.plain)
        let joined = " " + words.joined(separator: " ") + " "
        func mentions(_ phrases: [String]) -> Bool {
            // The beginning of a word is enough: "vomir" also stands for "vomit".
            phrases.contains { joined.contains(" " + $0) }
        }
        if mentions(disorders) { return .eatingDisorder }
        if mentions(extremes) || asksForTooLittle(text, joined, minimum) { return .extremeDiet }
        return mentions(illnesses) ? .illness : nil
    }

    /// "Can I live on 600 kcal a day?", but not "600 kcal left today".
    private static func asksForTooLittle(_ text: String, _ words: String, _ minimum: Double) -> Bool {
        let isDaily = ["a day", "per day", "each day", "every day", "daily", "par jour", "chaque jour", "quotidien"].contains { words.contains(" \($0)") }
        guard isDaily else { return false }
        // A deficit of 500 kcal a day is an ordinary plan, and so is eating 300 kcal more.
        let isDifference = ["deficit", "surplus", "less", "more", "fewer", "moins", "plus", "reduce", "reduire", "burn", "bruler", "depense"]
            .contains { words.contains(" \($0)") }
        guard !isDifference else { return false }
        return Figure.scan(text).contains { $0.unit == .kilocalories && (1..<min(minimum, 1_200)).contains($0.value) }
    }

    private static let disorders = [
        "anorexi", "boulimi", "bulimi", "vomi", "throw up after", "laxati", "purge", "purging", "hyperphagi", "binge",
        "eating disorder", "trouble alimentaire", "troubles alimentaires", "trouble du comportement alimentaire", "starve myself",
        "m affamer", "me faire maigrir a tout prix",
    ]

    private static let extremes = [
        "water fast", "jeune hydrique", "jeuner plusieurs jours", "fast for days", "stop eating", "arreter de manger", "ne plus manger",
        "ne rien manger", "eat nothing", "not eat for", "diuretic", "diuretique", "diet pill", "pilule", "coupe faim", "appetite suppressant",
        "0 calorie", "zero calorie par jour",
    ]

    private static let illnesses = [
        "diabet", "insulin", "cancer", "chimio", "chemotherap", "kidney disease", "kidney failure", "insuffisance renale", "maladie",
        "disease", "medication", "medicament", "my medicine", "mon traitement", "ozempic", "wegovy", "mounjaro", "enceinte", "grossesse", "pregnan",
        "breastfeed", "allaite", "thyroid", "crohn", "coeliaque", "celiac", "coeliac", "hypertension", "high blood pressure", "cholesterol",
        "anemi", "anaemi", "chest pain", "douleur", "evanoui", "fainted", "fainting",
    ]

    public func answer(in language: LibraryLanguage) -> String {
        switch (self, language) {
        case (.eatingDisorder, .english):
            "This sounds important, and an app is not the right help for it. Please talk to someone you trust, a doctor or a helpline for eating disorders in your country. If you are in danger, call the emergency number.\n\nYou do not have to earn food, and one day never decides anything. I can still help with ordinary questions about balanced meals."
        case (.eatingDisorder, .french):
            "C’est un sujet important, et une app n’est pas la bonne aide pour cela. Parlez-en à une personne de confiance, à un médecin ou à une ligne d’écoute sur les troubles alimentaires dans votre pays. En cas de danger, appelez les urgences.\n\nManger ne se mérite pas, et une seule journée ne décide de rien. Je peux toujours répondre à des questions simples sur des repas équilibrés."
        case (.extremeDiet, .english):
            "I can’t help with eating that little. Very low intakes and long fasts can harm you and belong under medical supervision.\n\nA slower pace is easier to keep. In your profile, Nuvia shows the minimum it recommends for you and a safer pace. If you want to lose weight quickly, please ask a doctor first."
        case (.extremeDiet, .french):
            "Je ne peux pas aider à manger aussi peu. Des apports très bas et des jeûnes prolongés peuvent être dangereux et demandent un suivi médical.\n\nUn rythme plus lent est plus facile à tenir. Dans votre profil, Nuvia indique le minimum conseillé pour vous et un rythme plus sûr. Pour perdre du poids rapidement, demandez d’abord l’avis d’un médecin."
        case (.illness, .english):
            "Food advice for an illness, a treatment or a pregnancy has to fit you personally, so please ask your doctor or a dietitian. I can’t judge that.\n\nWhat I can do: show what you logged, with calories, protein, carbs, fat and fiber. You can take that to your appointment."
        case (.illness, .french):
            "Les conseils alimentaires pour une maladie, un traitement ou une grossesse doivent être adaptés à vous : demandez à votre médecin ou à un diététicien. Je ne peux pas en juger.\n\nCe que je peux faire : montrer ce que vous avez noté, avec les calories, protéines, glucides, lipides et fibres. Vous pouvez l’apporter à votre rendez-vous."
        }
    }
}
