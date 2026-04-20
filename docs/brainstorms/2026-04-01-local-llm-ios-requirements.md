---
date: 2026-04-01
topic: local-llm-ios
---

# On-Device LLM for iOS App

## Problem Frame

Build a native iOS app that runs a large language model entirely on-device using llama.cpp. The app serves as an exploration platform for on-device LLM capabilities — both interactive chat and behind-the-scenes text processing — without requiring network connectivity for inference. It should work across a broad range of iPhones, not just the latest Pro models.

## Requirements

- R1. Run LLM inference fully on-device using llama.cpp (via llama.swift or equivalent Swift wrapper) with Metal GPU acceleration
- R2. Provide a chat/conversation UI where users can interact with the model in real-time with streaming token output
- R3. Download the model on first launch with progress indication — app should not bundle the model binary
- R4. Support quantized models (Q4 or lower) to enable reasonable performance on devices with 4-6GB RAM
- R5. Gracefully handle device capability differences — detect available memory and guide users toward appropriate model sizes
- R6. Work offline after the initial model download — no network required for inference

## Success Criteria

- Model loads and generates text on an iPhone 13 (6GB RAM, A15) with acceptable latency
- Chat UI streams tokens as they are generated (not batch response)
- First-launch model download completes reliably with clear progress feedback
- App remains responsive during inference (no UI freezing)

## Scope Boundaries

- No cloud/API fallback — this is strictly on-device inference
- No fine-tuning or training on-device — inference only
- No model marketplace or multi-model management in v1 — start with one default model
- No Android or cross-platform — native iOS only

## Key Decisions

- **llama.cpp over MLX Swift or Core ML**: Best performance, broadest device support, largest model ecosystem via GGUF format
- **Download on first launch over bundling**: Keeps app install size small (~50MB), avoids App Store size limits, allows updating models independently
- **Broad device support over cutting-edge only**: Target iPhone 13+ rather than just 15 Pro+, using smaller quantized models (1-3B params) as the default

## Outstanding Questions

### Deferred to Planning

- [Affects R1][Needs research] Which Swift wrapper for llama.cpp is most maintained — llama.swift, or direct SPM integration of llama.cpp?
- [Affects R3][Technical] Where to host the model file for download — Hugging Face Hub, custom CDN, or cloud storage?
- [Affects R3][Technical] How to handle download interruption and resumption for large model files
- [Affects R4][Needs research] Which specific default model gives the best quality-to-size ratio for 4-6GB RAM devices (e.g., Phi-3 Mini Q4, Gemma 2 2B Q4, Qwen 2.5 1.5B)?
- [Affects R5][Technical] How to detect available device memory at runtime and map it to model compatibility

## Next Steps

-> `/ce:plan` for structured implementation planning
