import Foundation
import Network

@MainActor
class ModelManager: NSObject, ObservableObject {

    static let shared = ModelManager()

    // MARK: - Published State

    @Published var downloadProgress: Double = 0
    @Published var downloadState: DownloadState = .notStarted
    @Published private(set) var modelReady: Bool = false

    enum DownloadState: Equatable {
        case notStarted
        case downloading
        case paused
        case completed
        case failed(String)

        static func == (lhs: DownloadState, rhs: DownloadState) -> Bool {
            switch (lhs, rhs) {
            case (.notStarted, .notStarted),
                (.downloading, .downloading),
                (.paused, .paused),
                (.completed, .completed):
                return true
            case (.failed(let a), .failed(let b)):
                return a == b
            default:
                return false
            }
        }
    }

    // MARK: - Model Configuration

    static let modelFileName = "gemma-4-E2B-it-Q3_K_S.gguf"
    static let modelDownloadURL = URL(string: "https://huggingface.co/unsloth/gemma-4-E2B-it-GGUF/resolve/main/gemma-4-E2B-it-Q3_K_S.gguf?download=true")!
    static let expectedModelSize: Int64 = 2_445_644_928 // ~2.3 GB
    static let ggufMagicBytes: [UInt8] = [0x47, 0x47, 0x55, 0x46] // "GGUF"

    private static let sessionIdentifier = "com.localllm.model-download"
    private static let resumeDataKey = "ModelDownloadResumeData"

    // MARK: - Private

    private var backgroundSession: URLSession!
    private var downloadTask: URLSessionDownloadTask?
    private let pathMonitor = NWPathMonitor()
    private(set) var isOnCellular: Bool = false

    // MARK: - Init

    override init() {
        super.init()

        let config = URLSessionConfiguration.background(withIdentifier: Self.sessionIdentifier)
        config.isDiscretionary = false
        config.sessionSendsLaunchEvents = true
        backgroundSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)

        pathMonitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                self?.isOnCellular = path.usesInterfaceType(.cellular)
            }
        }
        pathMonitor.start(queue: DispatchQueue(label: "NetworkMonitor"))

        checkExistingModel()
        reconnectToExistingDownload()
    }

    // MARK: - Model Path

    var modelDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("models", isDirectory: true)
    }

    var modelPath: URL {
        modelDirectory.appendingPathComponent(Self.modelFileName)
    }

    // MARK: - Public API

    func startDownload() {
        guard downloadState != .downloading else { return }

        // Check disk space
        if !hasSufficientDiskSpace() {
            downloadState = .failed("Not enough storage. Free up at least 2.5 GB and try again.")
            return
        }

        // Check for resume data
        if let resumeData = loadResumeData() {
            downloadTask = backgroundSession.downloadTask(withResumeData: resumeData)
        } else {
            downloadTask = backgroundSession.downloadTask(with: Self.modelDownloadURL)
        }

        downloadTask?.resume()
        downloadState = .downloading
        downloadProgress = 0
    }

    func cancelDownload() {
        downloadTask?.cancel(byProducingResumeData: { [weak self] data in
            if let data {
                self?.saveResumeData(data)
            }
        })
        Task { @MainActor in
            downloadState = .paused
        }
    }

    func deleteModel() {
        try? FileManager.default.removeItem(at: modelPath)
        modelReady = false
        downloadState = .notStarted
        downloadProgress = 0
        clearResumeData()
    }

    func validateModel() -> Bool {
        guard FileManager.default.fileExists(atPath: modelPath.path) else { return false }

        // Check GGUF magic bytes
        guard let handle = try? FileHandle(forReadingFrom: modelPath) else { return false }
        let headerData = handle.readData(ofLength: 4)
        handle.closeFile()

        guard headerData.count == 4 else { return false }
        let bytes = Array(headerData)
        return bytes == Self.ggufMagicBytes
    }

    var modelSizeOnDisk: String {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: modelPath.path),
              let size = attrs[.size] as? Int64 else { return "Unknown" }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    // MARK: - Private Helpers

    private func checkExistingModel() {
        if validateModel() {
            modelReady = true
            downloadState = .completed
        }
    }

    private func reconnectToExistingDownload() {
        backgroundSession.getAllTasks { [weak self] tasks in
            Task { @MainActor in
                if let existingTask = tasks.first(where: { $0.state == .running }) as? URLSessionDownloadTask {
                    self?.downloadTask = existingTask
                    self?.downloadState = .downloading
                }
            }
        }
    }

    private func hasSufficientDiskSpace() -> Bool {
        guard let attrs = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()),
              let freeSpace = attrs[.systemFreeSize] as? Int64 else { return true }
        return freeSpace > Self.expectedModelSize * 2
    }

    private func moveDownloadedFile(from location: URL) {
        do {
            let fm = FileManager.default
            try fm.createDirectory(at: modelDirectory, withIntermediateDirectories: true)

            if fm.fileExists(atPath: modelPath.path) {
                try fm.removeItem(at: modelPath)
            }
            try fm.moveItem(at: location, to: modelPath)

            // Exclude from iCloud backup
            var resourceValues = URLResourceValues()
            resourceValues.isExcludedFromBackup = true
            var mutablePath = modelPath
            try mutablePath.setResourceValues(resourceValues)
        } catch {
            Task { @MainActor in
                self.downloadState = .failed("Failed to save model: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Resume Data Persistence

    private func saveResumeData(_ data: Data) {
        UserDefaults.standard.set(data, forKey: Self.resumeDataKey)
    }

    private func loadResumeData() -> Data? {
        UserDefaults.standard.data(forKey: Self.resumeDataKey)
    }

    private func clearResumeData() {
        UserDefaults.standard.removeObject(forKey: Self.resumeDataKey)
    }
}

// MARK: - URLSessionDownloadDelegate

extension ModelManager: URLSessionDownloadDelegate {

    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let progress = totalBytesExpectedToWrite > 0
            ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
            : 0
        Task { @MainActor in
            self.downloadProgress = progress
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".gguf")
        try? FileManager.default.moveItem(at: location, to: tempURL)

        Task { @MainActor in
            self.moveDownloadedFile(from: tempURL)
            self.clearResumeData()

            if self.validateModel() {
                self.modelReady = true
                self.downloadState = .completed
                self.downloadProgress = 1.0
            } else {
                try? FileManager.default.removeItem(at: self.modelPath)
                self.downloadState = .failed("Downloaded file is invalid. Please try again.")
            }
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let error else { return }

        let nsError = error as NSError
        if nsError.code == NSURLErrorCancelled {
            // User cancelled - resume data already saved
            return
        }

        // Save resume data if available
        if let resumeData = nsError.userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
            Task { @MainActor in
                self.saveResumeData(resumeData)
                self.downloadState = .failed("Download interrupted. Tap retry to continue.")
            }
        } else {
            Task { @MainActor in
                self.downloadState = .failed("Download failed. Check your connection and try again.")
            }
        }
    }
}
