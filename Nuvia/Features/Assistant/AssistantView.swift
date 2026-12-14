import NuviaCore
import SwiftData
import SwiftUI

/// Opens the assistant from the top of a screen.
struct AssistantButton: View {
    @State private var isShown = false

    var body: some View {
        Button("AI Assistant", systemImage: "sparkles") { isShown = true }
            .accessibilityIdentifier("assistant")
            .sheet(isPresented: $isShown) { AssistantView() }
    }
}

/// The conversation with the assistant.
struct AssistantView: View {
    /// What a tap on a suggestion opens. Nothing is logged before it is confirmed there.
    private enum Adding: Identifiable {
        case food(PlannedFood, Meal)
        case meal(MealIdea, Meal)

        var id: String {
            switch self {
            case .food(let food, _): food.key ?? food.name
            case .meal(let idea, _): idea.id
            }
        }
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(FoodCatalog.self) private var catalog
    @State private var chat = AssistantChat(model: AssistantChat.model(), store: AssistantChat.store)
    @State private var text = ""
    @State private var adding: Adding?
    @State private var showsHistory = false
    @State private var scrollRequest: ScrollRequest?
    @State private var isAtEnd = true
    /// New text is followed until the user scrolls away from it.
    @State private var followsEnd = true
    @FocusState private var isWriting: Bool

    private struct ScrollRequest: Equatable {
        static let end = UUID()

        let id = UUID()
        /// A message, or `end`.
        var target = end
        var isAnimated: Bool
    }

    private var sources: AssistantChat.Sources { .init(context: context, catalog: catalog) }

    var body: some View {
        // Read again when the app becomes active: Apple Intelligence may have been turned on meanwhile.
        let unavailable = scenePhase == .background ? nil : chat.model.unavailable
        NavigationStack {
            messages(unavailable)
                .background(Color.page)
                .navigationTitle("AI Assistant")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
                .navigationDestination(isPresented: $showsHistory) {
                    ConversationsView(store: chat.store, current: chat.conversation.id) { selected in
                        if let selected { chat.open(selected) } else { chat.startNew() }
                        if selected != nil { showEnd(animated: false) }
                        showsHistory = false
                    }
                }
        }
        .sheet(item: $adding) { adding in
            switch adding {
            case .food(let food, let meal):
                NavigationStack {
                    EntryEditorView(draft: food.draft(meal: meal, day: .today()), mode: .add) { self.adding = nil }
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Cancel", systemImage: "xmark") { self.adding = nil }.tint(.primary)
                            }
                        }
                }
            case .meal(let idea, let meal):
                LogMealView(idea: idea, request: AddFoodRequest(day: .today(), meal: meal))
            }
        }
        .onAppear {
            chat.openLatest()
            if !chat.conversation.messages.isEmpty { showEnd(animated: false) }
            chat.model.prepare(L10n.language)
            #if DEBUG
            if let question = DebugLaunch.question, chat.conversation.messages.isEmpty { send(question) }
            #endif
        }
        // Nothing keeps computing for a screen that is gone, for example while the scanner runs.
        .onDisappear { chat.stop() }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Close", systemImage: "xmark") { dismiss() }.tint(.primary)
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button("Conversations", systemImage: "clock.arrow.circlepath") {
                isWriting = false
                showsHistory = true
            }
            Button("New Conversation", systemImage: "square.and.pencil") {
                chat.startNew()
                text = ""
            }
            .disabled(chat.conversation.messages.isEmpty)
        }
    }

    // MARK: Messages

    private func messages(_ unavailable: ModelFailure?) -> some View {
        ScrollViewReader { proxy in
            conversation(unavailable)
                .onChange(of: scrollRequest) { _, request in
                    guard let request else { return }
                    withAnimation(request.isAnimated && !reduceMotion ? .snappy : nil) {
                        proxy.scrollTo(request.target, anchor: request.target == ScrollRequest.end ? .bottom : .top)
                    }
                }
        }
    }

    private func conversation(_ unavailable: ModelFailure?) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let unavailable, chat.conversation.messages.isEmpty { UnavailableView(failure: unavailable) }
                if chat.conversation.messages.isEmpty {
                    AssistantStart(isEnabled: unavailable == nil) { send($0, starter: $1) }
                }
                ForEach(chat.conversation.messages) { message in
                    if startsDay(message) { DayLabel(date: message.date) }
                    MessageView(
                        message: message, facts: chat.facts[message.id],
                        addFood: { adding = .food($0, .suggested(forHour: Calendar.current.component(.hour, from: .now))) },
                        addMeal: { adding = .meal($0, $1) })
                }
                if let stage = chat.stage {
                    AnswerInProgress(stage: stage, text: chat.partial)
                } else if chat.lacksAnswer, unavailable == nil {
                    UnansweredView(failure: chat.failure) { chat.retry(from: sources) }
                }
                if let unavailable, !chat.conversation.messages.isEmpty { UnavailableView(failure: unavailable) }
                Color.clear.frame(height: 1).id(ScrollRequest.end).accessibilityHidden(true)
            }
            .padding(.horizontal, Metrics.pagePadding)
            .padding(.vertical, 16)
        }
        .scrollDismissesKeyboard(.interactively)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentSize.height - geometry.visibleRect.maxY < 60
        } action: { _, new in isAtEnd = new }
        .onScrollPhaseChange { old, new in
            if new == .interacting {
                followsEnd = false
            } else if new == .idle, old == .interacting || old == .decelerating {
                followsEnd = isAtEnd
            }
        }
        .onChange(of: chat.partial) { if followsEnd { showEnd(animated: false) } }
        .onChange(of: chat.conversation.messages.last?.id) { showFinishedAnswer() }
        .onChange(of: isWriting) { if isWriting, isAtEnd { showEnd(animated: true) } }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            QuestionField(text: $text, isWriting: $isWriting, isWorking: chat.isWorking, isEnabled: unavailable == nil) {
                send(text)
            } stop: {
                chat.stop()
            }
            .overlay(alignment: .top) {
                if !isAtEnd, !chat.conversation.messages.isEmpty {
                    Button("Latest Message", systemImage: "arrow.down") { showEnd(animated: true) }
                        .labelStyle(.iconOnly)
                        .font(.body.weight(.semibold))
                        .frame(width: 40, height: 40)
                        .contentShape(.circle)
                        .glassEffect(.regular.interactive(), in: .circle)
                        .offset(y: -48)
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: isAtEnd)
        }
    }

    private func send(_ question: String, starter: StarterQuestion? = nil) {
        guard !chat.isWorking, !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        followsEnd = true
        chat.ask(question, starter: starter, from: sources)
        text = ""
        showEnd(animated: true)
    }

    private func showEnd(animated: Bool) {
        followsEnd = true
        scrollRequest = ScrollRequest(isAnimated: animated)
    }

    /// The cards below a new answer may fill the screen, but the answer itself is read first.
    private func showFinishedAnswer() {
        let messages = chat.conversation.messages
        guard followsEnd, messages.count > 1, let last = messages.last, last.author == .assistant else { return }
        scrollRequest = ScrollRequest(
            target: last.cards.isEmpty ? ScrollRequest.end : messages[messages.count - 2].id, isAnimated: true)
    }

    /// True for the first message of a day, when the conversation did not start today.
    private func startsDay(_ message: ChatMessage) -> Bool {
        let messages = chat.conversation.messages, calendar = Calendar.current
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return false }
        guard index > 0 else { return !calendar.isDateInToday(message.date) }
        return !calendar.isDate(messages[index - 1].date, inSameDayAs: message.date)
    }
}

