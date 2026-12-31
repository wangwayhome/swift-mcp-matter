# swift-mcp-matter

[English](README.md) · [日本語](README.ja.md) · **简体中文**

**Matter Desk 1.3.0** 包含原生 macOS 应用和本地 MCP 服务。你可以查看 Matter 设备、回放传感器读数，或通过 Codex 和 Cursor 控制灯光。桌面端与全部 36 个 MCP 工具共用基于 Apple `Matter.framework` 的本机控制器。

[40 秒演示](#演示视频) · [直接下载](#直接下载) · [从源码构建](#构建) · [配对设备](#配对局域网设备) · [接入 Codex](#接入-codex) · [接入 Cursor](#接入-cursor) · [MCP 工具](#mcp-工具)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/zh-CN/overview-dark.png">
  <img src="docs/screenshots/zh-CN/overview.png" alt="Matter Desk 简体中文界面，显示九台设备、实时读数、房间与 MCP 权限筛选，左下角可切换语言">
</picture>

*简体中文设备总览，使用演示数据。* [浅色原图](docs/screenshots/zh-CN/overview.png) · [深色原图](docs/screenshots/zh-CN/overview-dark.png) · [查看全部五个视图 →](docs/screenshots.zh-CN.md)

Matter Desk 是独立开发的测试工具，新建控制器使用测试厂商编号 `0xFFF1`。项目不声称已获 Connectivity Standards Alliance 认证或背书。

## 直接下载

**Apple 芯片（arm64）· macOS 15.4 及以上 · 临时签名（ad-hoc），未经 Apple 公证**

1. 从 [GitHub Releases](https://github.com/wangwayhome/swift-mcp-matter/releases) 下载 `Matter-Desk-v1.3.0-macos-arm64.zip` 和对应的 `.sha256` 文件。如暂未提供 ZIP，可按[快速上手](docs/quick-start.md)从源码构建。
2. 在下载目录运行 `shasum -a 256 -c Matter-Desk-v1.3.0-macos-arm64.zip.sha256`。仅在信任来源且结果为 `OK` 时继续。
3. 解压后将 `Matter Desk.app` 拖到「应用程序」。如果首次打开受阻，请前往[系统设置 → 隐私与安全性 → 仍要打开](https://support.apple.com/zh-cn/102445)。也可以在终端运行 `xattr -cr "/Applications/Matter Desk.app"` 清除该应用的扩展属性，再重新打开。

如需使用 MCP，请把独立命令行程序 `swift-mcp-matter` 放在固定位置，在该目录运行 `./swift-mcp-matter --version`。如遇拦截，请在「隐私与安全性」中单独放行。用它的绝对路径替换下文示例中的 `.build/release/swift-mcp-matter`。

## 构建

需要 macOS 15.4 或更高版本、Swift 6.2+ 和含 `Matter.framework` 的 macOS SDK。可使用 Apple Command Line Tools 或 Xcode 26.2+。没有开发工具时，运行 `xcode-select --install`，安装后用 `swift --version` 核对版本。

在仓库根目录构建桌面应用和命令行程序。最后一行打印 MCP 客户端需要的绝对路径。

~~~bash
Scripts/build-app.sh release
open ".build/release/Matter Desk.app"
printf '%s\n' "$PWD/.build/release/swift-mcp-matter"
~~~

首次启动默认为英语。在侧栏底部的 **Language** 或菜单栏的 **Matter Desk → Language** 中可选择 **English**、**简体中文** 或 **日本語**。切换后立即生效，下次启动沿用上次的选择。设备和房间名称保持原样。

如果只需要命令行程序，运行 `swift build -c release` 即可。更新源码后请重新构建并重启客户端。

**本地打包。** 运行 `Scripts/package-release.sh` 构建并验证 ZIP，同时在 `.build/release-dist/` 生成 SHA-256 校验文件和三语发布说明。默认使用临时签名。设置 `SIGN_IDENTITY` 可改用 Developer ID 签名，同时设置 `NOTARY_PROFILE` 会使用对应的钥匙串配置将 ZIP 提交给 Apple 公证。GitHub Release 需手动发布。`Scripts/package.sh` 在 `dist/` 生成的验收包请留在本机。

首次启动时，请允许 macOS 的本地网络访问请求。Mac 和设备需要在同一局域网内。Matter over Thread 设备还需要局域网内可达的 Thread 边界路由器。

服务通过 stdio 通信，直接运行时会等待 MCP 请求，由客户端启动即可。单独使用 CLI 时只有一个进程能持有控制器。需要多个客户端时，先启动桌面端，再启动各 MCP 客户端。应用通过仅限当前用户的 Unix 套接字转发会话，未开放 TCP 端口。可用 `matter_status.desktop` 核对是否连接到桌面端。

## 能做什么

- 扫描局域网里已经入网的 Matter 设备，以及正处于配对模式的设备
- 用二维码内容或手动配对码做 commissioning / Multi-Admin 配对
- 按端点查看设备类型、集群、属性、命令、固件、网络和控制器名额
- 显示温湿度、占用、门磁、电池、功率和电能等读数，支持实时订阅与曲线
- 查看每台设备累计、保留和已覆盖的记录数，回放最近 16,384 条。用[归档中心](docs/archives.md)同时录制最多 16 台设备，自动分卷，在同一时间轴检查各台活动
- 跨分卷回放同一次订阅，核对并合并有重叠的独立归档。每台每次最多保存 262,144 条或 64 MiB
- 查看重启计数、运行时长回退和开关变化。将整份归档或回放片段与 HA 历史 CSV 逐项对照，导出离线交互报告
- 控制开关、亮度、色温、色彩、窗帘、风机和温控器，为每台设备单独设置桌面与 MCP 权限
- 多设备定时采样，记录连接恢复、响应耗时及状态变化，在升级前后对比能力，核对 HA 诊断缓存
- 执行只读验收和可恢复的灯光测试，导出 JSON 或 Markdown 报告
- 读取 Matter 属性、调用集群命令
- 打开配对窗口，把设备再分享给 Apple Home、Home Assistant 或其他控制器

## 演示视频

[英文版](README.md#video-demo) · [日文版](README.ja.md#デモ動画) · **英日双语版**

视频使用演示数据，展示如何调节灯光、回放温度曲线、同时记录多台设备的数据，以及测量设备响应时间。

https://github.com/user-attachments/assets/750aee33-96b8-4a42-a16d-73477e2cdaa4

## 桌面端和验收

[快速上手](docs/quick-start.md) · [订阅统计与归档](docs/archives.md) · [订阅回放与 HA 历史对照](docs/replay.md) · [真机验收与边界](docs/hardware-verification.md)

以下命令运行 Swift 和 Python 3 测试并核对 MCP 工具定义，无需连接设备。

~~~bash
swift test --disable-automatic-resolution
python3 -m unittest discover -s Tests/Scripts
python3 Scripts/verify.py
~~~

配对后，保持同版本的桌面端运行，执行只读真机验收。每次请选择新的报告路径。

~~~bash
python3 Scripts/verify.py --multi --controllers --profiles --report .build/check.json
~~~

- 在「归档中心」选择设备、时长和每卷条数，再选择保存位置。要先保存内存里的数据，可选「仅当前」。打开目录后可导出多设备活动 HTML。详情见[归档说明](docs/archives.md)。
- 进入「订阅回放」查看计数，选中设备后可开始连续归档。也可在桌面端运行期间执行 `.build/release/swift-mcp-matter --watch-summary`，按当前设备列表序号查看统计。归档含真实时间和读数，请留在本机。
- `verify.py` 默认用 `--schema-only` 检查本机二进制的协议和工具定义。真机验收时，桌面与命令行版本需一致。`--live` 读取已配对设备并执行只读验收，`--multi` 还检查并发订阅隔离，`--controllers` 另查厂商授权统计，`--profiles` 将能力清单与独立的 Inspector 读数逐项对比。可选 `--stability-rounds 3 --interval-seconds 5` 进行额外三轮采样并保留本机记录。报告需使用新的路径。脚本不发送控制命令。
- 点击「设备总览 → 控制器总览」可一次核对各台设备的授权、剩余名额和本机所在分组。支持筛选已满设备和导出匿名序号表。列表数量与设备报告不符时，保留未核实状态。
- 在应用中按 ⌘O，或执行 `.build/release/swift-mcp-matter --inspect-ha 设备诊断.json`，可离线查看 HA 导出的单台设备诊断。文件中的节点号不可用于本机控制。选择本机设备并点击「比对实时读数」才会发起网络读取，缓存差异无法证明当前异常。
- 在「验收中心」查看稳定性曲线和历史报告。导出逐轮 JSON 后，运行 `python3 Scripts/stability_report.py run.json report.html` 即可离线查看交互图表、峰值和异常。在某台设备「基线对比」保存、导入或比较版本清单。`--compare-profiles before.json after.json` 可以离线对比。详见[验收中心使用说明](docs/lab.md)。
- 设备的 `read_only` 会同时限制桌面与 MCP。取消只读后，桌面可控制，MCP 仍受 `mcp_access` 限制。`read_only` 仅查看，`control` 只允许六种 `set_*`，`full` 还允许原始命令、实控验收、共享和本机移除。新增可控配对默认 `control`，旧版可控记录保留 `full`，仅桌面可以修改。客户端工具白名单仍单独生效。

## 接入 Codex

**已通过真机验证。** Codex 通过本地 MCP 服务控制了一盏 Matter over Thread 灯，开灯和关灯后都读回了对应状态。Home Assistant 通过 Multi-Admin 连接到同一盏灯，也记录了这两次变化。

在 Mac 上用 [Codex CLI](https://developers.openai.com/codex/mcp) 可以直接启动本地程序。把以下配置加入 `~/.codex/config.toml`，用 `swift-mcp-matter` 的绝对路径替换 `command`。如已有同名配置，请编辑原来的段落。

```toml
[mcp_servers.matter]
command = "/absolute/path/to/swift-mcp-matter/.build/release/swift-mcp-matter"
enabled_tools = ["matter_status", "list_devices", "get_device"]
default_tools_approval_mode = "prompt"
```

运行 `codex mcp get matter` 检查配置。新开 Codex 会话，用 `/mcp` 查看工具，再发送这条指令。

> 只调用 matter_status 和 list_devices。报告控制器是否运行、已配对设备数和可达设备数。省略标识、名称和路径。不要改变设备状态。

如果控制器正在运行且设备列表为空，表示控制器已启动，但当前 fabric 尚无配对记录。请先[在本机配对](#配对局域网设备)。如果报错提到 Application Support，请检查启动客户端的进程是否能写入控制器目录。即使只查询状态，首次初始化也需要写入。

### 用自然语言开关灯

上面的配置只允许读取。要控制灯光，请在 `[mcp_servers.matter]` 中替换原来的 `enabled_tools` 行，保留 `default_tools_approval_mode = "prompt"`，然后重启 Codex。

```toml
enabled_tools = ["matter_status", "list_devices", "get_device", "set_on_off"]
```

`set_on_off` 也能控制插座等设备。请在桌面端「设备设置」中仅对目标灯取消只读，将 MCP 设为「日常控制」，其他设备保留只读。请先选一盏当前关闭的灯，将“测试灯”换成 `list_devices` 返回的本地名称，然后逐条发送以下指令。

> 找到“测试灯”，确认它是灯具，且只有一个匹配的开关端点。如果目标不明确，先问我。如果灯已关闭，请打开它，再读取实际状态。

> 关闭刚才那盏灯，再读一次开关状态。不要调整亮度或色温。

检查 Codex 是否对同一设备、同一端点调用了 `set_on_off`，并在每次操作后用 `get_device` 回读。开灯（`action = "on"`）后该端点的 `on` 应为 `true`，关灯（`action = "off"`）后应为 `false`。若缺少 `on` 字段，状态仍未确认。

测试结束后，移除 `set_on_off` 并重启 Codex 即可恢复只读。若要单独测试调光，可加入 `set_level` 并重启，确认目标灯和端点后将亮度设为 127（约 50%），再用 `get_device` 回读。

## 接入 Cursor

在 Cursor 的 MCP 配置中加入以下内容，并替换绝对路径。该示例会提供完整工具列表。

```json
{
  "mcpServers": {
    "matter": {
      "command": "/absolute/path/to/swift-mcp-matter/.build/release/swift-mcp-matter"
    }
  }
}
```

日志输出到 stderr，stdout 只用于 MCP 协议。

## 配对局域网设备

Home Assistant 或 Apple Home 已能控制的设备不会自动出现在 `list_devices` 中。本项目直接连接 Matter 设备，无需 Home Assistant API 令牌。使用 Multi-Admin 可以保留原有配对关系。

1. 在原有平台打开配对窗口，生成临时配对码。以 Home Assistant 为例，打开目标 Matter 设备页，选择[共享设备](https://www.home-assistant.io/integrations/matter/#sharing-a-device-across-platforms)，再在弹窗中确认共享。
2. 在 Matter Desk 点击「＋」，输入临时码或选择二维码图片。也可在可信的本地 MCP 客户端手动调用 `commission_device`，将配对码作为字符串填入 `payload`。新配对默认 `read_only=true`。已确认可控制的设备可显式传 `false`。
3. 调用 `list_devices` 查看结果。用返回的整数 `node_id` 调用 `get_device`，核对端点和状态。如设备名额已满，先在原平台核对「管理结构」。同名 Test 可能属于不同的控制器，切勿仅凭名称或列表顺序移除。

首次配对时，已在局域网广播的设备可使用二维码内容或手动配对码。需要配置 Wi-Fi 时提供 `wifi_ssid` 和 `wifi_password`，Thread 首次入网时提供 `thread_dataset_hex`。请勿将这些凭据、配对码或原始工具输出粘贴到聊天或公开仓库中。

**在 Home Assistant 核对状态**

两个控制器各自管理一个 fabric，同一设备的节点号可能不同。调用 MCP 工具时请使用本机 `list_devices` 返回的 `node_id`。按[开关灯示例](#用自然语言开关灯)操作后，在 Home Assistant 设备页核对开关状态和“活动”记录。本机控制器直接与设备通信，Home Assistant 无需转发命令。

## MCP 工具

| 工具 | 作用 |
|---|---|
| `matter_status` | 查看控制器状态、证书数和本机节点 |
| `list_operational_devices` | 发现已入网的广播实例，数量可能多于设备数 |
| `list_commissionable_devices` | 发现配对窗口已打开的设备 |
| `commission_device` | 使用手动码或 MT: 配对，默认只读 |
| `list_devices` | 分批读取已配对设备及其状态 |
| `get_device` | 读取一台设备的端点、读数及权限 |
| `inspect_capabilities` | 读取属性和命令清单，可按端点和集群筛选 |
| `network_diagnostics` | 查看网络和控制器名额，可选 `include_controllers=true` 核对厂商占用 |
| `preview_target` | 预览候选端点和只读限制，无控制指令 |
| `watch_device` | 在当前会话开启设备订阅 |
| `get_events` | 按 `after` 游标读取最近 256 条，建议同时传 `watch_id` |
| `get_watch_overview` | 只汇总本会话已加入的订阅，包括计数、容量和预计写满时间。不会新增订阅 |
| `get_watch_health` | 获取订阅的报告数、值变化、离线、恢复、重启计数变化、保留与覆盖数量 |
| `get_watch_timeline` | 使用 `watch_id` 和 `through` 分页读取回放，每页最多 512 条 |
| `compare_ha_history` | 将 `--ha-history-reference` 输出与本次订阅中指定测量项的变化对照 |
| `stop_watch` | 停止当前会话的监听 |
| `start_stability_test` | 指定节点或 `all_devices=true` 开始只读采样 |
| `get_stability_report` | 查看最新或指定测试，`details=true` 包含逐轮数据 |
| `stop_stability_test` | 按 `test_id` 停止当前会话的采样，保留部分结果 |
| `capture_device_profile` | 读取可导出的能力清单 |
| `save_device_baseline` | 保存一份本机基线，每台最多六份 |
| `list_device_baselines` | 按节点列出基线摘要 |
| `compare_device_baseline` | 与最近或指定基线对比 |
| `compare_ha_snapshot` | 比对 `--ha-reference` 输出与本机实时读数 |
| `audit_device` | 执行 1–10 次只读检查 |
| `run_light_test` | 实际开关灯、按能力调光与调色温，尝试恢复并回读，需 `confirm=true` |
| `set_on_off` | 开启、关闭或切换 |
| `set_level` | 亮度 0–254，过渡时间单位为 0.1 秒 |
| `set_color` | 色相和饱和度，或色温（mired） |
| `set_cover` | 开启、关闭、停止或按开启百分比定位 |
| `set_fan` | 设置风速百分比并回读 |
| `set_thermostat` | 按设备允许范围设置制热或制冷温度（°C） |
| `read_attribute` | 读取指定属性 |
| `invoke_command` | 调用集群命令，管理类操作另需确认 |
| `open_commissioning_window` | 打开 180–900 秒的共享窗口，1.0 起需要 `confirm=true`，输出包含敏感配对信息 |
| `forget_device` | 仅清除本机记录，需 `confirm=true`，设备端可能仍占用名额 |

## 开发与安全说明

- 控制器将 fabric 密钥和节点数据保存在 `~/Library/Application Support/SwiftMCPMatter`。请勿提交、公开或随意删除此目录。
- 使用测试 Vendor ID。配对默认严格认证，生产设备首次配对前可运行 `python3 Scripts/refresh-trust.py` 从 [CSA 生产 DCL](https://on.dcl.csa-iot.org/dcl/pki/root-certificates) 同步 PAA 和 CD 签名证书，完成后重启控制器。只有桌面端能单次允许可信实验设备，例外会标为 `unverified_test_device`。
- 旧记录保留原控制权限。新增配对默认只读，桌面端可修改本机权限。多路设备需明确指定 `endpoint`。原始命令的 `command_fields` 为 JSON 对象字符串，字段名用十进制编号。字节串需显式加 `base64:` 前缀。
- 控制结果中 `acknowledged` 表示设备已应答，`verified` 表示回读匹配。窗帘可能仍在运动。灯光验收先检查 `restored`，再核对 `passed`。检查操作之间及命令回读时的状态，观察到冲突就停止写入。断电、强制退出或网络丢失仍可能导致恢复失败。
- 门锁、网络配置、访问和凭据管理等通用命令需 `confirm=true`。客户端可自行传入该参数，敏感操作请在客户端另行要求人工确认。
- 每台设备的订阅在内存保留最多 16,384 条。短窗口 `get_events` 出现 `gap=true` 时，可用同一 `watch_id` 回查 `get_watch_timeline`。长窗口也有缺口时应标记缺失并重新读取状态。客户端重连需重新加入，订阅标识不同应重建游标。

## 许可证

[MIT](LICENSE)
