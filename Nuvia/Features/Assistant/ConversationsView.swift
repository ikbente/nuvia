import NuviaCore
import SwiftUI

/// Earlier conversations, stored on this iPhone.
struct ConversationsView: View {
    let store: ConversationStore
    let current: Conversation.ID
    /// Nil when the conversation on screen was deleted.
    let open: (Conversation?) -> Void

    @State private var conversations: [Conversation]?
    @State private var errorMessage: String?

    var body: some View {
        List {
            ForEach(conversations ?? []) { conversation in
                Button { open(conversation) } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(conversation.title)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Text(conversation.changedAt, format: .dateTime.day().month().hour().minute())
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        if conversation.id == current {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.tint)
                                .accessibilityLabel("Open now")
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) { delete(conversation) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .overlay {
            if conversations?.isEmpty == true {
                ContentUnavailableView(
                    "No Conversations", systemImage: "bubble.left.and.bubble.right",
                    description: Text("Your questions and the answers are kept here, on this iPhone only."))
            }
        }
        .navigationTitle("Conversations")
        .navigationBarTitleDisplayMode(.inline)
        .errorAlert($errorMessage)
        .onAppear { conversations = store.all() }
    }

    private func delete(_ conversation: Conversation) {
        do {
            try store.delete(conversation.id)
            withAnimation { conversations?.removeAll { $0.id == conversation.id } }
            if conversation.id == current { open(nil) }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// What the assistant should know about the user's food, and its stored conversations.
struct AssistantSettingsView: View {
    @State private var preferences = FoodPreferences.stored
    @State private var confirmsDelete = false
    @State private var hasConversations = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                Picker("Diet", selection: $preferences.diet) {
                    ForEach(FoodPreferences.Diet.allCases) { Text($0.title).tag($0) }
                }
                if !preferences.diet.excludesPork { Toggle("No pork", isOn: $preferences.avoidsPork) }
                Toggle("No alcohol", isOn: $preferences.avoidsAlcohol)
            } header: {
                Text("How You Eat")
            } footer: {
                Text("The assistant leaves these foods out of its suggestions.")
            }
            Section {
                TextField("For example: mushrooms, shrimp", text: $preferences.avoided, axis: .vertical)
                    .lineLimit(1...5)
                    .accessibilityLabel("Foods to avoid")
            } header: {
                Text("Foods to Avoid")
            } footer: {
                Text("Separate them with commas. Nuvia knows the usual ingredients of its own dishes, not those of every product, so with an allergy always check the label yourself.")
            }
            Section {
                Button("Delete All Conversations", role: .destructive) { confirmsDelete = true }
                    .disabled(!hasConversations)
                    .confirmationDialog("Delete all conversations?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                        Button("Delete All Conversations", role: .destructive, action: deleteAll)
                    } message: {
                        Text("Your diary is not changed. This cannot be undone.")
                    }
            } footer: {
                Text("Conversations are stored on this iPhone only.")
            }
        }
        .editorForm()
        .navigationTitle("AI Assistant")
        .navigationBarTitleDisplayMode(.inline)
        .errorAlert($errorMessage)
        .onAppear { hasConversations = !AssistantChat.store.all().isEmpty }
        .onChange(of: preferences) { FoodPreferences.stored = preferences }
    }

    private func deleteAll() {
        do {
            try AssistantChat.store.deleteAll()
            hasConversations = false
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

extension FoodPreferences.Diet {
    var title: LocalizedStringKey {
        switch self {
        case .everything: "Everything"
        case .pescatarian: "Fish, no meat"
        case .vegetarian: "Vegetarian"
        case .vegan: "Vegan"
        }
    }

    fileprivate var excludesPork: Bool { self != .everything }
}
