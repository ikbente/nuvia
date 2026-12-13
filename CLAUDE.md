# Nuvia

Private native iPhone calorie tracker (SwiftUI, SwiftData, iOS 26+). Developed on Linux, built on GitHub Actions.

## Commands
- No Swift toolchain on this machine. Push to run `NuviaCore` tests on Linux (`core-tests.yml`).
- iOS: `gh workflow run ios.yml -f mode=compile|test|ipa`. macOS minutes are limited (about 190 a month, shared with the Weight App), so batch changes.
- `test` uploads simulator screenshots; add screens in `tools/screens.txt` and `DebugLaunch.swift`.
- One test only, without screenshots: add `-f only=NuviaUITests/MainFlowTests/testManualEntry`. Failed runs upload `test-results`.
- Food data: edit `tools/food_data/`, then run `python3 tools/build_food_db.py <folder>` with the USDA SR Legacy CSV files (see the script). Never edit the generated JSON.

## Layout
- `NuviaCore/`: Foundation-only logic with tests. Anything that calculates belongs here.
- `Nuvia/`: app target. The Xcode project is generated from `project.yml` and not committed.

## Invariants
- Never change the bundle ID `com.ikbente.nuvia`: the user would lose access to their data.
- `SchemaV1` is frozen once an IPA is in daily use. Add a new schema version and migration stage.
- Never delete or recreate the database automatically.
- Diary entries and recipe ingredients store nutrition snapshots. Totals are always derived.
- Group by `dayKey`, never by timestamp.
- No network access except Open Food Facts, sending only a barcode or search term.
- Built-in food values are estimates and must be labelled as such.
- The IPA is unsigned; SideStore signs it on the phone. No signing material in the repository.
