import SwiftUI

struct DownloadView: View {
    @ObservedObject var modelManager: ModelManager

    @State private var showCellularAlert = false

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            Image(systemName: "brain")
                .font(.system(size: 64))
                .foregroundStyle(.tint)

            VStack(spacing: 8) {
                Text("Local AI Chat")
                    .font(.largeTitle.bold())
                Text("Private, offline AI on your device")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 16) {
                switch modelManager.downloadState {
                case .notStarted:
                    notStartedView
                case .downloading:
                    downloadingView
                case .paused:
                    pausedView
                case .failed(let message):
                    failedView(message: message)
                case .completed:
                    EmptyView()
                }
            }
            .padding(.horizontal)

            Spacer()
            Spacer()
        }
        .padding()
        .alert("Cellular Data Warning", isPresented: $showCellularAlert) {
            Button("Download Anyway") {
                modelManager.startDownload()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will download ~2.3 GB over cellular data. We recommend connecting to Wi-Fi first.")
        }
    }

    // MARK: - Subviews

    private var notStartedView: some View {
        VStack(spacing: 16) {
            VStack(spacing: 4) {
                Text("Download AI Model")
                    .font(.headline)
                Text("Gemma 4 E2B \u{2022} ~2.3 GB download")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("The model runs entirely on your device. No data is sent to the cloud.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button(action: beginDownload) {
                Label("Download Model", systemImage: "arrow.down.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }

    private var downloadingView: some View {
        VStack(spacing: 12) {
            ProgressView(value: modelManager.downloadProgress) {
                Text("Downloading model...")
                    .font(.headline)
            } currentValueLabel: {
                Text("\(Int(modelManager.downloadProgress * 100))%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button("Cancel", role: .destructive) {
                modelManager.cancelDownload()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private var pausedView: some View {
        VStack(spacing: 12) {
            Text("Download paused")
                .font(.headline)

            Button(action: beginDownload) {
                Label("Resume Download", systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }

    private func failedView(message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title)
                .foregroundStyle(.orange)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button(action: beginDownload) {
                Label("Retry", systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }

    // MARK: - Actions

    private func beginDownload() {
        if modelManager.isOnCellular {
            showCellularAlert = true
        } else {
            modelManager.startDownload()
        }
    }
}
