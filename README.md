# LocalLLM — Gemma 4 on iPhone

A minimal iOS chat app that runs Google's **Gemma 4 E2B-it** (~2.3B effective
params) entirely **on-device** using llama.cpp. No cloud, no network calls
after the one-time model download. Works offline.

Built to demonstrate what's actually possible on a modern iPhone with a
~2.5 GB quantized model.

## What you get

- Streaming chat UI (SwiftUI)
- First-launch model download with resumable progress
- Metal-accelerated inference via llama.cpp xcframework
- Automatic device-capability gating (RAM check before load)

## Requirements

| | |
|---|---|
| **Device** | iPhone 13 Pro or newer (≥ 6 GB RAM) |
| **iOS** | 17.0+ |
| **Free storage** | ~5 GB (model is ~2.45 GB + headroom) |
| **Xcode** | 16.0+ |
| **Tooling** | `brew install xcodegen` |

Older/smaller-RAM devices will show a capability warning and refuse to load
the model — Gemma 4 E2B won't fit on < 6 GB RAM comfortably.

## Quick start

```bash
git clone <this-repo>
cd localmodelmobileapp
brew install xcodegen          # one-time, if you don't have it
xcodegen generate              # produces LocalLLM.xcodeproj from project.yml
open LocalLLM.xcodeproj
```

In Xcode:

1. Select the **LocalLLM** target → **Signing & Capabilities**
2. Change the bundle ID from `com.perfectappstudio.localllm` to something
   unique in your own Apple Developer team (e.g. `com.<you>.localllm`)
3. Pick your **Team** (Automatically manage signing)
4. Pick your iPhone as the run destination → **⌘R**

First launch the app will download the Gemma 4 GGUF from Hugging Face
(`unsloth/gemma-4-E2B-it-GGUF`) — ~2.45 GB, do it over Wi-Fi. Subsequent
launches load the cached file.

## What's inside

```
LocalLLM/
├── App/           App entry point + entitlements
├── Engine/        LlamaEngine.swift, ModelManager.swift, DeviceCapability.swift
├── Models/        Swift data types for chat messages
├── ViewModels/    Chat state machine
└── Views/         SwiftUI chat UI

Packages/
└── LlamaCpp/      Swift package wrapping the llama.cpp binary xcframework
                   (pinned to upstream release b8777)
```

The `LlamaCpp` package doesn't vendor any binary — it points at
`ggml-org/llama.cpp` GitHub releases via a `.binaryTarget`, so Xcode
fetches the xcframework on first build.

## Model

- **Gemma 4 E2B-it** (Q3_K_S quantization, ~2.45 GB)
- Source: https://huggingface.co/unsloth/gemma-4-E2B-it-GGUF
- Chat template: Gemma 4's `<|turn>role\n…<turn|>` format — **not** the
  Gemma 2/3 `<start_of_turn>` template. Using the wrong template produces
  garbage output.

Want to swap in a different GGUF? Edit `LocalLLM/Engine/ModelManager.swift`
and change `modelFileName` + `modelDownloadURL`. Keep an eye on RAM
budgets — anything over ~3 GB on disk will be tight.

## Performance notes (iPhone 14 Pro, 6 GB RAM)

| | |
|---|---|
| First token | ~3-5 s after prompt submit |
| Decode rate | ~8-12 tok/s (subjective) |
| Peak RAM | ~2.5 GB |
| Thermal state | sustained chat runs warm but stays within spec |

Your mileage will vary on newer SoCs. Neural Engine is not used — this is
pure Metal + Accelerate via llama.cpp.

## Troubleshooting

**App crashes on model load with memory error**
Device probably has < 6 GB RAM. Check `DeviceCapability.swift` — the guard
should catch it before load, but older iOS versions report memory
inconsistently.

**Download fails halfway**
The model fetch is resumable — delete `Documents/<model>.gguf` if it
looks corrupt and retry. SHA256 checksum is verified after download.

**Gibberish output**
Almost always a chat-template mismatch. Confirm you're using the Gemma 4
template (see `LocalLLM/Engine/LlamaEngine.swift`).

## License

Code in this repo: MIT (or whatever you prefer — add a `LICENSE` file).
Gemma 4 weights: Google's Gemma Terms of Use.
llama.cpp: MIT.
