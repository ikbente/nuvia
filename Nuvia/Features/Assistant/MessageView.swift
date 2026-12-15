import NuviaCore
import SwiftUI

/// A question or an answer with its cards.
struct MessageView: View {
    let message: ChatMessage
    /// What the model was told, while this screen is open.
    let facts: String?
    let addFood: (PlannedFood) -> Void
    let addMeal: (MealIdea, Meal) -> Void

    @State private var showsFacts = false

    var body: some View {
        switch message.author {
        case .user: question
        case .assistant: answer
        }
    }

    private var question: some View {
        Text(message.text)
            .foregroundStyle(Color.onBrand)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color.brand, in: .rect(cornerRadius: 20, style: .continuous))
            .contextMenu { copyButton }
            .padding(.leading, 48)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityLabel("You: \(message.text)")
    }

    private var answer: some View {
        VStack(alignment: .leading, spacing: 12) {
            AnswerText(text: message.text)
                .contextMenu { copyButton }
                .accessibilityIdentifier("answer")
            if let origin = message.origin {
                Label {
                    switch origin {
                    case .nuvia: Text("Calculated by Nuvia, without Apple’s model.")
                    case .modelDeclined: Text("Apple’s model declined this question, so Nuvia answered from its own calculation.")
                    }
                } icon: {
                    Image(systemName: "function")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("nuviaAnswer")
            }
            if message.isStopped {
                Text("Stopped")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if !message.unsupported.isEmpty {
                Label {
                    Text("Not from Nuvia’s data: \(message.unsupported.formatted(.list(type: .and).locale(L10n.locale))). The model may be wrong here.")
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
                .font(.footnote)
                .foregroundStyle(Color.attention)
                .accessibilityIdentifier("unsupported")
            }
            ForEach(message.cards, id: \.self) { card in
                AnswerCardView(card: card, date: message.date, addFood: addFood, addMeal: addMeal)
            }
            if let facts {
                Button("Data Used", systemImage: "list.bullet.rectangle") { showsFacts = true }
                    .font(.footnote)
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("dataUsed")
                    .sheet(isPresented: $showsFacts) { FactsView(text: facts) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var copyButton: some View {
        Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = message.text }
    }
}

/// Text written by the model, with its bold words and lists.
struct AnswerText: View {
    let text: String

    var body: some View {
        Text(styled)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var styled: AttributedString {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).compactMap { line -> String? in
            let content = line.drop { $0 == " " }
            // A list mark without text is left out.
            if ["-", "*", "•"].contains(content.trimmingCharacters(in: .whitespaces)) { return nil }
            // Headings and list marks are not drawn by a text view.
            if content.hasPrefix("- ") || content.hasPrefix("* ") { return "•  " + content.dropFirst(2) }
            return content.hasPrefix("#") ? String(content.drop { $0 == "#" || $0 == " " }) : String(content)
        }
        let plain = lines.joined(separator: "\n")
        return (try? AttributedString(markdown: plain, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(plain)
    }
}

/// The answer while it is prepared and written.
struct AnswerInProgress: View {
    let stage: AssistantChat.Stage
    let text: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if stage == .writing {
            AnswerText(text: text)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Read as a whole once it is complete.
                .accessibilityHidden(true)
        } else {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .foregroundStyle(.tint)
                    .symbolEffect(.pulse, isActive: !reduceMotion)
                Group {
                    switch stage {
                    case .understanding: Text("Reading your question…")
                    case .lookingUp: Text("Looking at your diary…")
                    case .replying, .writing: Text("Writing…")
                    }
                }
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("thinking")
        }
    }
}

/// A question without an answer: what went wrong, if known, and another try.
struct UnansweredView: View {
    let failure: ModelFailure?
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let failure {
                Label(failure.title, systemImage: "exclamationmark.triangle")
                    .font(.headline)
                Text(failure.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Text("This question has no answer yet.")
                    .foregroundStyle(.secondary)
            }
            Button("Try Again", action: retry)
                .buttonStyle(.bordered)
        }
        .surface()
        .accessibilityIdentifier("unanswered")
    }
}

/// Why the assistant cannot answer on this iPhone now. Nothing else answers instead.
struct UnavailableView: View {
    let failure: ModelFailure

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(failure.title, systemImage: "exclamationmark.triangle")
                .font(.headline)
            Text(failure.detail)
                .foregroundStyle(.secondary)
            Text("The assistant needs Apple Intelligence. Everything else in Nuvia works without it, and your conversations stay readable.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .surface()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("assistantUnavailable")
    }
}

/// Separates the days of a longer conversation.
struct DayLabel: View {
    let date: Date

    var body: some View {
        Group {
            if Calendar.current.isDateInToday(date) {
                Text("Today")
            } else {
                Text(date, format: .dateTime.weekday(.wide).day().month())
            }
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Exactly what the model was told about the user.
private struct FactsView: View {
    let text: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Nuvia prepared this for the question. The model saw nothing else from your diary.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(text)
                        .font(.callout)
                        .textSelection(.enabled)
                        .surface()
                }
                .padding(Metrics.pagePadding)
            }
            .background(Color.page)
            .navigationTitle("Data Used")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
