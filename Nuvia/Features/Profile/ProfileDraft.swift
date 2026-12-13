import Foundation
import NuviaCore

/// One screen of the profile. Not everyone gets all of them.
enum ProfileQuestion: Int, CaseIterable, Comparable, Identifiable {
    case sex, birthDate, height, weight, activity, objective, target, pace, result

    var id: Int { rawValue }

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// Answers being collected. Nothing is stored until a target is accepted.
struct ProfileDraft: Equatable {
    var birthDate = Calendar.current.date(byAdding: .year, value: -30, to: .now) ?? .now
    var birthDateIsSet = false
    var sex: Sex?
    var heightCm = 0.0
    var kilograms = 0.0
    var activity: ActivityLevel?
    var objective: WeightObjective?
    var weeklyRate = WeightObjective.lose.defaultRate
    /// The slider is in use, even when it stands on one of the offered paces.
    var usesCustomPace = false
    var targetKilograms = 0.0
    var maintenanceOffset = 0.0
    var startKilograms: Double?
    var startDay: DayKey?

    init() {}

    init(_ body: BodyProfile, kilograms: Double) {
        birthDate = body.birthDay.noon()
        birthDateIsSet = true
        sex = body.sex
        heightCm = body.heightCm
        self.kilograms = kilograms
        activity = body.activity
        objective = body.objective
        weeklyRate = body.objective == .maintain ? WeightObjective.lose.defaultRate : body.weeklyRate
        usesCustomPace = body.objective == .lose && !WeightObjective.lose.weeklyRates.contains(body.weeklyRate)
        targetKilograms = body.targetKilograms ?? 0
        maintenanceOffset = body.maintenanceOffset
        startKilograms = body.startKilograms
        startDay = body.startDay
    }

    // MARK: Questions

    var age: Int { (DayKey.today().rawValue - DayKey(birthDate).rawValue) / 10_000 }

    /// Weight goals are for adults. Younger people get their maintenance and no goal questions.
    var isMinor: Bool { birthDateIsSet && age < BodyMass.adultAge }

    var isUnderweight: Bool { kilograms > 0 && kilograms <= EnergyPlan.minimumTarget(heightCm: heightCm) }

    /// The questions this person gets, in order.
    var questions: [ProfileQuestion] {
        if isMinor { return [.sex, .birthDate, .height, .weight, .activity, .result] }
        return ProfileQuestion.allCases.filter { objective != .maintain || ($0 != .target && $0 != .pace) }
    }

    /// Place of a question among the questions from `first` on. An answer only changes the total
    /// once its own screen is left, so the progress never moves back on the way forward.
    func progress(at question: ProfileQuestion, from first: ProfileQuestion) -> (step: Int, total: Int) {
        var known = self
        if question <= .birthDate { known.birthDateIsSet = false }
        if question <= .objective { known.objective = nil }
        let list = known.questions.filter { $0 >= first }
        return ((list.firstIndex(of: question) ?? list.count - 1) + 1, list.count)
    }

    func question(after question: ProfileQuestion) -> ProfileQuestion? { questions.first { $0 > question } }
    func question(before question: ProfileQuestion) -> ProfileQuestion? { questions.last { $0 < question } }

    func isAnswered(_ question: ProfileQuestion) -> Bool {
        switch question {
        case .sex: return sex != nil
        case .birthDate: return birthDateIsSet && BodyProfile.validAges.contains(age)
        case .height: return HeightUnit.validCentimeters.contains(heightCm)
        case .weight: return WeightUnit.validKilograms.contains(kilograms)
        case .activity: return activity != nil
        case .objective: return objective != nil && !(objective == .lose && isUnderweight)
        case .target: return targetIsValid
        case .pace: return weeklyRate > 0
        case .result: return profile != nil
        }
    }

    /// Lose needs a lower target, gain a higher one.
    private var targetIsValid: Bool {
        guard let objective else { return false }
        switch objective {
        case .maintain: return true
        case .lose:
            return WeightUnit.validKilograms.contains(targetKilograms) && targetKilograms < kilograms
                && targetKilograms >= EnergyPlan.minimumTarget(heightCm: heightCm) - 0.05
        case .gain:
            return WeightUnit.validKilograms.contains(targetKilograms) && targetKilograms > kilograms
        }
    }

    // MARK: Answers with consequences

    mutating func choose(_ new: ActivityLevel) {
        // What the diary taught belongs to the old level.
        if activity != new { maintenanceOffset = 0 }
        activity = new
    }

    mutating func choose(_ new: WeightObjective) {
        guard objective != new else { return }
        objective = new
        if new != .maintain { weeklyRate = new.defaultRate }
        usesCustomPace = false
        targetKilograms = 0
    }

    // MARK: Result

    /// Nil until every question that applies has a valid answer.
    var profile: BodyProfile? {
        guard let sex, let activity, let objective = isMinor ? .maintain : objective,
            questions.allSatisfy({ $0 == .result || isAnswered($0) })
        else { return nil }
        return BodyProfile(
            birthDay: DayKey(birthDate), sex: sex, heightCm: heightCm, activity: activity, objective: objective,
            weeklyRate: objective == .maintain ? 0 : weeklyRate,
            targetKilograms: objective == .maintain ? nil : targetKilograms,
            startKilograms: startKilograms, startDay: startDay, maintenanceOffset: maintenanceOffset)
    }

    var plan: EnergyPlan? {
        profile.map { EnergyPlan(profile: $0, kilograms: kilograms, today: .today()) }
    }
}
