---
title: "feat: On-Device LLM Chat for iOS"
type: feat
status: completed
date: 2026-04-01
origin: docs/brainstorms/2026-04-01-local-llm-ios-requirements.md
---

# feat: On-Device LLM Chat for iOS

## Overview

Build a native iOS app (Swift/SwiftUI) that runs a large language model entirely on-device using llama.cpp. The app downloads a quantized GGUF model on first launch, then provides a streaming chat interface that works fully offline. Targets iPhone 13+ with broad device support via smaller quantized models.

## Problem Statement

Users want private, offline-capable LLM chat without sending data to cloud APIs. This app serves as an exploration platform for on-device LLM capabilities -- both interactive chat and behind-the-scenes text processing -- running entirely on the user's device with zero network dependency after initial model download.

Key decisions from brainstorming (see origin: `docs/brainstorms/2026-04-01-local-llm-ios-requirements.md`):
- **llama.cpp** over MLX Swift or Core ML -- best performance, broadest device/model support
- **Download on first launch** over bundling -- keeps install size small (~50MB)
- **Broad device support** (iPhone 13+) over cutting-edge only -- using Q4-quantized 1-3B models

## Proposed Solution

A SwiftUI app with three core layers:

1. **Inference Engine** -- Swift actor wrapping llama.cpp via the official XCFramework, providing thread-safe token generation via `AsyncStream`
2. **Model Manager** -- Handles model download (URLSession background tasks with resume support), storage, and integrity validation
3. **Chat UI** -- SwiftUI conversation interface with streaming token display, conversation persistence, and stop-generation support

## Technical Approach

### Architecture

```
┌─────────────────────────────────────────┐
│              SwiftUI Views              │
│  (ChatView, DownloadView, SettingsView) │
├─────────────────────────────────────────┤
│            ChatViewModel                │
│  (@Observable, @MainActor)              │
├──────────────────┬──────────────────────┤
│  LlamaEngine     │  ModelManager        │
│  (Swift Actor)   │  (Download + Storage)│
│  - load model    │  - background DL     │
│  - generate()    │  - resume support    │
│  - stop()        │  - integrity check   │
│  - clear()       │  - disk management   │
├──────────────────┴──────────────────────┤
│  llama.cpp XCFramework (Metal GPU)      │
└─────────────────────────────────────────┘
```

**Pattern mapping for Android developers:**
- SwiftUI `@Observable` = Jetpack Compose State
- Swift `actor` = Coroutine-safe singleton
- `AsyncStream<String>` = Kotlin `Flow<String>`
- MVVM pattern carries over directly
- No DI framework needed -- Swift environment injection or simple init-based DI

### Implementation Phases

#### Phase 1: Project Setup and Inference Engine

**Goal:** Xcode project with llama.cpp running, generating text from a hardcoded prompt.

**Tasks:**
- [ ] Create Xcode project with SwiftUI App lifecycle, targeting iOS 17+, iPhone only
- [ ] Initialize git repo with Swift `.gitignore` (exclude `DerivedData/`, `.build/`, `*.xcuserstate`)
- [ ] Integrate llama.cpp XCFramework via SPM binary target (from official releases, e.g., `llama-b5451-xcframework.zip`)
- [ ] Create bridging header for `os/proc.h` (needed for `os_proc_available_memory()`)
- [ ] Add entitlements: `com.apple.developer.kernel.increased-memory-limit` and `com.apple.developer.kernel.extended-virtual-addressing`
- [ ] Implement `LlamaEngine` Swift actor wrapping the C API:

```swift
// LlamaEngine.swift
actor LlamaEngine {
    private var model: OpaquePointer?   // llama_model*
    private var context: OpaquePointer? // llama_context*
    private var sampling: UnsafeMutablePointer<llama_sampler>?
    private(set) var isGenerating: Bool = false

    func loadModel(at path: String) throws
    func generate(prompt: String) -> AsyncStream<String>
    func stop()
    func clear()
}
```

- [ ] Configure Metal GPU offloading (`n_gpu_layers = 99` on device, `0` on simulator)
- [ ] Set thread count: `max(2, ProcessInfo.processInfo.activeProcessorCount - 2)`, capped at 8
- [ ] Set default context size: 2048 tokens
- [ ] Configure sampler chain: temperature 0.4, distribution sampler
- [ ] Verify inference works with a manually placed GGUF file in the app sandbox

**Success criteria:** App loads a model and streams tokens to the Xcode console on a physical device.

#### Phase 2: Model Download Manager

**Goal:** First-launch experience that downloads a model with progress UI, resume support, and integrity validation.

**Tasks:**
- [ ] Implement `ModelManager` class with `URLSessionConfiguration.background`:

