import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class ArchiveRecording: ObservableObject {
    @Published private(set) var node: UInt64?
    @Published private(set) var title = ""
    @Published private(set) var output: URL?
    @Published private(set) var stats: ArchiveStats?
    @Published private(set) var stopping = false
    @Published private(set) var problem: String?
    @Published private(set) var deadline: Date?
    private var task: Task<Void, Never>?
    var active: Bool { task != nil }

    func chooseFile() -> URL? {
        Self.chooseDestination(prefix: "matter", title: "保存订阅归档",
            message: "将先保存当前保留的记录，再追加新变化。文件含实际时间和读数，请选择本机私有目录中的新文件。")
    }

    static func chooseDestination(prefix: String, title: String, message: String) -> URL? {
        let panel = NSSavePanel()
        panel.title = title
        panel.message = message
        panel.canCreateDirectories = true
        // The panel supplies the suffix for this dynamic type. A pre-suffixed
        // name can otherwise become filename.matterlog.matterlog on disk.
        panel.allowedContentTypes = [.matterLog]
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = "\(prefix)-\(Date().epochMS)"
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return url.pathExtension.isEmpty ? url.appendingPathExtension("matterlog") : url
    }

    func start(node: UInt64, title: String, to url: URL, seconds: Int,
               read: @escaping ArchiveRecorder.Source) {
        guard !active else { return }
        self.node = node
        self.title = title
        output = url
        stats = nil
        stopping = false
        problem = nil
        deadline = Date().addingTimeInterval(Double(seconds))
        task = Task { [weak self] in
            do {
                let result = try await ArchiveRecorder.run(to: url, seconds: seconds, read: read) { [weak self] state in
                    await self?.update(state)
                }
                self?.stats = result
            } catch {
                self?.problem = error.localizedDescription
            }
            self?.task = nil
            self?.node = nil
            self?.deadline = nil
            self?.stopping = false
        }
    }

    private func update(_ value: ArchiveStats) { stats = value }

    func stop() async {
        guard let task else { return }
        stopping = true
        task.cancel()
        await task.value
    }

    func dismiss() {
        guard !active else { return }
        output = nil
        stats = nil
        problem = nil
    }
}

extension UTType {
    static let matterLog = UTType(filenameExtension: "matterlog") ?? .data
}
