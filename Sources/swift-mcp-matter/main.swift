import Foundation
import SwiftUI

enum AppVersion {
    static let current = "0.5.0"
}

@main
enum SwiftMCPMatter {
    @MainActor static func main() async {
        let args = Array(CommandLine.arguments.dropFirst())
        if args.contains("--help") || args.contains("-h") {
            print(
                """
                swift-mcp-matter \(AppVersion.current)

                在 Mac 上用 Matter Desk 或 MCP 客户端管理 Matter 设备。

                  swift-mcp-matter                      通过 stdio 启动 MCP
                  swift-mcp-matter --desktop            启动 Matter Desk
                  swift-mcp-matter --inspect-ha FILE    离线分析 HA 单设备诊断 JSON
                  swift-mcp-matter --version            显示版本
                  swift-mcp-matter --help               显示帮助

                控制器数据位于 ~/Library/Application Support/SwiftMCPMatter
                离线分析不会启动控制器或访问网络。
                """
            )
            return
        }
        if args == ["--version"] { print(AppVersion.current); return }
        if args.first == "--inspect-ha" {
            do {
                guard args.count == 2 else { throw MatterError.invalidArgument("用法 swift-mcp-matter --inspect-ha FILE") }
                let summary = try HomeAssistantSnapshot.load(URL(fileURLWithPath: args[1]))
                print(try MatterJSON.stringify(summary.json))
                return
            } catch {
                Log.error(error.localizedDescription)
                Foundation.exit(1)
            }
        }

        if args.contains("--desktop") || Bundle.main.bundleURL.pathExtension == "app" {
            NSApplication.shared.setActivationPolicy(.regular)
            DesktopApp.main()
            return
        }
        do {
            if try await LocalBridge.forwardIfAvailable() { return }
            try await MatterMCPServer.run()
            await MatterController.shared.finish()
        } catch {
            await MatterController.shared.finish()
            Log.error(error.localizedDescription)
            Foundation.exit(1)
        }
    }
}