```swift
// ModelManager.swift
class ModelManager: NSObject, ObservableObject, URLSessionDownloadDelegate {
    @Published var downloadProgress: Double = 0
    @Published var downloadState: DownloadState = .notStarted
    @Published var modelReady: Bool = false

    enum DownloadState {
        case notStarted, downloading, paused, completed, failed(Error)
    }

    func startDownload()
    func resumeDownload()
    func cancelDownload()
    func validateModel() -> Bool
}
```

- [ ] Store model in `Library/Application Support/models/` with `isExcludedFromBackup = true`
- [ ] Implement download resume via `cancelByProducingResumeData` / `downloadTask(withResumeData:)`
- [ ] Persist resume data to disk (survives app termination)
- [ ] Validate downloaded model: check file size matches expected, validate GGUF magic bytes header
- [ ] Handle corrupt/incomplete files: delete and re-trigger download flow
- [ ] Handle app relaunch during background download: recreate URLSession with same identifier in AppDelegate
- [ ] Default model: **Qwen 3 1.7B Q4_K_M** (~1.1GB) from Hugging Face direct URL:
  `https://huggingface.co/Qwen/Qwen3-1.7B-GGUF/resolve/main/qwen3-1.7b-q4_k_m.gguf?download=true`
- [ ] Show download size before starting (display "~1.1 GB download required")
- [ ] Detect cellular vs Wi-Fi: warn user on cellular before proceeding
- [ ] Check available disk space before download: require at least 2x model size free
- [ ] Create `DownloadView` SwiftUI screen with progress bar, size info, and cancel button

**Success criteria:** Model downloads reliably, survives app backgrounding/termination, resumes after interruption.

#### Phase 3: Chat UI with Streaming

**Goal:** Full chat interface with streaming token output, conversation persistence, and stop button.

**Tasks:**
- [ ] Implement `ChatViewModel`:

```swift
// ChatViewModel.swift
@Observable
@MainActor
class ChatViewModel {
    var messages: [ChatMessage] = []
    var currentResponse: String = ""
    var isGenerating: Bool = false
    var isModelLoading: Bool = false

    func send(message: String) async
    func stopGeneration()
    func clearConversation()
}
```

- [ ] Create `ChatMessage` model:

```swift
struct ChatMessage: Identifiable, Codable {
    let id: UUID
    let role: Role
    var content: String
    let timestamp: Date
    enum Role: String, Codable { case user, assistant, system }
}
```

- [ ] Build `ChatView` with:
  - ScrollView with message bubbles (user on right, assistant on left)
  - Text input field with send button
  - Stop button visible during generation (replaces send button)
  - Auto-scroll to bottom as tokens stream in
  - "Preparing model..." loading indicator on cold start (model load takes 5-15s)
- [ ] Implement streaming: `LlamaEngine.generate()` returns `AsyncStream<String>`, ChatViewModel consumes with `for await`
- [ ] Apply chat template for the model (Qwen3 uses ChatML format):
  ```
  <|im_start|>system\n{system_prompt}<|im_end|>\n
  <|im_start|>user\n{user_message}<|im_end|>\n
  <|im_start|>assistant\n
  ```
- [ ] Default system prompt: "You are a helpful assistant running locally on this device. Be concise and helpful."
- [ ] Persist current conversation to JSON file in Application Support (single conversation, v1)
- [ ] Restore conversation on app relaunch
- [ ] Context window management: 2048 tokens max. When conversation exceeds limit, truncate oldest messages from the LLM context (keep them visible in scroll history for the user)
- [ ] Handle app backgrounding during inference: pause generation, display partial response, offer "Continue" button on return
- [ ] Long-press on message to copy text

**Success criteria:** Tokens stream smoothly, UI stays responsive, conversation persists across launches, stop button works.

#### Phase 4: Device Capability and Error Handling

**Goal:** Graceful behavior across device tiers and robust error handling for all failure modes.

**Tasks:**
- [ ] Implement device capability detection:

```swift
// DeviceCapability.swift
struct DeviceCapability {
    static var totalRAMGB: Double {
        Double(ProcessInfo.processInfo.physicalMemory) / (1024 * 1024 * 1024)
    }
    static var availableMemoryMB: Int {
        os_proc_available_memory() / (1024 * 1024)
    }
    static var isModelSupported: Bool {
        totalRAMGB >= 4.0  // Minimum for Q4 1.7B model
    }
}
```

