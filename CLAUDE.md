# Nuvia

Private native iPhone calorie tracker (SwiftUI, SwiftData, iOS 27+). Developed on Linux, built on GitHub Actions.

## Commands
- No Swift toolchain on this machine. Push to run `NuviaCore` tests on Linux (`core-tests.yml`).
- iOS: `gh workflow run ios.yml -f mode=compile|test|ipa`. macOS minutes are limited (about 190 a month, shared with the Weight App), so batch changes.
- Xcode 27.2 and iOS 27 are required: Apple's model reads pictures from iOS 27 on. Do not build or test for iOS 26.
- `ios.yml` first makes the scanner's model (`tools/build_siglip.py`, cached until the script, foods or photos change). The model and its vectors are never committed.
- `-f mode=screenshots -f only="addMenu photoDish"` takes these screens without running the tests (all screens without `only`).
- `test` uploads simulator screenshots; add screens in `tools/screens.txt` and `DebugLaunch.swift`.
- One test only, without screenshots: add `-f only=NuviaUITests/MainFlowTests/testManualEntry`. Failed runs upload `test-results`.
- Food data: edit `tools/food_data/`, then run `python3 tools/build_food_db.py`. New source records first need `extract_food_values.py`. Never edit the generated JSON.
- Bundled products: `tools/build_products.py` reads the Open Food Facts export as a stream.
- Photos: add a line to `tools/food_data/photos.tsv` after looking at the picture, then run `python3 tools/build_photos.py <download folder>`. Free licences only, the actual food only, otherwise mark it `similar` or leave it out.
- Every iOS build in `compile` and `test` mode fails when a text has no French translation (`tools/check_translations.py`). Texts are in `Nuvia/Resources/*.xcstrings`.

## Layout
- `NuviaCore/`: Foundation-only logic with tests. Anything that calculates belongs here.
- `Nuvia/`: app target. The Xcode project is generated from `project.yml` and not committed.
- `Nuvia/Services/Recognition/` names foods in a photo, `NuviaCore` (`MealScan`, `FoodMatcher`, `ScanDraft`) matches and calculates, `Nuvia/Features/FoodScanner/` shows the review.
- `NuviaCore/.../Assistant/` reads questions, prepares the facts (`FactBuilder`), suggests meals and checks figures. `Nuvia/Services/Assistant/` holds Apple's model (`AppleAssistant`), the database reader and the chat. `Nuvia/Features/Assistant/` shows it.
- Tabs are Diary, Progress, Recipes and Profile. `BottomBar` replaces the system bar, so the first screen of every tab calls `.reservesBottomBar()`.

## Invariants
- Never change the bundle ID `com.ikbente.nuvia`: the user would lose access to their data.
- `SchemaV1` and `SchemaV2` are frozen, and so is `SchemaV3` once an IPA of 1.2 is in daily use. Add a new schema version and migration stage, and raise `Store.version`.
- Never delete or recreate the database automatically.
- Diary entries and recipe ingredients store nutrition snapshots. Totals are always derived.
- Group by `dayKey`, never by timestamp.
- Nothing is logged on a day that has not begun: every write for a day calls `day.requireStarted(today:)` first. Entries already stored on later days stay visible and are never deleted.
- Water and protein habits read existing data. Never store a value a second time. Water has no settings of its own: target, unit and step belong to the habit, the amounts to `WaterDay` in millilitres.
- The app opens only with a valid profile (`ProfileGate`). Data without one is kept, never deleted.
- No network access except Open Food Facts, sending only a barcode or search term, and loading pictures of the products shown (can be switched off).
- Unknown fibre is nil, never zero. Serving labels are stored in English and translated only for display.
- Calorie targets never change without the user accepting them.
- A chosen pace is never capped or replaced: `EnergyPlan.calories` is always the plain result. Safety is judged separately (`zone`, `concerns`, `alternative`) and shown beside it.
- The food scanner runs on the iPhone only. Photos stay in memory and are never stored or sent. Models give names, piece counts and rough sizes; nutrition always comes from Nuvia's foods.
- A scanned dish is one diary entry: the dish or its ingredients count, never both. Uncertain or unmatched foods block saving until the user decides.
- A recognition method that fails says so and is never replaced by another one without a tap. SigLIP 2 is released before Apple's model starts.
- The texts and names of the `@Generable` types and the prompts, of the scanner and the assistant, are tuned on the iPhone. Apple's model does not answer in the simulator, so changes there need a test on the phone.
- The assistant only reads. Suggested foods open the usual add screens, where the user confirms.
- Nuvia calculates and looks up, the model only writes: every figure in an answer has to be in the fact sheet, others are marked on screen. No tools, no other model, never `PrivateCloudCompute`.
- `TurnReader` reads small talk, replies to an offer ("yes"), follow-ups and questions about Nuvia or the profile before Apple's model is asked. Each answer stores its `AnswerContext`. Each kind of question gets only its own data (a greeting gets none), and `AnswerTidy` only removes cheering, model identity and repeated sentences.
- Weight-change questions are recognised and calculated by `WeightForecast` (a range, never the plain 7,700 kcal rule alone). When Apple's guardrails or the model decline an answer, Nuvia shows its own text from the same facts, labelled as such. Apple's guardrails are never loosened (`permissiveContentTransformations` stays unused).
- Conversations are JSON files in `Application Support/Nuvia/Assistant`, not in the database or the backup. Old answers are never used as current data.
- `SafetyTopic` answers are fixed, reviewed texts and come before the model.
- `DebugAssistant` gives prepared answers in tests and screenshots only. It must stay inside `#if DEBUG`.
- A new dish in the food data also needs its place in `FoodContent.lists`, or `FoodDietTests` fail.
- Built-in food values are estimates and must be labelled as such.
- The IPA is unsigned; SideStore signs it on the phone. No signing material in the repository.

## GitHub Actions & Testing Efficiency

- Preserve the existing GitHub Actions workflows unless there is a concrete technical reason to change them.
    
- Do not create additional workflows unnecessarily. Reuse and improve existing workflows whenever possible.
    
- Avoid triggering full iOS simulator builds and test suites repeatedly.
    
- When fixing a specific bug, run the smallest relevant test first.
    
- Run the full test suite after meaningful changes or before considering a milestone complete.
    
- Run an iOS compilation check when changes affect SwiftUI, app integration, persistence, or platform-specific code.
    
- Build an IPA only when explicitly needed for installation or when requested.
    
- Never trigger workflows just to check whether GitHub Actions works.
    
- Avoid duplicate or redundant workflow runs.
    
- Prefer fixing multiple related issues before triggering another full build.
    
- Never claim tests or builds passed unless the actual GitHub Actions results confirm it.
    
- Briefly explain failed workflow runs, their causes, and whether they have been resolved.
    
- Keep GitHub Actions minutes and macOS runner usage efficient.
    
- Never delete successful workflows, artifacts, or project history without a clear reason.
    
- Never modify credentials, signing configurations, certificates, provisioning profiles, or unrelated repositories.
    
- Preserve the existing Weight App project and its workflows completely.