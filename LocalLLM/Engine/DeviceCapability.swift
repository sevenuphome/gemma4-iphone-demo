import Foundation

struct DeviceCapability {
    static var totalRAMGB: Double {
        Double(ProcessInfo.processInfo.physicalMemory) / (1024 * 1024 * 1024)
    }

    static var availableMemoryMB: Int {
        Int(os_proc_available_memory()) / (1024 * 1024)
    }

    static var isModelSupported: Bool {
        totalRAMGB >= 4.0
    }

    static var performanceWarning: String? {
        if totalRAMGB < 4.0 {
            return "This device does not have enough memory to run the AI model."
        } else if totalRAMGB < 6.0 {
            return "Performance may be limited on this device."
        }
        return nil
    }
}
