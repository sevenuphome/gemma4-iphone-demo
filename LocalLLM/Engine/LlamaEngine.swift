import Foundation
import llama

actor LlamaEngine {
    private var model: OpaquePointer?
    private var context: OpaquePointer?
    private var vocab: OpaquePointer?
    private var sampling: UnsafeMutablePointer<llama_sampler>?
    private var batch: llama_batch = llama_batch()
    private(set) var isGenerating: Bool = false
    private var shouldStop: Bool = false

    private let contextSize: Int32 = 1024

    deinit {
        cleanup()
    }

    // MARK: - Model Loading

    func loadModel(at path: String) throws {
        cleanup()

        llama_backend_init()

        var modelParams = llama_model_default_params()
        #if targetEnvironment(simulator)
        modelParams.n_gpu_layers = 0
        #else
        modelParams.n_gpu_layers = 99
        #endif

        guard let loadedModel = llama_model_load_from_file(path, modelParams) else {
            throw LlamaError.modelLoadFailed
        }
        model = loadedModel

        guard let loadedVocab = llama_model_get_vocab(loadedModel) else {
            throw LlamaError.vocabLoadFailed
        }
        vocab = loadedVocab

        var ctxParams = llama_context_default_params()
        let nThreads = max(2, min(8, Int32(ProcessInfo.processInfo.activeProcessorCount) - 2))
        ctxParams.n_ctx = UInt32(contextSize)
        ctxParams.n_threads = nThreads
        ctxParams.n_threads_batch = nThreads

        guard let loadedContext = llama_init_from_model(loadedModel, ctxParams) else {
            throw LlamaError.contextCreateFailed
        }
        context = loadedContext

        let samplerChain = llama_sampler_chain_init(llama_sampler_chain_default_params())!
        llama_sampler_chain_add(samplerChain, llama_sampler_init_temp(0.4))
        llama_sampler_chain_add(samplerChain, llama_sampler_init_dist(1234))
        sampling = samplerChain
    }

    var isModelLoaded: Bool {
        model != nil && context != nil
    }

    // MARK: - Text Generation

    func generate(prompt: String) -> AsyncStream<String> {
        AsyncStream { continuation in
            Task { [weak self] in
                guard let self else {
                    continuation.finish()
                    return
                }
                await self.runGeneration(prompt: prompt, continuation: continuation)
            }
        }
    }

    private func runGeneration(prompt: String, continuation: AsyncStream<String>.Continuation) {
        guard let model, let context, let vocab, let sampling else {
            continuation.finish()
            return
        }

        isGenerating = true
        shouldStop = false

        // Tokenize the prompt
        let promptUTF8 = prompt.utf8CString
        let nPromptTokensMax = Int32(promptUTF8.count) + 1
        var tokens = [llama_token](repeating: 0, count: Int(nPromptTokensMax))
        let nPromptTokens = llama_tokenize(vocab, prompt, Int32(prompt.utf8.count), &tokens, nPromptTokensMax, true, true)

        guard nPromptTokens > 0 else {
            isGenerating = false
            continuation.finish()
            return
        }

        tokens = Array(tokens.prefix(Int(nPromptTokens)))

        // Clear KV cache
        llama_memory_clear(llama_get_memory(context), true)

        // Process prompt tokens in a batch
        var batch = llama_batch_init(Int32(tokens.count), 0, 1)
        for (i, token) in tokens.enumerated() {
            batchAdd(&batch, token: token, pos: Int32(i), seqIds: [0], logits: i == tokens.count - 1)
        }

        if llama_decode(context, batch) != 0 {
            llama_batch_free(batch)
            isGenerating = false
            continuation.finish()
            return
        }
        llama_batch_free(batch)

        // Generate tokens one at a time
        var nCur = nPromptTokens
        let nLen = contextSize

        while nCur < nLen && !shouldStop {
            let newTokenId = llama_sampler_sample(sampling, context, -1)

            // Check for end of generation
            if llama_vocab_is_eog(vocab, newTokenId) {
                break
            }

            // Convert token to string
            var buf = [CChar](repeating: 0, count: 256)
            let nChars = llama_token_to_piece(vocab, newTokenId, &buf, Int32(buf.count), 0, true)
            if nChars > 0 {
                let piece = String(cString: buf)
                continuation.yield(piece)
            }

            // Prepare next batch with the new token
            var nextBatch = llama_batch_init(1, 0, 1)
            batchAdd(&nextBatch, token: newTokenId, pos: nCur, seqIds: [0], logits: true)

            if llama_decode(context, nextBatch) != 0 {
                llama_batch_free(nextBatch)
                break
            }
            llama_batch_free(nextBatch)

            nCur += 1
        }

        llama_sampler_reset(sampling)
        isGenerating = false
        continuation.finish()
    }

    // MARK: - Control

    func stop() {
        shouldStop = true
    }

    func clear() {
        guard let context else { return }
        llama_memory_clear(llama_get_memory(context), true)
    }

    // MARK: - Cleanup

    private func cleanup() {
        if let sampling {
            llama_sampler_free(sampling)
            self.sampling = nil
        }
        if let context {
            llama_free(context)
            self.context = nil
        }
        if let model {
            llama_model_free(model)
            self.model = nil
        }
        vocab = nil
    }
}

// MARK: - Batch Helper

private func batchAdd(_ batch: inout llama_batch, token: llama_token, pos: llama_pos, seqIds: [llama_seq_id], logits: Bool) {
    let i = Int(batch.n_tokens)
    batch.token[i] = token
    batch.pos[i] = pos
    batch.n_seq_id[i] = Int32(seqIds.count)
    for (j, seqId) in seqIds.enumerated() {
        batch.seq_id[i]![j] = seqId
    }
    batch.logits[i] = logits ? 1 : 0
    batch.n_tokens += 1
}

// MARK: - Errors

enum LlamaError: LocalizedError {
    case modelLoadFailed
    case vocabLoadFailed
    case contextCreateFailed
    case generationFailed

    var errorDescription: String? {
        switch self {
        case .modelLoadFailed: "Failed to load the model file."
        case .vocabLoadFailed: "Failed to load model vocabulary."
        case .contextCreateFailed: "Failed to create inference context."
        case .generationFailed: "Text generation failed."
        }
    }
}
