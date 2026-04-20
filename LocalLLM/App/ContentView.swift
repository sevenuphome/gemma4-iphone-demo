import SwiftUI

struct ContentView: View {
    @StateObject private var modelManager = ModelManager.shared
    @State private var chatViewModel = ChatViewModel()
    @State private var showSettings = false
    @State private var showUnsupported = false

    var body: some View {
        Group {
            if showUnsupported {
                unsupportedDeviceView
            } else if !modelManager.modelReady {
                DownloadView(modelManager: modelManager)
            } else if chatViewModel.isModelLoading {
                modelLoadingView
            } else {
                ChatView(viewModel: chatViewModel)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button {
                                showSettings = true
                            } label: {
                                Image(systemName: "gearshape")
                            }
                        }
                    }
                    .sheet(isPresented: $showSettings) {
                        SettingsView(modelManager: modelManager) {
                            chatViewModel.clearConversation()
                        }
                    }
            }
        }
        .onAppear {
            if !DeviceCapability.isModelSupported {
                showUnsupported = true
                return
            }
            if modelManager.modelReady {
                loadModel()
            }
        }
        .onChange(of: modelManager.modelReady) { _, ready in
            if ready { loadModel() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            handleMemoryWarning()
        }
    }

    // MARK: - Subviews

    private var modelLoadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .controlSize(.large)
            Text("Preparing model...")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text("This may take a few seconds on first launch.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }

    private var unsupportedDeviceView: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundStyle(.orange)
            Text("Device Not Supported")
                .font(.title2.bold())
            Text("This app requires at least 4 GB of RAM to run the AI model. Your device has \(String(format: "%.1f", DeviceCapability.totalRAMGB)) GB.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
    }

    // MARK: - Actions

    private func loadModel() {
        Task {
            await chatViewModel.loadModel(at: modelManager.modelPath.path)
        }
    }

    private func handleMemoryWarning() {
        if chatViewModel.isGenerating {
            chatViewModel.stopGeneration()
            chatViewModel.errorMessage = "Memory pressure detected. Response was interrupted."
        }
    }
}
