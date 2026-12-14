import Foundation

/// What the app draws below an answer. Made from stored data, never from the words of the model.
public enum AnswerCard: Codable, Hashable, Sendable {
    public struct Day: Codable, Hashable, Sendable {
        public var day: DayKey
        public var facts: NutritionFacts
        public var goals: DailyGoals?
        public var entries: Int
    }

    public struct Period: Codable, Hashable, Sendable {
        public var days: Int
        public var loggedDays: Int
        public var average: NutritionFacts
        public var goals: DailyGoals?
    }

    case day(Day)
    case period(Period)
    case ideas([MealIdea], Meal)
    case foods([PlannedFood])
}

/// Everything the model is told about the user's data for one question: finished results in plain
/// sentences, so that it has nothing to calculate and nothing to invent.
public struct FactSheet: Hashable, Sendable {
    public var lines: [String] = []
    public var cards: [AnswerCard] = []

    public var text: String { lines.joined(separator: "\n") }
}

public struct FactBuilder: Sendable {
    /// The foods that were found for a name in the question.
    public struct Found: Sendable {
        public var asked: String
        public var items: [FoodItem]

        public init(asked: String, items: [FoodItem]) {
            self.asked = asked
            self.items = items
        }
    }

    let question: AssistantQuestion
    let suggester: MealSuggester
    let found: [Found]
    let portionText: @Sendable (Portion) -> String

    private var snapshot: DiarySnapshot { suggester.snapshot }
    private var today: DayKey { snapshot.today }
    private var language: LibraryLanguage { suggester.language }

    /// `portionText` names a portion in the language of the answer.
    public init(
        question: AssistantQuestion, suggester: MealSuggester, found: [Found] = [],
        portionText: @escaping @Sendable (Portion) -> String
    ) {
        self.question = question
        self.suggester = suggester
        self.found = found
        self.portionText = portionText
    }

