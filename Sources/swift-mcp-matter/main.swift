import Foundation
import SwiftUI

enum AppVersion {
    static let current = "1.1.0"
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
                  swift-mcp-matter --ha-reference FILE  为 compare_ha_snapshot 提取精简对照 JSON
                  swift-mcp-matter --compare-profiles BEFORE AFTER
                                                        离线比较两份能力清单 JSON
                  swift-mcp-matter --trace-summary TRACE.json
                                                        离线检查回放的序号与测量项
                  swift-mcp-matter --ha-history-reference HISTORY.csv ENTITY
                                                        生成不含实体名的单项历史数据
                  swift-mcp-matter --compare-ha-history TRACE.json EP KEY HISTORY.csv ENTITY [WINDOW_MS]
                                                        对照两端的历史变化，默认窗口 2000 毫秒
                  swift-mcp-matter --history-report TRACE.json HISTORY.csv OUT.html EP KEY ENTITY [EP KEY ENTITY ...]
                                                        创建 1–6 个测量项的离线交互报告
                  swift-mcp-matter --version            显示版本
                  swift-mcp-matter --help               显示帮助

                控制器数据位于 ~/Library/Application Support/SwiftMCPMatter
                离线分析不会启动控制器或访问网络。
                """
            )
            return
        }
        if args == ["--version"] { print(AppVersion.current); return }
        if let command = args.first, ReplayCommand.flags.contains(command) {
            do { print(try ReplayCommand.run(args)) }
            catch { Log.error(error.localizedDescription); Foundation.exit(1) }
            return
        }
        if args.first == "--compare-profiles" {
            do {
                guard args.count == 3 else {
                    throw MatterError.invalidArgument("用法 swift-mcp-matter --compare-profiles BEFORE AFTER")
                }
                let before = try CapabilityProfile.load(URL(fileURLWithPath: args[1]))
                let after = try CapabilityProfile.load(URL(fileURLWithPath: args[2]))
                print(try MatterJSON.stringify(ProfileDiff(before, after).json))
                return
            } catch {
                Log.error(error.localizedDescription)
                Foundation.exit(1)
            }
        }
        if args.first == "--inspect-ha" || args.first == "--ha-reference" {
            do {
                guard args.count == 2 else { throw MatterError.invalidArgument("用法 swift-mcp-matter \(args[0]) FILE") }
                let summary = try HomeAssistantSnapshot.load(URL(fileURLWithPath: args[1]))
                if args[0] == "--ha-reference" { print(try HAReference(summary).text) }
                else { print(try MatterJSON.stringify(summary.json)) }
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
