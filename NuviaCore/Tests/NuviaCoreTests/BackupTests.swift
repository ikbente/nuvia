import Foundation
import Testing
@testable import NuviaCore

@Suite struct BackupTests {
    let day = DayKey(rawValue: 20_261_213)
    let date = Date(timeIntervalSince1970: 1_797_000_000)

    var sample: Backup {
        let soup = Backup.Portioned(
            name: "Çorba, \"anne\" usulü", foodKey: "builtin:x", basis: .per100g,
            facts: NutritionFacts(calories: 62.9, protein: 2.9, carbs: 7.3, fat: 2),
            servings: [PortionUnit(label: "bowl", amount: 250)],
            portion: Portion(quantity: 1.5, unit: PortionUnit(label: "bowl", amount: 250)))
        var backup = Backup(exportedAt: date)
        backup.foods = [
            .init(
                id: UUID(), name: "Ekmek", brand: "", barcode: nil, isFromOpenFoodFacts: false, basis: .per100g,
                facts: .zero, servings: [], createdAt: date)
        ]
        backup.entries = [.init(id: UUID(), day: day, date: date, meal: .lunch, food: soup)]
        backup.recipes = [
            .init(
                id: UUID(), name: "Soup", notes: "", servings: 4, totalWeight: nil, createdAt: date,
                ingredients: [soup], isMealPrep: true, preparedDay: day, portionsLeft: 2.5)
        ]
        let walk = UUID()
        backup.meals = [.init(id: UUID(), name: "Breakfast", meal: .breakfast, createdAt: date, items: [soup, soup])]
        backup.habits = [
            .init(
                id: walk, name: "Walk", symbol: "figure.walk", target: 30, unit: "min", step: 10, source: .manual,
                reminder: 1_080, createdAt: date)
        ]
        backup.habitDays = [.init(habit: walk, day: day, value: 20, target: 30)]
        backup.weights = [.init(id: UUID(), day: day, date: date, kilograms: 80.25)]
        backup.goals = [.init(from: day, goals: DailyGoals(calories: 2000, protein: 50, carbs: 260, fat: 70, fiber: 25), isRecommended: true)]
        backup.usages = [
            .init(foodKey: "builtin:x", isFavorite: true, useCount: 2, lastUsedAt: date, lastQuantity: 1, lastUnitLabel: "g")
        ]
        backup.profile = BodyProfile(
            birthDay: DayKey(rawValue: 19_960_504), sex: .male, heightCm: 180, activity: .moderate,
            objective: .lose, weeklyRate: 0.5, targetKilograms: 75, startKilograms: 81, startDay: day)
        backup.photos = [.init(foodKey: "recipe:x", data: Data([1, 2, 3]))]
        backup.water = [.init(day: day, milliliters: 750)]
        return backup
    }

    /// Written by Nuvia 1.0.0. This text must never be updated to match newer code.
    static let versionOne = """
        {
          "entries" : [
            {
              "date" : "2026-12-12T18:40:00Z",
              "day" : 20261212,
              "food" : {
                "basis" : "per100g",
                "facts" : { "calories" : 62.9, "carbs" : 7.3, "fat" : 2, "protein" : 2.9 },
                "foodKey" : "builtin:mercimek-corbasi",
                "name" : "Mercimek çorbası",
                "portion" : { "quantity" : 1.5, "unit" : { "amount" : 250, "label" : "bowl" } },
                "servings" : [ { "amount" : 250, "label" : "bowl" } ]
              },
              "id" : "0B7E4C0E-7A3C-4B0B-9D0E-1F2A3B4C5D6E",
              "meal" : "dinner"
            }
          ],
          "exportedAt" : "2026-12-13T08:00:00Z",
          "foods" : [
            {
              "barcode" : "4056489018353", "basis" : "per100ml", "brand" : "Milbona",
              "createdAt" : "2026-12-12T18:00:00Z",
              "facts" : { "calories" : 38, "carbs" : 2.8, "fat" : 2, "protein" : 1.9 },
              "id" : "1B7E4C0E-7A3C-4B0B-9D0E-1F2A3B4C5D6E",
              "isFromOpenFoodFacts" : true, "name" : "Ayran", "servings" : [ ]
            }
          ],
          "format" : "nuvia-backup",
          "goals" : [
            { "from" : 20261201, "goals" : { "calories" : 2200, "carbs" : 260, "fat" : 70, "protein" : 120 } }
          ],
          "recipes" : [
            {
              "createdAt" : "2026-12-10T08:00:00Z", "id" : "2B7E4C0E-7A3C-4B0B-9D0E-1F2A3B4C5D6E",
              "ingredients" : [
                {
                  "basis" : "per100g",
                  "facts" : { "calories" : 364, "carbs" : 73.6, "fat" : 1, "protein" : 10.3 },
                  "name" : "Wheat flour",
                  "portion" : { "quantity" : 500, "unit" : { "amount" : 1, "label" : "g" } },
                  "servings" : [ ]
                }
              ],
              "name" : "Ekmek", "notes" : "", "servings" : 8, "totalWeight" : 750
            }
          ],
          "usages" : [ { "foodKey" : "builtin:cacik", "isFavorite" : true, "useCount" : 0 } ],
          "version" : 1,
          "weights" : [
            { "date" : "2026-12-12T11:00:00Z", "day" : 20261212, "id" : "3B7E4C0E-7A3C-4B0B-9D0E-1F2A3B4C5D6E", "kilograms" : 80.4 }
          ]
        }
        """