- [ ] On first launch: check if device has >= 4GB RAM. If not, show a clear message that the device is not supported
- [ ] If device has < 6GB RAM, show warning: "Performance may be limited on this device"
- [ ] Register for `UIApplication.didReceiveMemoryWarningNotification`:
  - If generating: cancel inference, release KV cache via `llama_memory_clear()`
  - Show user message: "Memory pressure detected. Response was interrupted."
  - Offer retry button
- [ ] Error handling for all failure states:

| Error State | User-Facing Behavior |
|---|---|
| Download failed (network) | "Download failed. Check your connection." + Retry button |
| Download failed (disk full) | "Not enough storage. Free up X GB and try again." |
| Model file missing/corrupt | Re-enter download flow automatically |
| Model load failed (OOM) | "Unable to load model. Close other apps and try again." |
| Inference failed | "Something went wrong. Try sending your message again." |

- [ ] Create minimal `SettingsView` with:
  - Model info (name, size, quantization)
  - Storage used by model
  - "Delete model" button (returns to download flow)
  - "Clear conversation" button
  - "Clear all data" button (model + conversation)

**Success criteria:** App never crashes from memory pressure or missing model. All error states show actionable user messages.

#### Phase 5: Polish and App Flow

**Goal:** Smooth end-to-end experience from install to first chat.

**Tasks:**
- [ ] Implement `AppCoordinator` / root navigation:
  - If model not downloaded → `DownloadView`
  - If model downloaded but not loaded → loading state → `ChatView`
  - If model loaded → `ChatView`
- [ ] Add app icon and launch screen
- [ ] Accessibility:
  - VoiceOver labels on all interactive elements
  - Dynamic Type support for chat text
  - Stop button accessible via VoiceOver
- [ ] Add `NWPathMonitor` network monitoring: detect connectivity changes during download
- [ ] Handle first-time user with no network: show "Connect to Wi-Fi to download the AI model" with explanation
- [ ] Test on physical devices: iPhone 13 (6GB), iPhone 15 Pro (8GB) at minimum

**Success criteria:** Smooth first-launch-to-first-chat flow. VoiceOver navigable. Works on iPhone 13.

## Alternative Approaches Considered

1. **LocalLLMClient (tattn/LocalLLMClient)** -- Higher-level Swift wrapper supporting llama.cpp + MLX + FoundationModels backends. Simpler API, built-in download support. Rejected for v1 because: less control over inference configuration, adds a dependency layer that may obscure llama.cpp behavior during exploration. Good candidate if the official approach proves too cumbersome.

2. **MLX Swift** -- Apple's own ML framework. Rejected: less mature on iOS, narrower device support, smaller model ecosystem (see origin: brainstorm key decisions).

3. **Core ML via swift-transformers** -- Hugging Face's Swift package. Rejected: slower autoregressive generation, fewer GGUF models available, fragile conversion process (see origin: brainstorm key decisions).

4. **Hugging Face swift-huggingface SDK for downloads** -- Provides a Swift client for downloading from HF Hub with resume support and caching. Not used in v1 to minimize dependencies; direct URLSession with HF URLs is simpler and sufficient. Consider for v2 if model browsing is added.

## Acceptance Criteria

### Functional Requirements

- [ ] App downloads Qwen 3 1.7B Q4_K_M on first launch with progress indication
- [ ] Download resumes after interruption (app backgrounded, network loss, app killed)
- [ ] Model loads and generates text on iPhone 13 (6GB RAM, A15)
- [ ] Chat UI streams tokens as generated (not batch)
- [ ] User can stop generation mid-response
- [ ] Conversation persists across app launches
- [ ] Works fully offline after model download
- [ ] Graceful error messages for all failure modes (network, disk, memory, corrupt model)
- [ ] Memory pressure warning triggers inference cancellation, not a crash

### Non-Functional Requirements

- [ ] Target: 8-15 tokens/second on iPhone 13 (A15, 6GB)
- [ ] Model loading time under 15 seconds on cold start
- [ ] App install size under 50MB (model not bundled)
- [ ] UI remains responsive during inference (no main thread blocking)
- [ ] VoiceOver accessible
- [ ] Dynamic Type supported

### Quality Gates

- [ ] Tested on physical iPhone 13 and iPhone 15 Pro
- [ ] Memory pressure simulation tested (Xcode memory debugger)
- [ ] Download interruption/resume tested
- [ ] Offline mode tested (airplane mode after download)

## Dependencies & Prerequisites