/// What a new conversation shows: what the assistant does, and questions to start with.
private struct AssistantStart: View {
    let isEnabled: Bool
    let ask: (String, StarterQuestion) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text("Ask about your food")
                    .font(.title2.weight(.semibold))
                Text("Nuvia looks up your diary and calculates. Apple’s model on this iPhone puts it into words. It can be wrong, so check what matters.")
                    .foregroundStyle(.secondary)
                Label("Nothing leaves your iPhone.", systemImage: "lock")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 8)
            VStack(spacing: 10) {
                ForEach(StarterQuestion.allCases) { starter in
                    Button { ask(starter.text, starter) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: starter.symbol)
                                .foregroundStyle(.tint)
                                .frame(minWidth: 26)
                            Text(starter.text)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .surface(padding: 16)
                    }
                    .buttonStyle(PressedScale())
                    .accessibilityIdentifier("starter-\(starter.rawValue)")
                }
            }
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension StarterQuestion {
    @MainActor var text: String {
        switch self {
        case .today: String.app("How is my day going?")
        case .protein: String.app("Am I eating enough protein today?")
        case .meal:
            switch Self.nextMeal(hour: Calendar.current.component(.hour, from: .now)) {
            case .breakfast: String.app("What could I eat for breakfast?")
            case .lunch: String.app("What could I eat for lunch?")
            case .dinner: String.app("What could I eat for dinner?")
            case .snacks: String.app("What could I eat as a snack?")
            }
        case .week: String.app("What stands out in my last week?")
        }
    }

    var symbol: String {
        switch self {
        case .today: "chart.pie"
        case .protein: "fish"
        case .meal: "fork.knife"
        case .week: "calendar"
        }
    }
}

/// The field at the bottom, with the notice that always stays visible.
private struct QuestionField: View {
    @Binding var text: String
    @FocusState.Binding var isWriting: Bool
    let isWorking: Bool
    let isEnabled: Bool
    let send: () -> Void
    let stop: () -> Void

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 6) {
                TextField("Ask a question", text: $text, axis: .vertical)
                    .lineLimit(1...5)
                    .focused($isWriting)
                    .padding(.leading, 18)
                    .padding(.vertical, 12)
                    .accessibilityIdentifier("question")
                Button(action: isWorking ? stop : send) {
                    Image(systemName: isWorking ? "stop.fill" : "arrow.up")
                        .font(.body.weight(.bold))
                        .foregroundStyle(Color.onBrand)
                        .frame(width: 34, height: 34)
                        .background(Color.brand, in: .circle)
                        .frame(width: 46, height: 46)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(!isWorking && isEmpty)
                .opacity(!isWorking && isEmpty ? 0.35 : 1)
                .accessibilityLabel(isWorking ? Text("Stop") : Text("Send"))
                .accessibilityIdentifier("send")
            }
            .glassEffect(.regular, in: .rect(cornerRadius: 24, style: .continuous))
            .disabled(!isEnabled)
            Text("General information, not medical advice.")
                .font(.caption2)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }
}