    @Test func readsVersionOne() throws {
        let backup = try Backup.decode(Data(Self.versionOne.utf8))
        #expect(backup.entries.first?.food.total.calories == 62.9 * 3.75)
        #expect(backup.entries.first?.food.facts.fiber == nil)
        #expect(backup.foods.first?.barcode == "4056489018353")
        #expect(backup.recipes.first?.ingredients.count == 1)
        #expect(backup.goals.first?.goals.calories == 2200)
        #expect(backup.weights.first?.kilograms == 80.4)
        #expect(backup.usages.first?.isFavorite == true)
        #expect(backup.profile == nil && backup.photos.isEmpty && backup.water.isEmpty)
        #expect(backup.meals.isEmpty && backup.habits.isEmpty && backup.recipes.first?.portionsLeft == nil)
        #expect(backup.version == 3, "Saved again, it becomes the current format")
        #expect(try Backup.decode(backup.encoded()) == backup)
    }

    /// Written by Nuvia 1.1.0. This text must never be updated to match newer code.
    static let versionTwo = """
        {
          "entries" : [
            {
              "date" : "2026-12-13T12:00:00Z", "day" : 20261213,
              "food" : {
                "basis" : "per100g",
                "facts" : { "calories" : 62.9, "carbs" : 7.3, "fat" : 2, "fiber" : 2.1, "protein" : 2.9 },
                "foodKey" : "builtin:mercimek-corbasi", "name" : "Soupe aux lentilles",
                "portion" : { "quantity" : 2, "unit" : { "amount" : 250, "label" : "bowl" } },
                "servings" : [ { "amount" : 250, "label" : "bowl" } ]
              },
              "id" : "0B7E4C0E-7A3C-4B0B-9D0E-1F2A3B4C5D6E", "meal" : "lunch"
            }
          ],
          "exportedAt" : "2026-12-13T18:00:00Z",
          "foods" : [ ],
          "format" : "nuvia-backup",
          "goals" : [
            {
              "from" : 20261213, "isRecommended" : true,
              "goals" : { "calories" : 1990, "carbs" : 200, "fat" : 66, "fiber" : 28, "protein" : 150 }
            }
          ],
          "photos" : [ { "data" : "AQID", "foodKey" : "recipe:2B7E4C0E-7A3C-4B0B-9D0E-1F2A3B4C5D6E" } ],
          "profile" : {
            "activity" : "sedentary", "birthDay" : 19790504, "heightCm" : 180, "maintenanceOffset" : 0,
            "objective" : "lose", "sex" : "male", "startDay" : 20261213, "startKilograms" : 132,
            "targetKilograms" : 90, "weeklyRate" : 1
          },
          "recipes" : [
            {
              "createdAt" : "2026-12-10T08:00:00Z", "id" : "2B7E4C0E-7A3C-4B0B-9D0E-1F2A3B4C5D6E",
              "ingredients" : [ ], "name" : "Ekmek", "notes" : "", "servings" : 8
            }
          ],
          "usages" : [ ],
          "version" : 2,
          "water" : [ { "day" : 20261213, "milliliters" : 750 } ],
          "weights" : [ ]
        }
        """

    @Test func readsVersionTwo() throws {
        let backup = try Backup.decode(Data(Self.versionTwo.utf8))
        #expect(backup.entries.first?.food.facts.fiber == 2.1)
        #expect(backup.profile?.weeklyRate == 1 && backup.goals.first?.isRecommended == true)
        #expect(backup.photos.first?.data == Data([1, 2, 3]) && backup.water.first?.milliliters == 750)
        #expect(backup.recipes.first?.isMealPrep == nil)
        #expect(backup.meals.isEmpty && backup.habits.isEmpty && backup.habitDays.isEmpty)
        #expect(try Backup.decode(backup.encoded()) == backup)
    }

    @Test func refusesDamagedHabits() throws {
        var orphan = sample
        orphan.habits = []
        var twice = sample
        twice.habitDays.append(twice.habitDays[0])
        for backup in [orphan, twice] {
            let data = try backup.encoded()
            #expect(throws: Backup.ReadError.damaged) { try Backup.decode(data) }
        }
    }

    @Test func roundTrips() throws {
        let backup = sample
        #expect(try Backup.decode(backup.encoded()) == backup)
    }

    @Test func refusesOtherFiles() {
        #expect(throws: Backup.ReadError.notABackup) { try Backup.decode(Data("{\"a\":1}".utf8)) }
        #expect(throws: Backup.ReadError.notABackup) { try Backup.decode(Data("hello".utf8)) }
        #expect(throws: Backup.ReadError.newerVersion) {
            try Backup.decode(Data("{\"format\":\"nuvia-backup\",\"version\":99}".utf8))
        }
        #expect(throws: Backup.ReadError.damaged) {
            try Backup.decode(Data("{\"format\":\"nuvia-backup\",\"version\":1}".utf8))
        }
    }

    @Test func refusesInconsistentData() throws {
        var backup = sample
        backup.entries.append(backup.entries[0])
        let data = try backup.encoded()
        #expect(throws: Backup.ReadError.damaged) { try Backup.decode(data) }
    }

    @Test func writesCSV() {
        let lines = CSV.diary(sample.entries).components(separatedBy: "\r\n")
        #expect(lines[0] == "date,meal,food,quantity,unit,kcal,protein_g,carbs_g,fat_g,fiber_g")
        #expect(lines[1] == "2026-12-13,lunch,\"Çorba, \"\"anne\"\" usulü\",1.5,bowl,235.88,10.88,27.38,7.5,")
        #expect(CSV.weight(sample.weights) == "date,weight_kg\r\n2026-12-13,80.25\r\n")
    }
}
