import Foundation
import Matter

final class MatterStorage: NSObject, MTRStorage, @unchecked Sendable {
    private let directory: URL
    private let lock = NSLock()

    init(directory: URL) {
        self.directory = directory
    }

    func storageData(forKey key: String) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return try? Data(contentsOf: fileURL(for: key))
    }

    func setStorageData(_ value: Data, forKey key: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        do {
            try value.write(to: fileURL(for: key), options: .atomic)
            return true
        } catch {
            return false
        }
    }

    func removeStorageData(forKey key: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let url = fileURL(for: key)
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        do {
            try FileManager.default.removeItem(at: url)
            return true
        } catch {
            return false
        }
    }

    private func fileURL(for key: String) -> URL {
        let safe = key.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? UUID().uuidString
        return directory.appendingPathComponent(safe)
    }
}
