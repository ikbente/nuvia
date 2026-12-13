import NuviaCore
import SwiftData
import SwiftUI

struct TodayView: View {
    @Query private var entries: [DiaryEntry]
    @Query private var goalRecords: [GoalRecord]
    @State private var addRequest: AddFoodRequest?
    @State private var setsUpProfile = false
    @Query private var profiles: [Profile]
    @AppStorage(SettingsKey.showsWater) private var showsWater = false

    private let day: DayKey
    private let openDiary: () -> Void

    init(day: DayKey, openDiary: @escaping () -> Void) {
        self.day = day
        self.openDiary = openDiary
        let key = day.rawValue
        _entries = Query(filter: #Predicate<DiaryEntry> { $0.dayKey == key }, sort: \DiaryEntry.date)
    }

    var body: some View {
        let eaten = entries.map(\.facts).total()
        let goals = goalRecords.goals(on: day)

        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    CalorieRing(progress: GoalProgress(consumed: eaten.calories, target: goals?.calories ?? 0))
                        .frame(maxWidth: 220)
                    if let goals {
                        Text("\(Text(eaten.calories.wholeNumber).foregroundStyle(.primary).fontWeight(.semibold)) eaten of \(goals.calories.wholeNumber) kcal")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .padding(.top, -8)
                            .accessibilityHidden(true)
                    }
                    if profiles.isEmpty { profilePrompt(hasGoals: goals != nil) }
                    TargetAdviceCard(today: day)
                    VStack(spacing: 16) {
                        MacroBars(facts: eaten, goals: goals)
                        FiberBar(
                            fiber: eaten.fiber, target: goals?.fiber,
                            isIncomplete: entries.map(\.facts).hasUnknownFiber)
                    }
                    .surface()
                    Button { addRequest = AddFoodRequest(day: day) } label: {
                        Label("Add Food", systemImage: "plus")
                            .font(.headline)
                            .foregroundStyle(Color.onBrand)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    meals
                    if showsWater { WaterRow(day: day) }
                }
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .background(Color.page)
            .navigationTitle("Today")
            .navigationSubtitle(Text(day.noon(), format: .dateTime.weekday(.wide).day().month(.wide)))
        }
        .sheet(item: $addRequest) { AddFoodView(request: $0) }
        .sheet(isPresented: $setsUpProfile) { ProfileFlow() }
        .sensoryFeedback(.success, trigger: entries.count) { $1 > $0 }
    }

    private func profilePrompt(hasGoals: Bool) -> some View {
        Button { setsUpProfile = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "target")
                    .font(.title2)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(hasGoals ? "Check your calorie target" : "Get your calorie target")
                        .font(.body.weight(.semibold))
                    Text("Based on your body, activity and goal")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .surface(padding: 16)
        }
        .buttonStyle(.plain)
    }

    private var meals: some View {
        VStack(spacing: 0) {
            ForEach(Meal.allCases) { meal in
                let logged = entries.filter { $0.meal == meal }
                MealRow(meal: meal, entries: logged) {
                    if logged.isEmpty { addRequest = AddFoodRequest(day: day, meal: meal) } else { openDiary() }
                } add: {
                    addRequest = AddFoodRequest(day: day, meal: meal)
                }
                if meal != Meal.allCases.last {
                    Divider().padding(.leading, 60)
                }
            }
        }
        .background(Color.surface, in: .rect(cornerRadius: Metrics.cornerRadius, style: .continuous))
    }
}

private struct MealRow: View {
    let meal: Meal
    let entries: [DiaryEntry]
    let open: () -> Void
    let add: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: open) {
                HStack(spacing: 14) {
                    Image(systemName: meal.symbol)
                        .font(.title3)
                        .foregroundStyle(entries.isEmpty ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.tint))
                        .frame(width: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(meal.title)
                            .font(.body.weight(.medium))
                        Group {
                            if entries.isEmpty {
                                Text("Nothing logged")
                            } else {
                                Text(entries.map(\.name).formatted(.list(type: .and, width: .narrow).locale(L10n.locale)))
                            }
                        }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    if !entries.isEmpty {
                        Text("\(entries.map(\.facts).total().calories.wholeNumber) kcal")
                            .font(.subheadline.weight(.medium))
                            .monospacedDigit()
                            .fixedSize()
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Button(action: add) {
                Image(systemName: "plus.circle.fill")
                    .symbolRenderingMode(.hierarchical)
                    .font(.title2)
                    .frame(width: 48, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Add to \(Text(meal.title))")
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.vertical, 10)
    }
}
