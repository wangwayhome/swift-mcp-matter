import Foundation
import SwiftUI

enum AppVersion {
    static let current = "1.3.0"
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
                  swift-mcp-matter --schema-only        仅通过 stdio 检查本程序的工具定义，拒绝所有工具调用
                  swift-mcp-matter --desktop            启动 Matter Desk
                  swift-mcp-matter --inspect-ha FILE    离线分析 HA 单设备诊断 JSON
                  swift-mcp-matter --ha-reference FILE  为 compare_ha_snapshot 提取精简对照 JSON
                  swift-mcp-matter --compare-profiles BEFORE AFTER
                                                        离线比较两份能力清单 JSON
                  swift-mcp-matter --trace-summary TRACE.json
                                                        离线检查回放的序号与测量项
                  swift-mcp-matter --watch-summary       临时加入桌面端各设备的订阅，按列表序号汇总计数
                  swift-mcp-matter --record-watch SAMPLE SECONDS OUT.matterlog
                                                        连接运行中的桌面端，保存第 N 台设备订阅 0–86400 秒
                  swift-mcp-matter --record-group 1,2,3 SECONDS NEW_DIR [PART_SIZE]
                                                        录制 1–16 台设备，0–259200 秒，每卷 512/4096/16384(默认)/65536 条
                  swift-mcp-matter --group-summary DIR  核对多设备分卷、记录范围与结束原因
                  swift-mcp-matter --group-report DIR OUT.html
                                                        离线查看多设备活动时间轴
                  swift-mcp-matter --archive-summary FILE.matterlog
                                                        离线核对连续归档的范围、计数和结束原因
                  swift-mcp-matter --archive-join NEW.matterlog INPUT1 INPUT2 [INPUT...]
                                                        核对同一次订阅的 2–8 份重叠归档，确认同源后使用
                  swift-mcp-matter --archive-extract FILE.matterlog FIRST LIMIT OUT.json
                                                        按原始起始序号提取回放，最多 16384 条
                  swift-mcp-matter --activity-report INPUT OUT.html
                                                        从连续归档或回放 JSON 生成离线活动报告
                  swift-mcp-matter --ha-history-reference HISTORY.csv ENTITY
                                                        生成不含实体名的单项历史数据
                  swift-mcp-matter --compare-ha-history INPUT EP KEY HISTORY.csv ENTITY [WINDOW_MS]
                                                        对照回放 JSON 或整份 .matterlog，默认窗口 2000 毫秒
                  swift-mcp-matter --history-report INPUT HISTORY.csv OUT.html EP KEY ENTITY [EP KEY ENTITY ...]
                                                        用回放 JSON 或整份 .matterlog 创建 1–6 项离线交互报告
                  swift-mcp-matter --version            显示版本
                  swift-mcp-matter --help               显示帮助

                控制器数据位于 ~/Library/Application Support/SwiftMCPMatter
                整份归档也可以使用多设备归档内的 device-序号 子目录。离线分析不会启动控制器或访问网络。
                """
            )
            return
        }
        if args == ["--version"] { print(AppVersion.current); return }
        if args.first == "--schema-only" {
            guard args.count == 1 else { Log.error("用法 --schema-only"); Foundation.exit(1) }
            do {
                try await MatterMCPServer.$schemaOnly.withValue(true) { try await MatterMCPServer.run() }
            } catch { Log.error("无法完成本地协议检查"); Foundation.exit(1) }
            return
        }
        if args.first == "--watch-summary" {
            do {
                guard args.count == 1 else { throw MatterError.invalidArgument("用法 --watch-summary") }
                print(try await RecordingCommand.summary())
            } catch {
                Log.error((error as? MatterError)?.localizedDescription ?? "无法读取桌面订阅，请检查连接和版本")
                Foundation.exit(1)
            }
            return
        }
        if args.first == "--record-group" || args.first == "--group-summary" {
            do {
                let summary: GroupSummary
                if args.first == "--record-group" {
                    summary = try await RecordingCommand.group(args)
                } else {
                    guard args.count == 2 else { throw MatterError.invalidArgument("用法 --group-summary 归档目录") }
                    summary = try GroupSummary(ArchiveGroup.open(URL(fileURLWithPath: args[1], isDirectory: true)))
                }
                print(try MatterJSON.stringify(summary.json))
                if !summary.complete { Foundation.exit(1) }
            } catch {
                Log.error((error as? MatterError)?.localizedDescription ?? "未能访问多设备归档，请检查目录或桌面连接")
                Foundation.exit(1)
            }
            return
        }
        if args.first == "--record-watch" {
            do {
                let result = try await RecordingCommand.run(args)
                print(try MatterJSON.stringify(result.json))
                if result.end == .disconnected || result.end == .gap { Foundation.exit(1) }
            } catch {
                Log.error((error as? MatterError)?.localizedDescription ?? "无法读取桌面订阅，请检查连接和版本")
                Foundation.exit(1)
            }
            return
        }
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
