import SwiftUI

struct SettingsView: View {
    @ObservedObject var modelManager: ModelManager
    var onClearConversation: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var showDeleteModelAlert = false
    @State private var showClearAllAlert = false

    var body: some View {
        NavigationStack {
            List {
                Section("Model") {
                    LabeledContent("Name", value: "Gemma 4 E2B IT")
                    LabeledContent("Quantization", value: "Q4_K_M")
                    LabeledContent("Size on disk", value: modelManager.modelSizeOnDisk)
                }

                Section("Device") {
                    LabeledContent("RAM", value: String(format: "%.1f GB", DeviceCapability.totalRAMGB))
                    LabeledContent("Available", value: "\(DeviceCapability.availableMemoryMB) MB")

                    if let warning = DeviceCapability.performanceWarning {
                        Label(warning, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                            .font(.footnote)
                    }
                }

                Section {
                    Button("Clear Conversation", role: .destructive) {
                        onClearConversation()
                        dismiss()
                    }

                    Button("Delete Model") {
                        showDeleteModelAlert = true
                    }
                    .foregroundStyle(.red)

                    Button("Clear All Data") {
                        showClearAllAlert = true
                    }
                    .foregroundStyle(.red)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Delete Model?", isPresented: $showDeleteModelAlert) {
                Button("Delete", role: .destructive) {
                    modelManager.deleteModel()
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The model will need to be downloaded again (~2.3 GB).")
            }
            .alert("Clear All Data?", isPresented: $showClearAllAlert) {
                Button("Clear All", role: .destructive) {
                    onClearConversation()
                    modelManager.deleteModel()
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This will delete the model and all conversation history.")
            }
        }
    }
}