- **llama.cpp XCFramework** -- from [ggml-org/llama.cpp releases](https://github.com/ggml-org/llama.cpp/releases) (e.g., b5451+)
- **Qwen 3 1.7B Q4_K_M GGUF** -- hosted on Hugging Face Hub
- **Xcode 16+** -- for iOS 17 SDK, Swift 5.10+, Metal support
- **Physical iOS device** -- simulator cannot test Metal inference or realistic memory constraints
- **Apple Developer account** -- for entitlements and device testing

## Risk Analysis & Mitigation

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Model too large for 4GB devices | Medium | Users on iPhone 12/SE can't use app | Show unsupported device message; consider Qwen 3 0.6B Q4_K_M as fallback in v2 |
| llama.cpp XCFramework build issues | Low | Blocks development | Fall back to LocalLLMClient wrapper which handles XCFramework internally |
| Hugging Face download rate limiting | Low | Slow/failed downloads | Implement retry with exponential backoff; consider alternate CDN for production |
| Memory crashes on constrained devices | Medium | App killed by iOS | Aggressive memory monitoring, inference cancellation on warning, increased-memory-limit entitlement |
| Model quality disappointing at 1.7B | Medium | Poor user experience | Q4_K_M preserves quality well; can swap model without architecture changes |

## Key Technical References

### APIs and Frameworks
- `llama_model_load_from_file()`, `llama_init_from_model()`, `llama_decode()`, `llama_sampler_sample()` -- core llama.cpp C API
- `llama_vocab_is_eog()` -- end-of-generation detection
- `llama_memory_clear()` -- KV cache reset
- `ProcessInfo.processInfo.physicalMemory` -- total device RAM (UInt64)
- `os_proc_available_memory()` -- available memory at runtime (requires bridging header for `os/proc.h`)
- `URLSessionConfiguration.background(withIdentifier:)` -- background downloads
- `URLSessionDownloadDelegate` -- progress and completion callbacks
- `NWPathMonitor` -- network connectivity monitoring

### Configuration Constants
- `n_gpu_layers = 99` (device) / `0` (simulator) -- Metal GPU offloading
- `n_threads = max(2, min(8, activeProcessorCount - 2))` -- inference threads
- `n_ctx = 2048` -- context window size
- Temperature: 0.4, sampler seed: 1234

### Model Details
- **Default model:** Qwen 3 1.7B Q4_K_M
- **File size:** ~1.1 GB
- **Quantization:** Q4_K_M (4-bit, K-quant variant -- preserves salient weights better than Q4_0)
- **Format:** GGUF
- **Source URL:** `https://huggingface.co/Qwen/Qwen3-1.7B-GGUF/resolve/main/qwen3-1.7b-q4_k_m.gguf?download=true`
- **Chat template:** ChatML format (`<|im_start|>role\ncontent<|im_end|>`)

### Reference Implementations
- [llama.cpp official SwiftUI example](https://github.com/ggml-org/llama.cpp/tree/master/examples/llama.swiftui) -- LibLlama.swift actor pattern, LlamaState view model
- [LocalLLMClient](https://github.com/tattn/LocalLLMClient) -- higher-level Swift wrapper (candidate for simplification in v2)
- [swift-huggingface](https://github.com/huggingface/swift-huggingface) -- HF Hub Swift SDK (candidate for v2 model browsing)

## Future Considerations (v2+)

- Multiple model support with model picker (R5 fully realized)
- Smaller model option for 4GB devices (Qwen 3 0.6B Q4_K_M)
- Apple FoundationModels framework as zero-download fallback on iOS 26+
- Multi-conversation history
- System prompt customization
- iPad support with adaptive layout
- Hugging Face Hub browsing for model discovery
- KV cache quantization (Q4_0) for further performance gains

## Sources & References

### Origin

- **Origin document:** [docs/brainstorms/2026-04-01-local-llm-ios-requirements.md](docs/brainstorms/2026-04-01-local-llm-ios-requirements.md) -- Key decisions carried forward: llama.cpp over MLX/CoreML, download-on-first-launch over bundling, broad device support (iPhone 13+) over cutting-edge only.

### External References

- [llama.cpp GitHub](https://github.com/ggml-org/llama.cpp) -- inference engine
- [llama.cpp iOS example](https://github.com/ggml-org/llama.cpp/tree/master/examples/llama.swiftui) -- reference SwiftUI app
- [llama.cpp A-series benchmarks](https://github.com/ggml-org/llama.cpp/discussions/4508) -- performance data by chip
- [Practical GGUF Quantization Guide](https://enclaveai.app/blog/2025/11/12/practical-quantization-guide-iphone-mac-gguf/) -- quantization tradeoffs
- [Apple: increased-memory-limit entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.kernel.increased-memory-limit)
- [Apple: os_proc_available_memory](https://developer.apple.com/documentation/os/3191911-os_proc_available_memory)
- [WWDC23: Build robust resumable file transfers](https://developer.apple.com/videos/play/wwdc2023/10006/)
