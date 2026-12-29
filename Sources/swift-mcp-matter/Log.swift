import Foundation

enum Log {
    static func info(_ message: String) {
        fputs("[swift-mcp-matter] \(message)\n", stderr)
    }

    static func error(_ message: String) {
        fputs("[swift-mcp-matter] error: \(message)\n", stderr)
    }
}
