import Foundation

@main
enum SwiftMCPMatter {
    static func main() async {
        if CommandLine.arguments.contains("--help") || CommandLine.arguments.contains("-h") {
            print(
                """
                swift-mcp-matter

                在 Mac 上运行的 Matter MCP 服务器，通过 stdio 与 Cursor、Claude 等客户端通信。

                用法:
                  swift-mcp-matter          启动 MCP 服务器
                  swift-mcp-matter --help   显示帮助

                首次运行会在以下目录创建本地 fabric 密钥:
                  ~/Library/Application Support/SwiftMCPMatter
                """
            )
            return
        }

        do {
            try await MatterMCPServer.run()
        } catch {
            Log.error(error.localizedDescription)
            Foundation.exit(1)
        }
    }
}
