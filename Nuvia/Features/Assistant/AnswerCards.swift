import NuviaCore
import SwiftUI

/// Values and suggestions below an answer, drawn from Nuvia's data and not from the model's words.
struct AnswerCardView: View {
    let card: AnswerCard
    /// When the answer was written; the values are from then.
    let date: Date
    let addFood: (PlannedFood) -> Void
    let addMeal: (MealIdea, Meal) -> Void

    var body: some View {
        switch card {
        case .day(let day): DayCard(day: day, date: date)
        case .period(let period): PeriodCard(period: period)
        case .ideas(let ideas, let meal):
            VStack(spacing: 10) {
                ForEach(ideas) { idea in
                    IdeaCard(idea: idea) { addMeal(idea, meal) }
                }
            }
        case .foods(let foods):
            VStack(spacing: 14) {
                ForEach(foods, id: \.self) { food in
                    Button { addFood(food) } label: { PlannedFoodRow(food: food, isButton: true) }
                        .buttonStyle(PressedScale())
                        .accessibilityHint("Opens the food. Nothing is added yet.")
                }
            }
            .surface(padding: 14)
        case .forecast(let forecast): ForecastCard(forecast: forecast)
        }
    }
}

/// Nuvia's weight estimate, with the assumptions it rests on.
private struct ForecastCard: View {
    let forecast: WeightForecast
    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Estimate for \(forecast.days) days").font(.headline)
                Text("Calculated by Nuvia").font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(forecast.isSteady ? String.app("About the same") : "≈ \(unit.signedText(forecast.likely))")
                    .font(.system(.title2, design: .rounded, weight: .semibold))
                Text("Likely between \(unit.signedText(forecast.low)) and \(unit.signedText(forecast.high))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .monospacedDigit()
            .accessibilityElement(children: .combine)
            VStack(spacing: 8) {
                row("Daily intake", "\(forecast.intake.wholeNumber) kcal")
                if forecast.basis == .measured {
                    row("Maintenance, measured", "~\(forecast.maintenance.wholeNumber) kcal")
                } else {
                    row("Maintenance, estimated", "~\(forecast.maintenance.wholeNumber) kcal")
                }
                row("Current weight", unit.text(forecast.startKilograms))
            }
            .font(.subheadline)
            Text("A rough estimate, not a promise. Real needs differ, and water moves the scale too.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .surface()
        .accessibilityIdentifier("forecastCard")
    }

    private func row(_ title: LocalizedStringKey, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

private struct DayCard: View {
    let day: AnswerCard.Day
    let date: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                title.font(.headline)
                Spacer(minLength: 8)
                if day.day == DayKey(date) {
                    // The day went on after the answer.
                    Text("as of \(date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: L10n.locale)))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if day.entries == 0 {
                Text("Nothing logged").foregroundStyle(.secondary)
            } else {
                CalorieLine(calories: day.facts.calories, target: day.goals?.calories)
                MacroBars(facts: day.facts, goals: day.goals)
            }
        }
        .surface()
    }

    private var title: Text { Text(day.day.noon(), format: .dateTime.weekday(.wide).day().month()) }
}

private struct PeriodCard: View {
    let period: AnswerCard.Period

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Average of \(period.days) days").font(.headline)
                Text("\(period.loggedDays) of \(period.days) days logged")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            CalorieLine(calories: period.average.calories, target: period.goals?.calories)
            MacroBars(facts: period.average, goals: period.goals)
        }
        .surface()
    }
}

private struct CalorieLine: View {
    let calories: Double
    let target: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(calories.wholeNumber)
                    .font(.system(.title2, design: .rounded, weight: .semibold))
                if let target { Text("/ \(target.wholeNumber) kcal").foregroundStyle(.secondary) } else { Text("kcal").foregroundStyle(.secondary) }
            }
            .monospacedDigit()
            .accessibilityElement(children: .combine)
            if let target, target > 0 { ProgressBar(fraction: calories / target, color: .brand) }
        }
    }
}

private struct IdeaCard: View {
    let idea: MealIdea
    let add: () -> Void

    var body: some View {
        let facts = idea.facts
        VStack(alignment: .leading, spacing: 14) {
            if let title = idea.title { Text(title).font(.headline) }
            ForEach(idea.foods, id: \.self) { PlannedFoodRow(food: $0, isButton: false) }
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(idea.foods.contains(where: \.isEstimate) ? "~" : "")\(facts.calories.wholeNumber) kcal")
                        .fontWeight(.semibold)
                    Text("Protein \(facts.protein.wholeNumber) g · Carbs \(facts.carbs.wholeNumber) g · Fat \(facts.fat.wholeNumber) g")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .monospacedDigit()
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                Button("Review and Add", systemImage: "plus", action: add)
                    .labelStyle(.iconOnly)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.onBrand)
                    .frame(width: 36, height: 36)
                    .background(Color.brand, in: .circle)
                    .contentShape(.circle.inset(by: -6))
                    .buttonStyle(PressedScale())
                    .accessibilityIdentifier("addIdea")
            }
        }
        .surface(padding: 14)
    }
}

private struct PlannedFoodRow: View {
    let food: PlannedFood
    let isButton: Bool

    var body: some View {
        let facts = food.facts
        HStack(spacing: 12) {
            FoodThumbnail(key: food.key)
            VStack(alignment: .leading, spacing: 2) {
                Text(food.name)
                    .multilineTextAlignment(.leading)
                Text(food.portion.text)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(food.isEstimate ? "~" : "")\(facts.calories.wholeNumber) kcal")
                if isButton {
                    Text("\(facts.protein.wholeNumber) g protein")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .monospacedDigit()
            .foregroundStyle(isButton ? .primary : .secondary)
            if isButton {
                Image(systemName: "plus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

extension PlannedFood {
    fileprivate var isEstimate: Bool { key.flatMap(FoodLibrary.food(id:))?.isEstimate == true }
}
