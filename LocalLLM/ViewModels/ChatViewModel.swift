import Foundation
import SwiftUI

@Observable
@MainActor
class ChatViewModel {

    var messages: [ChatMessage] = []
    var currentResponse: String = ""
    var isGenerating: Bool = false
    var isModelLoading: Bool = false
    var errorMessage: String?

    private let engine = LlamaEngine()
    private var generationTask: Task<Void, Never>?

    private static let systemPrompt = "You are a helpful assistant running locally on this device. Be concise and helpful."
    private static let conversationFile = "conversation.json"

    // MARK: - Model Loading

    func loadModel(at path: String) async {
        isModelLoading = true
        errorMessage = nil

        do {
            try await engine.loadModel(at: path)
            loadConversation()
        } catch {
            errorMessage = error.localizedDescription
        }

        isModelLoading = false
    }

    var isModelLoaded: Bool {
        get async { await engine.isModelLoaded }
    }

    // MARK: - Chat

    func send(message: String) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isGenerating else { return }

        messages.append(ChatMessage(role: .user, content: trimmed))
        currentResponse = ""
        isGenerating = true
        errorMessage = nil

        generationTask = Task {
            let prompt = buildPrompt()

            for await token in await engine.generate(prompt: prompt) {
                currentResponse += token
            }

            if !currentResponse.isEmpty {
                messages.append(ChatMessage(role: .assistant, content: currentResponse))
            }

            currentResponse = ""
            isGenerating = false
            saveConversation()
        }
    }

    func stopGeneration() {
        Task {
            await engine.stop()
        }

        if !currentResponse.isEmpty {
            messages.append(ChatMessage(role: .assistant, content: currentResponse + " [stopped]"))
        }
        currentResponse = ""
        isGenerating = false
        saveConversation()
    }

    func clearConversation() {
        Task {
            await engine.clear()
        }
        messages.removeAll()
        currentResponse = ""
        isGenerating = false
        saveConversation()
    }

    // MARK: - Prompt Building (Gemma 4)

    private func buildPrompt() -> String {
        // Gemma 4 uses <|turn>role\n...<turn|> delimiters.
        // BOS is added automatically by the tokenizer (add_special=true).
        var prompt = "<|turn>system\n\(Self.systemPrompt)<turn|>\n"

        for msg in contextWindowSlice() {
            switch msg.role {
            case .user:
                prompt += "<|turn>user\n\(msg.content)<turn|>\n"
            case .assistant:
                prompt += "<|turn>model\n\(msg.content)<turn|>\n"
            case .system:
                break
            }
        }

        prompt += "<|turn>model\n"
        return prompt
    }

    private func contextWindowSlice() -> [ChatMessage] {
        // Rough token estimate: ~4 chars per token, 2048 token context
        // Reserve ~512 tokens for response, ~100 for system prompt
        let maxPromptChars = (2048 - 512 - 100) * 4

        var slice: [ChatMessage] = []
        var charCount = 0

        for msg in messages.reversed() {
            let msgChars = msg.content.count + 30 // overhead for ChatML tags
            if charCount + msgChars > maxPromptChars { break }
            slice.insert(msg, at: 0)
            charCount += msgChars
        }

        return slice
    }

    // MARK: - Persistence

    private var conversationURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent(Self.conversationFile)
    }

    private func saveConversation() {
        do {
            let data = try JSONEncoder().encode(messages)
            let dir = conversationURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: conversationURL)
        } catch {
            // Non-critical: conversation save failure is silent
        }
    }

    private func loadConversation() {
        guard let data = try? Data(contentsOf: conversationURL),
              let saved = try? JSONDecoder().decode([ChatMessage].self, from: data) else { return }
        messages = saved
    }
}
