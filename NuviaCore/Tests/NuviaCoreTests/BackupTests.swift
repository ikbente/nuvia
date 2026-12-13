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
                ingredients: [soup])
        ]
        backup.weights = [.init(id: UUID(), day: day, date: date, kilograms: 80.25)]
        backup.goals = [.init(from: day, goals: .reference)]
        backup.usages = [
            .init(foodKey: "builtin:x", isFavorite: true, useCount: 2, lastUsedAt: date, lastQuantity: 1, lastUnitLabel: "g")
        ]
        return backup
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
        #expect(lines[0] == "date,meal,food,quantity,unit,kcal,protein_g,carbs_g,fat_g")
        #expect(lines[1] == "2026-12-13,lunch,\"Çorba, \"\"anne\"\" usulü\",1.5,bowl,235.88,10.88,27.38,7.5")
        #expect(CSV.weight(sample.weights) == "date,weight_kg\r\n2026-12-13,80.25\r\n")
    }
}