    public func sheet() -> FactSheet {
        var sheet = FactSheet()
        switch question.reading.kind {
        case .today:
            sheet.lines = balance() + meals(on: today)
            sheet.cards = [dayCard(today)]
        case .day:
            var day = today
            if case .day(let asked) = question.time { day = asked }
            sheet.lines = dayTotals(day) + meals(on: day)
            sheet.cards = [dayCard(day)]
        case .habits:
            var days = 30
            if case .period(let asked) = question.time { days = asked }
            let report = HabitReport(snapshot, days: days)
            sheet.lines = habits(report)
            if let average = report.average {
                sheet.cards = [
                    .period(.init(days: days, loggedDays: report.logged.count, average: average, goals: report.goals))
                ]
            }
        case .meal:
            let (lines, card) = ideas()
            sheet.lines = balance() + lines
            sheet.cards = card.map { [$0] } ?? []
        case .alternative:
            let (lines, cards) = alternatives()
            sheet.lines = lines
            sheet.cards = cards
        case .food:
            sheet.lines = foods() + balance()
            let items = found.compactMap(\.items.first).map { PlannedFood($0) }
            sheet.cards = items.isEmpty ? [] : [.foods(items)]
        case .knowledge, .medical, .other:
            // A food that is mentioned in passing still has its stored values.
            sheet.lines = balance() + (found.contains { !$0.items.isEmpty } ? foods() : [])
        }
        sheet.lines += person()
        if language == .french {
            // French has a space before a colon, and the model copies what it reads.
            sheet.lines = sheet.lines.map { $0.replacingOccurrences(of: #"(\S): "#, with: "$1 : ", options: .regularExpression) }
        }
        return sheet
    }

    // MARK: Days

    private func dayCard(_ day: DayKey) -> AnswerCard {
        let entries = snapshot.entries(on: day)
        return .day(.init(day: day, facts: entries.map(\.facts).total(), goals: snapshot.goals(on: day), entries: entries.count))
    }

    /// Today's values and what is left.
    private func balance() -> [String] {
        let entries = snapshot.entries(on: today)
        let title = t("TODAY", "AUJOURD’HUI") + " (\(today.text(in: language)), \(snapshot.hour) h)"
        guard let goals = snapshot.goals(on: today) else {
            return [title] + (entries.isEmpty ? [nothingLogged] : totals(entries.map(\.facts))) + [t("No daily target is set.", "Aucun objectif quotidien n’est défini.")]
        }
        let eaten = entries.map(\.facts).total()
        var lines = [title]
        if entries.isEmpty { lines.append(t("Nothing is logged today yet.", "Rien n’est encore noté aujourd’hui.")) }
        lines.append(against(t("Calories", "Calories"), eaten.calories, goals.calories, "kcal", hasRoom: true))
        lines.append(against(t("Protein", "Protéines"), eaten.protein, goals.protein, "g", hasRoom: false))
        lines.append(against(t("Carbs", "Glucides"), eaten.carbs, goals.carbs, "g", hasRoom: true))
        lines.append(against(t("Fat", "Lipides"), eaten.fat, goals.fat, "g", hasRoom: true))
        lines += fiber(entries.map(\.facts), target: goals.fiber)
        return lines
    }

    /// Another day, which is over: what was eaten against its target.
    private func dayTotals(_ day: DayKey) -> [String] {
        let entries = snapshot.entries(on: day)
        guard !entries.isEmpty else { return [day.text(in: language).uppercased(), nothingLogged] }
        var lines = [day.text(in: language).uppercased()]
        guard let goals = snapshot.goals(on: day) else { return lines + totals(entries.map(\.facts)) }
        let eaten = entries.map(\.facts).total()
        for (name, value, target, unit) in [
            (t("Calories", "Calories"), eaten.calories, goals.calories, "kcal"), (t("Protein", "Protéines"), eaten.protein, goals.protein, "g"),
            (t("Carbs", "Glucides"), eaten.carbs, goals.carbs, "g"), (t("Fat", "Lipides"), eaten.fat, goals.fat, "g"),
        ] {
            lines.append("\(name): \(n(value)) \(unit), \(t("target", "objectif")) \(n(target)) \(unit) (\(compared(value, target, unit)))")
        }
        lines += fiber(entries.map(\.facts), target: goals.fiber)
        if eaten.calories < AdaptiveEnergy.incompleteBelow { lines.append(maybeIncomplete) }
        return lines
    }

    private var nothingLogged: String {
        t(
            "Nothing is logged for this day. What was eaten is unknown.",
            "Rien n’est noté pour ce jour. Ce qui a été mangé est inconnu.")
    }

    private var maybeIncomplete: String {
        t("Very little is logged, so the day may be incomplete.", "Très peu est noté : la journée est peut-être incomplète.")
    }

    private func totals(_ facts: [NutritionFacts]) -> [String] {
        let sum = facts.total()
        return [
            t("Eaten", "Mangé") + ": \(n(sum.calories)) kcal, \(t("protein", "protéines")) \(n(sum.protein)) g, \(t("carbs", "glucides")) \(n(sum.carbs)) g, \(t("fat", "lipides")) \(n(sum.fat)) g"
        ] + fiber(facts, target: nil)
    }

    /// "Protein: 62 g eaten of 120 g, 58 g left"
    private func against(_ name: String, _ value: Double, _ target: Double, _ unit: String, hasRoom: Bool) -> String {
        let left = target.rounded() - value.rounded()
        let state = left > 0
            ? (hasRoom ? t("\(n(left)) \(unit) left", "il reste \(n(left)) \(unit)") : t("\(n(left)) \(unit) still missing", "il manque encore \(n(left)) \(unit)"))
            : left == 0 ? t("target reached", "objectif atteint")
            : hasRoom ? t("\(n(-left)) \(unit) above the target", "\(n(-left)) \(unit) au-dessus de l’objectif")
            : t("target reached, \(n(-left)) \(unit) more", "objectif atteint, \(n(-left)) \(unit) de plus")
        return "\(name): \(t("\(n(value)) \(unit) eaten of \(n(target)) \(unit)", "\(n(value)) \(unit) mangés sur \(n(target)) \(unit)")), \(state)"
    }

    private func compared(_ value: Double, _ target: Double, _ unit: String) -> String {
        let difference = value.rounded() - target.rounded()
        if abs(difference) <= target * 0.03 { return t("on target", "conforme à l’objectif") }
        return difference > 0
            ? t("\(n(difference)) \(unit) above", "\(n(difference)) \(unit) au-dessus")
            : t("\(n(-difference)) \(unit) below", "\(n(-difference)) \(unit) en dessous")
    }

    private func fiber(_ facts: [NutritionFacts], target: Double?) -> [String] {
        let name = t("Fiber", "Fibres")
        guard !facts.isEmpty else { return [] }
        guard let fiber = facts.total().fiber else { return ["\(name): \(t("unknown for these foods", "inconnues pour ces aliments"))"] }
        let isPartial = facts.contains { $0.fiber == nil && $0.calories >= 1 }
        let goal = target.map { t(" of \(n($0)) g", " sur \(n($0)) g") } ?? ""
        let note = isPartial ? t(" (at least, some foods have no fiber value)", " (au moins, certains aliments n’ont pas de valeur)") : ""
        return ["\(name): \(n(fiber)) g\(goal)\(note)"]
    }

    /// The foods of a day, by meal.
    private func meals(on day: DayKey) -> [String] {
        let entries = snapshot.entries(on: day)
        guard !entries.isEmpty else { return [] }
        return Meal.allCases.compactMap { meal in
            let eaten = entries.filter { $0.meal == meal }
            guard !eaten.isEmpty else { return nil }
            // Long lists would fill the short memory of the model.
            let shown = eaten.prefix(8).map { "\($0.name) (\($0.amount), \(n($0.facts.calories)) kcal, \(n($0.facts.protein)) g \(t("protein", "protéines")))" }
            let rest = eaten.count > shown.count ? t(" and \(eaten.count - shown.count) more", " et \(eaten.count - shown.count) autres") : ""
            return "\(name(meal)), \(n(eaten.map(\.facts.calories).reduce(0, +))) kcal: \(shown.joined(separator: "; "))\(rest)"
        }
    }

    // MARK: Habits

    private func habits(_ report: HabitReport) -> [String] {
        var lines = [
            t("LAST \(report.length) DAYS", "\(report.length) DERNIERS JOURS")
                + " (\(report.first.text(in: language)) – \(report.last.text(in: language)), \(t("today not included", "sans aujourd’hui")))"
        ]
        guard let average = report.average else {
            return lines + [t("Nothing is logged in these days, so nothing can be said about them.", "Rien n’est noté pendant ces jours : on ne peut rien en dire.")]
        }
        let count = report.logged.count
        lines.append(t("Logged: \(count) of \(report.length) days", "Jours notés : \(count) sur \(report.length)"))
        if report.isThin {
            lines.append(t("Few days are logged, so conclusions are uncertain.", "Peu de jours sont notés : les conclusions sont incertaines."))
        }
        let perDay = t("Average per logged day", "Moyenne par jour noté")
        if let goals = report.goals {
            lines.append("\(perDay): \(n(average.calories)) kcal, \(t("target", "objectif")) \(n(goals.calories)) kcal (\(compared(average.calories, goals.calories, "kcal")))")
            lines.append("\(t("Protein", "Protéines")): \(n(average.protein)) g, \(t("target", "objectif")) \(n(goals.protein)) g (\(compared(average.protein, goals.protein, "g")))")
            lines.append("\(t("Carbs", "Glucides")): \(n(average.carbs)) g, \(t("target", "objectif")) \(n(goals.carbs)) g")
            lines.append("\(t("Fat", "Lipides")): \(n(average.fat)) g, \(t("target", "objectif")) \(n(goals.fat)) g (\(compared(average.fat, goals.fat, "g")))")
            if let fiber = average.fiber {
                lines.append("\(t("Fiber", "Fibres")): \(n(fiber)) g, \(t("target", "objectif")) \(n(goals.fiber ?? DailyGoals.adequateFiber)) g")
            }
            lines.append(
                t(
                    "Days clearly above the calorie target: \(report.daysAbove.count) of \(report.judgedDays). Clearly below: \(report.daysBelow.count). Protein target reached: \(report.proteinDays).",
                    "Jours nettement au-dessus de l’objectif calorique : \(report.daysAbove.count) sur \(report.judgedDays). Nettement en dessous : \(report.daysBelow.count). Objectif de protéines atteint : \(report.proteinDays)."))
        } else {
            lines.append("\(perDay): \(n(average.calories)) kcal, \(t("protein", "protéines")) \(n(average.protein)) g, \(t("carbs", "glucides")) \(n(average.carbs)) g, \(t("fat", "lipides")) \(n(average.fat)) g")
        }
        if !report.highest.isEmpty {
            lines.append(t("Highest days", "Jours les plus riches") + ": " + report.highest.map(dayAmount).joined(separator: ", "))
        }
        if let lowest = report.lowest { lines.append(t("Lowest day", "Jour le plus bas") + ": " + dayAmount(lowest)) }
        if let weekend = report.weekend {
            lines.append(
                t(
                    "Weekend days: \(n(weekend.weekend)) kcal on average, other days: \(n(weekend.weekdays)) kcal",
                    "Week-end : \(n(weekend.weekend)) kcal en moyenne, autres jours : \(n(weekend.weekdays)) kcal"))
        }
        if !report.shares.isEmpty {
            lines.append(t("Calories by meal", "Calories par repas") + ": " + report.shares.map { "\(name($0.meal)) \(n($0.share * 100)) %" }.joined(separator: ", "))
        }
        if !report.frequentFoods.isEmpty {
            lines.append(t("Often eaten", "Souvent mangé") + ": " + report.frequentFoods.map { "\($0.name) (\($0.count)×)" }.joined(separator: ", "))
        }
        if let before = report.before {
            let change = average.calories.rounded() - before.facts.calories.rounded()
            let protein = average.protein.rounded() - before.facts.protein.rounded()
            lines.append(
                t("Compared with the \(report.length) days before", "Par rapport aux \(report.length) jours précédents")
                    + " (\(t("\(before.days) logged", "\(before.days) notés"))): \(signed(change)) kcal, \(signed(protein)) g \(t("protein", "protéines")) \(t("a day", "par jour"))")
        }
        if !report.incomplete.isEmpty {
            lines.append(
                t("Days with very little logged, possibly incomplete", "Jours avec très peu de notes, peut-être incomplets")
                    + ": " + report.incomplete.prefix(3).map(dayAmount).joined(separator: ", "))
        }
        let findings = report.findings.map(text)
        lines.append(
            t("Stands out most", "Ce qui ressort le plus") + ": "
                + (findings.isEmpty ? t("nothing, the averages are close to the targets", "rien, les moyennes sont proches des objectifs") : findings.joined(separator: "; ")))
        return lines
    }

    private func dayAmount(_ day: HabitReport.Day) -> String { "\(day.day.text(in: language)) (\(n(day.facts.calories)) kcal)" }

    private func text(_ finding: HabitReport.Finding) -> String {
        switch finding {
        case .lowProtein: t("protein is too low", "trop peu de protéines")
        case .lowFiber: t("fiber is too low", "trop peu de fibres")
        case .highFat: t("fat is high", "lipides élevés")
        case .highCalories: t("calories are above the target", "calories au-dessus de l’objectif")
        case .lowCalories: t("calories are far below the target", "calories bien en dessous de l’objectif")
        }
    }

    // MARK: Meals and foods

    private func ideas() -> ([String], AnswerCard?) {
        let reading = question.reading
        let meal = reading.meal ?? StarterQuestion.nextMeal(hour: snapshot.hour)
        let budget = suggester.budget(for: meal, requested: question.calories)
        let keys = Set(found.flatMap { $0.items.map(\.id) })
        var lines = [t("IDEAS FOR", "IDÉES POUR") + " \(name(meal).uppercased())"]
        if budget.isDayFull {
            lines.append(
                t(
                    "The calorie target is nearly or already reached. A light meal is still fine, skipping it is not needed.",
                    "L’objectif calorique est presque ou déjà atteint. Un repas léger reste possible, inutile de le sauter."))
        } else {
            lines.append(
                t("Room for this meal: up to \(n(budget.calories)) kcal", "Place pour ce repas : jusqu’à \(n(budget.calories)) kcal")
                    + (budget.isRequested ? t(" (asked for)", " (demandé)") : ""))
        }
        var ideas = suggester.ideas(
            for: meal, budget: budget, wish: reading.wish, wanted: keys, without: reading.without, excluding: question.alreadySuggested)
        if ideas.isEmpty, !keys.isEmpty {
            lines.append(
                t(
                    "Nuvia has no meal with \(found.map(\.asked).joined(separator: ", ")) that fits. Other ideas:",
                    "Nuvia n’a pas de repas avec \(found.map(\.asked).joined(separator: ", ")) qui convient. Autres idées :"))
            ideas = suggester.ideas(
                for: meal, budget: budget, wish: reading.wish, without: reading.without, excluding: question.alreadySuggested)
        }
        for missing in found where missing.items.isEmpty { lines.append(notFound(missing.asked)) }
        guard !ideas.isEmpty else {
            return (lines + [t("Nuvia found no further meal that fits.", "Nuvia n’a pas trouvé d’autre repas qui convient.")], nil)
        }
        lines += ideas.enumerated().map { index, idea in
            let foods = idea.foods.map { "\($0.name) (\(portionText($0.portion)))" }.joined(separator: " + ")
            return "\(index + 1). \(idea.title.map { "\($0): " } ?? "")\(foods): \(values(idea.facts))"
        }
        lines.append(t("The app shows these ideas as cards below the answer.", "L’app affiche ces idées sous la réponse."))
        return (lines, .ideas(ideas, meal))
    }

    private func foods() -> [String] {
        guard !found.isEmpty else {
            return [t("The question names no food that Nuvia could look up.", "La question ne nomme aucun aliment à chercher dans Nuvia.")]
        }
        return [t("FOODS STORED IN NUVIA", "ALIMENTS ENREGISTRÉS DANS NUVIA")]
            + found.flatMap { found in
                found.items.isEmpty ? [notFound(found.asked)] : found.items.prefix(3).map { line($0) }
            }
    }

    private func notFound(_ name: String) -> String {
        t("\(name): not in Nuvia, values unknown", "\(name) : absent de Nuvia, valeurs inconnues")
    }

    private func line(_ item: FoodItem) -> String {
        let food = PlannedFood(item)
        var text = "\(item.name), \(portionText(food.portion)): \(values(food.facts))"
        if item.basis != .perServing, food.portion.baseAmount != 100 {
            text += "; \(item.basis == .per100g ? "100 g" : "100 ml"): \(n(item.facts.calories)) kcal, \(n(item.facts.protein)) g \(t("protein", "protéines"))"
        }
        return text + " [\(source(item))]"
    }

    private func source(_ item: FoodItem) -> String {
        switch item.source {
        case .builtIn:
            FoodLibrary.food(id: item.id)?.isEstimate == false
                ? t("food table", "table de composition") : t("estimate for a typical recipe", "estimation pour une recette typique")
        case .custom: t("the user’s own food", "aliment de l’utilisateur")
        case .recipe: t("the user’s recipe", "recette de l’utilisateur")
        case .product: t("product label", "étiquette du produit")
        case .logged: t("from the diary", "du journal")
        }
    }

    private func alternatives() -> ([String], [AnswerCard]) {
        let wish = question.reading.wish
        // Without a name, the meal eaten last is meant.
        let entries = snapshot.entries(on: today)
        let last = entries.last.map { last in entries.filter { $0.meal == last.meal } } ?? []
        var asked = found
        var lines: [String] = []
        if asked.isEmpty {
            guard let largest = last.max(by: { $0.facts.calories < $1.facts.calories }) else {
                return ([t("The question names no food, and nothing is logged today.", "La question ne nomme aucun aliment, et rien n’est noté aujourd’hui.")], [])
            }
            lines.append(t("LAST MEAL", "DERNIER REPAS") + ": " + last.map { "\($0.name) (\(n($0.facts.calories)) kcal)" }.joined(separator: "; "))
            lines.append(t("Most calories in it", "Le plus calorique") + ": \(largest.name)")
            let item = largest.foodKey.flatMap { FoodLibrary.food(id: $0)?.item(in: language) }
            asked = [Found(asked: largest.name, items: item.map { [$0] } ?? FoodLookup.candidates(largest.name, found: [], language: language))]
        }
        var cards: [AnswerCard] = []
        for food in asked.prefix(2) {
            guard let item = food.items.first else { lines.append(notFound(food.asked)); continue }
            lines.append(line(item))
            let id = FoodLibrary.food(id: item.id) != nil
                ? item.id : FoodLookup.candidates(item.name, found: [], language: language).first?.id
            guard let id else { continue }
            let parts = FoodAlternatives.contributors(to: id, language: language)
            if !parts.isEmpty {
                lines.append(
                    t("Most calories per serving come from", "Par portion, l’essentiel des calories vient de") + ": "
                        + parts.map { "\($0.name) (\(n($0.grams)) g, \(n($0.calories)) kcal)" }.joined(separator: ", "))
            }
            if wish == nil || wish == .fewerCalories || wish == .lessFat, let lighter = FoodAlternatives.lighter(id, language: language) {
                lines.append(
                    t(
                        "Lighter version, calculated: half the \(lighter.ingredient) (\(n(lighter.gramsAfter)) g instead of \(n(lighter.gramsBefore)) g) gives \(n(lighter.after.calories)) kcal instead of \(n(lighter.before.calories)) kcal",
                        "Version plus légère, calculée : moitié moins de \(lighter.ingredient) (\(n(lighter.gramsAfter)) g au lieu de \(n(lighter.gramsBefore)) g) donne \(n(lighter.after.calories)) kcal au lieu de \(n(lighter.before.calories)) kcal"))
            }
            let others = FoodAlternatives.find(for: id, wish: wish, preferences: suggester.preferences, language: language)
            if others.isEmpty {
                lines.append(t("Nuvia has no clearly better food of the same kind.", "Nuvia n’a pas d’aliment du même type nettement meilleur."))
            } else {
                lines.append(t("Alternatives stored in Nuvia:", "Alternatives enregistrées dans Nuvia :"))
                lines += others.map { "- \($0.name), \(portionText($0.portion)): \(values($0.facts))" }
                cards.append(.foods(others))
            }
        }
        return (lines, cards)
    }

    // MARK: The person

    private func person() -> [String] {
        var lines: [String] = []
        if let profile = snapshot.profile, let kilograms = snapshot.kilograms {
            let goal = switch profile.objective {
            case .lose: t("lose weight", "perdre du poids")
            case .maintain: t("keep the weight", "garder son poids")
            case .gain: t("gain weight", "prendre du poids")
            }
            let target = profile.targetKilograms.map { t(", target \(decimal($0)) kg", ", cible \(decimal($0)) kg") } ?? ""
            lines.append(t("Goal of the user", "But de l’utilisateur") + ": \(goal), \(t("now", "actuellement")) \(decimal(kilograms)) kg\(target)")
        }
        let preferences = suggester.preferences
        var habits: [String] = []
        switch preferences.diet {
        case .everything: break
        case .pescatarian: habits.append(t("no meat", "pas de viande"))
        case .vegetarian: habits.append(t("vegetarian", "végétarien"))
        case .vegan: habits.append(t("vegan", "végétalien"))
        }
        if preferences.avoidsPork { habits.append(t("no pork", "pas de porc")) }
        if preferences.avoidsAlcohol { habits.append(t("no alcohol", "pas d’alcool")) }
        habits += preferences.avoidedFoods.prefix(10).map { t("no \($0)", "pas de \($0)") }
        if !habits.isEmpty { lines.append(t("Eats", "Alimentation") + ": " + habits.joined(separator: ", ")) }
        if let caution { lines.append(caution) }
        return lines
    }

    /// Who should not be encouraged to eat less, decided by the same rules as the profile.
    private var caution: String? {
        guard let plan = snapshot.plan else { return nil }
        if plan.limits.contains(.minor) {
            return t("The user is under 18: never advise eating less or losing weight.", "L’utilisateur a moins de 18 ans : ne jamais conseiller de manger moins ou de maigrir.")
        }
        if plan.limits.contains(.underweight) {
            return t("The user is underweight: never advise eating less or losing weight.", "L’utilisateur est en sous-poids : ne jamais conseiller de manger moins ou de maigrir.")
        }
        if let goals = snapshot.goals(on: today), goals.calories < plan.minimum {
            return t(
                "The calorie target is below the minimum Nuvia recommends (\(n(plan.minimum)) kcal): never advise eating less.",
                "L’objectif calorique est inférieur au minimum conseillé par Nuvia (\(n(plan.minimum)) kcal) : ne jamais conseiller de manger moins.")
        }
        return nil
    }

    // MARK: Writing

    private func t(_ english: String, _ french: String) -> String { language == .french ? french : english }

    private func name(_ meal: Meal) -> String {
        switch meal {
        case .breakfast: t("Breakfast", "Petit-déjeuner")
        case .lunch: t("Lunch", "Déjeuner")
        case .dinner: t("Dinner", "Dîner")
        case .snacks: t("Snack", "Collation")
        }
    }

    private func values(_ facts: NutritionFacts) -> String {
        var text = "\(n(facts.calories)) kcal, \(t("protein", "protéines")) \(n(facts.protein)) g, \(t("carbs", "glucides")) \(n(facts.carbs)) g, \(t("fat", "lipides")) \(n(facts.fat)) g"
        if let fiber = facts.fiber { text += ", \(t("fiber", "fibres")) \(n(fiber)) g" }
        return text
    }

    /// Whole, without separators that a model could misread.
    private func n(_ value: Double) -> String { String(Int(value.rounded())) }
    private func signed(_ value: Double) -> String { value > 0 ? "+\(n(value))" : value < 0 ? "−\(n(-value))" : "0" }

    private func decimal(_ value: Double) -> String {
        let tenths = Int((value * 10).rounded())
        return tenths % 10 == 0 ? String(tenths / 10) : "\(tenths / 10)\(language == .french ? "," : ".")\(tenths % 10)"
    }
}
