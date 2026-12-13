import NuviaCore
import SwiftData
import SwiftUI

/// The app, or the way to a profile while there is none: at the first start, after everything was
/// deleted, and for diaries from before Nuvia had profiles.
struct ProfileGate: View {
    @Binding var tab: AppTab
    @Query private var profiles: [Profile]

    private var isOpen: Bool {
        #if DEBUG
        if DebugLaunch.screen != nil { return true }
        #endif
        return profiles.first?.body.isValid(on: .today()) ?? false
    }

    var body: some View {
        Group {
            if isOpen {
                RootView(tab: $tab)
            } else {
                OnboardingView().onAppear { tab = .diary }
            }
        }
        .transition(.opacity)
        .animation(.default, value: isOpen)
        .selectsNumbersOnEdit()
    }
}

/// Start with a new profile or with a backup. Cannot be skipped: `ProfileGate` opens the app as
/// soon as a valid profile is stored.
struct OnboardingView: View {
    private enum Stage { case start, backup, questions }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage = Stage.start
    @State private var backup: Backup?
    /// The data was imported, but it came without a usable profile.
    @State private var needsProfile = false

    var body: some View {
        Group {
            switch stage {
            case .start:
                StartPage {
                    show(.questions)
                } open: {
                    backup = $0
                    show(.backup)
                }
            case .backup:
                if let backup {
                    BackupPage(backup: backup, back: { show(.start) }) { hasProfile in
                        // With a profile the gate has already opened the app.
                        if !hasProfile { needsProfile = true }
                    }
                }
            case .questions:
                ProfileQuestions(leave: { show(.start) }, leaveStyle: .back, done: {})
            }
        }
        .transition(.opacity)
        .background(Color.page)
        .alert("Almost done", isPresented: $needsProfile) {
            Button("Continue") { show(.questions) }
        } message: {
            Text("Your data was imported. The backup contains no complete profile, so a few questions are left.")
        }
    }

    private func show(_ new: Stage) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { stage = new }
    }
}

private struct StartPage: View {
    let create: () -> Void
    let open: (Backup) -> Void

    @State private var showsImporter = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Welcome to Nuvia")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                    Text("A few questions let Nuvia work out how much energy you use and suggest a daily calorie target.")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 20) {
                    point("figure.walk", "Based on you", "Your age, height, weight and activity, with the Mifflin-St Jeor equation.")
                    point("chart.line.downtrend.xyaxis", "Gets better over time", "After a few weeks, your diary and weight show how much you really use.")
                    point("lock", "Stays on this iPhone", "No account, and nothing about your body leaves your phone.")
                }
            }
            .padding(24)
            .padding(.top, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) {
                PrimaryButton(title: "Create a Profile", action: create)
                Button(action: chooseFile) {
                    Text("Import Existing Data")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                .padding(.horizontal, Metrics.pagePadding)
                .accessibilityIdentifier("import")
                Text("A backup you exported from Nuvia before")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            }
            .padding(.top, 8)
            .background(Color.page)
        }
        .fileImporter(isPresented: $showsImporter, allowedContentTypes: [.json]) { result in
            read { try BackupFile.read(result.get()) }
        }
        .errorAlert($errorMessage)
    }

    private func chooseFile() {
        #if DEBUG
        if let data = DebugLaunch.backupFile { return read { try Backup.decode(data) } }
        #endif
        showsImporter = true
    }

    private func read(_ backup: () throws -> Backup) {
        do { open(try backup()) } catch { errorMessage = BackupFile.text(for: error) }
    }

    private func point(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(Color.brand)
                .frame(width: 34)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(text).foregroundStyle(.secondary)
            }
        }
    }
}

/// What a checked backup contains, before anything is written.
private struct BackupPage: View {
    let backup: Backup
    let back: () -> Void
    let restored: (_ hasProfile: Bool) -> Void

    @Environment(\.modelContext) private var context
    @State private var replaces = false
    @State private var confirms = false
    @State private var errorMessage: String?

    private var hasProfile: Bool { backup.profile?.isValid(on: .today()) ?? false }

    var body: some View {
        Form {
            Section {
                LabeledContent("Exported") { Text(backup.exportedAt, format: .dateTime.day().month().year()) }
                LabeledContent("Profile") {
                    if hasProfile {
                        Label("Included", systemImage: "checkmark.circle.fill")
                    } else {
                        Text("Not included")
                    }
                }
            } header: {
                Text("Your backup")
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .foregroundStyle(.primary)
                    .textCase(nil)
                    .padding(.bottom, 8)
                    .accessibilityAddTraits(.isHeader)
            } footer: {
                if !hasProfile { Text("You can import the data and answer a few questions afterwards.") }
            }
            Section("Contents") {
                count("Diary entries", backup.entries.count)
                count("Weights", backup.weights.count)
                count("Foods", backup.foods.count)
                count("Recipes", backup.recipes.count)
                count("Meals", backup.meals.count)
                count("Habits", backup.habits.count)
                count("Photos", backup.photos.count)
            }
            if replaces {
                Section {
                } footer: {
                    Label(
                        "There is already data in Nuvia on this iPhone. The backup replaces it.",
                        systemImage: "exclamationmark.triangle")
                }
            }
        }
        .monospacedDigit()
        .editorForm()
        .safeAreaInset(edge: .top) {
            HStack {
                Button("Back", systemImage: "chevron.backward", action: back)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .tint(.primary)
                    .accessibilityIdentifier("back")
                Spacer()
            }
            .padding(.horizontal, Metrics.pagePadding)
            .padding(.top, 12)
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Import") { if replaces { confirms = true } else { restore() } }
        }
        .alert("Replace all data?", isPresented: $confirms) {
            Button("Replace", role: .destructive, action: restore)
            Button("Cancel", role: .cancel) {}
        }
        .errorAlert($errorMessage)
        .onAppear { replaces = (try? context.makeBackup().isEmpty) == false }
    }

    private func count(_ title: LocalizedStringKey, _ value: Int) -> some View {
        LabeledContent(title) { Text(value, format: .number) }
    }

    private func restore() {
        do {
            try context.restore(backup)
            restored(hasProfile)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
