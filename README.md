# swift-mcp-matter

[中文](#中文) · [English](#english)

---

## 中文

用 Swift 编写的 macOS MCP 服务器。它通过系统自带的 `Matter.framework` 创建独立的 Matter fabric，在局域网内发现、配对和控制设备。

[构建](#构建) · [接入 Codex](#接入-codex) · [用自然语言开关灯](#用自然语言开关灯) · [接入 Cursor](#接入-cursor) · [配对设备](#配对局域网设备) · [工具列表](#mcp-工具)

### 能做什么

- 扫描局域网里已经入网的 Matter 设备，以及正处于配对模式的设备
- 用二维码内容或手动配对码做 commissioning / Multi-Admin 配对
- 列出已配对设备，读取开关、亮度、颜色
- 控制 On/Off、亮度、色温和色彩
- 读取 Matter 属性、调用集群命令
- 打开配对窗口，把设备再分享给 Apple Home、Home Assistant 或其他控制器

### 环境要求

- macOS 15.4 或更高版本
- Swift 6.2+ / Xcode 26.2+
- 与 Matter 设备同一局域网
- 使用 Matter over Thread 设备时，Mac 需要能通过局域网内的 Thread 边界路由器（Thread Border Router）访问设备

### 构建

在仓库根目录执行以下命令。第二行打印客户端配置需要的绝对路径。更新源码后请重新构建并重启客户端。

```bash
swift build -c release
printf '%s\n' "$PWD/.build/release/swift-mcp-matter"
```

首次启动时，请允许 macOS 的本地网络访问请求。服务通过 stdio 通信，直接运行时会等待 MCP 请求。由客户端启动即可。切换客户端前请先关闭使用同一份控制器数据的进程。

### 接入 Codex

**已通过真机验证。** Codex 通过本地 MCP 服务控制了一盏 Matter over Thread 灯，开灯和关灯后都读回了对应状态。Home Assistant 通过 Multi-Admin 连接到同一盏灯，也记录了这两次变化。

在 Mac 上用 [Codex CLI](https://developers.openai.com/codex/mcp) 可以直接启动本地程序。把以下配置加入 `~/.codex/config.toml`，用上一步打印的路径替换 `command`。如已有同名配置，请编辑原来的段落。

```toml
[mcp_servers.matter]
command = "/absolute/path/to/swift-mcp-matter/.build/release/swift-mcp-matter"
enabled_tools = ["matter_status", "list_devices", "get_device"]
default_tools_approval_mode = "prompt"
```

运行 `codex mcp get matter` 检查配置。新开 Codex 会话，用 `/mcp` 查看工具，再发送这条指令。

> 只调用 matter_status 和 list_devices。报告控制器是否运行、已配对设备数和可达设备数。省略标识、名称和路径。不要改变设备状态。

如果控制器正在运行且设备列表为空，表示控制器已启动，但当前 fabric 尚无配对记录。请先[在本机配对](#配对局域网设备)。如果报错提到 Application Support，请检查启动客户端的进程是否能写入控制器目录。即使只查询状态，首次初始化也需要写入。

#### 用自然语言开关灯

上面的配置只允许读取。要控制灯光，请在 `[mcp_servers.matter]` 中替换原来的 `enabled_tools` 行，保留 `default_tools_approval_mode = "prompt"`，然后重启 Codex。

```toml
enabled_tools = ["matter_status", "list_devices", "get_device", "set_on_off"]
```

`set_on_off` 也能控制插座等设备。工具白名单无法限制到某一盏灯。请先选一盏当前关闭的灯，将“测试灯”换成 `list_devices` 返回的本地名称，然后逐条发送以下指令。

> 找到“测试灯”，确认它是灯具，且只有一个匹配的开关端点。如果目标不明确，先问我。如果灯已关闭，请打开它，再读取实际状态。

> 关闭刚才那盏灯，再读一次开关状态。不要调整亮度或色温。

检查 Codex 是否对同一设备、同一端点调用了 `set_on_off`，并在每次操作后用 `get_device` 回读。开灯（`action = "on"`）后该端点的 `on` 应为 `true`，关灯（`action = "off"`）后应为 `false`。若缺少 `on` 字段，状态仍未确认。

测试结束后，移除 `set_on_off` 并重启 Codex 即可恢复只读。若要单独测试调光，可加入 `set_level` 并重启，确认目标灯和端点后将亮度设为 127（约 50%），再用 `get_device` 回读。

### 接入 Cursor

在 Cursor 的 MCP 配置中加入以下内容，并替换绝对路径。该示例会提供完整工具列表。

```json
{
  "mcpServers": {
    "matter": {
      "command": "/绝对路径/swift-mcp-matter/.build/release/swift-mcp-matter"
    }
  }
}
```

日志输出到 stderr，stdout 只用于 MCP 协议。

### 配对局域网设备

Home Assistant 或 Apple Home 已能控制的设备不会自动出现在 `list_devices` 中。本项目直接连接 Matter 设备，无需 Home Assistant API 令牌。使用 Multi-Admin 可以保留原有配对关系。

1. 在原有平台打开配对窗口，生成临时配对码。以 Home Assistant 为例，打开目标 Matter 设备页，选择[共享设备](https://www.home-assistant.io/integrations/matter/#sharing-a-device-across-platforms)，再在弹窗中确认共享。
2. 在可信的本地工具界面（如 [MCP Inspector](https://modelcontextprotocol.io/docs/tools/inspector) 的 stdio 模式）手动调用 `commission_device`，将配对码作为字符串填入 `payload`。上面的 Codex 只读配置未启用此工具。
3. 调用 `list_devices` 查看结果。用返回的整数 `node_id` 调用 `get_device`，核对端点和状态。退出配对客户端后，再启动 Codex。

首次配对时，已在局域网广播的设备可使用二维码内容或手动配对码。需要配置 Wi-Fi 时提供 `wifi_ssid` 和 `wifi_password`，Thread 首次入网时提供 `thread_dataset_hex`。请勿将这些凭据、配对码或原始工具输出粘贴到聊天或公开仓库中。

**在 Home Assistant 核对状态**

两个控制器各自管理一个 fabric，同一设备的节点号可能不同。调用 MCP 工具时请使用本机 `list_devices` 返回的 `node_id`。按[开关灯示例](#用自然语言开关灯)操作后，在 Home Assistant 设备页核对开关状态和“活动”记录。本机控制器直接与设备通信，Home Assistant 无需转发命令。

### MCP 工具

| 工具 | 作用 |
|---|---|
| `matter_status` | 查看 fabric 和控制器状态 |
| `list_operational_devices` | 扫描局域网中已入网的 Matter 设备 |
| `list_commissionable_devices` | 扫描正在配对的设备 |
| `commission_device` | 配对设备 |
| `list_devices` | 列出已配对设备及状态 |
| `get_device` | 读取单个设备详情 |
| `set_on_off` | 开 / 关 / 切换 |
| `set_level` | 设置亮度 0-254 |
| `set_color` | 设置颜色或色温 |
| `read_attribute` | 读取任意属性 |
| `invoke_command` | 调用任意命令 |
| `open_commissioning_window` | 打开配对窗口 |
| `forget_device` | 让控制器忘记某个节点 |

### 开发与安全说明

- 控制器将 fabric 密钥和节点数据保存在 `~/Library/Application Support/SwiftMCPMatter`。请勿提交、公开或随意删除此目录。
- 当前版本使用 Matter 测试 Vendor ID，设备认证失败时会记录错误并继续配对。请仅在可信的测试环境中使用。
- `invoke_command` 对门锁集群要求 `confirm=true`。客户端可自行填写该参数，涉及门锁等敏感操作时请在客户端另行要求人工确认。

---

## English

A Swift MCP server for macOS. It uses Apple's `Matter.framework` to create its own Matter fabric and discover, commission and control devices on the LAN.

[Build](#build) · [Codex](#connect-codex) · [Light control](#control-a-light-with-natural-language) · [Cursor](#use-with-cursor) · [Commissioning](#commission-lan-devices) · [Tools](#mcp-tools)

### Features

- Scan the LAN for commissioned Matter devices and devices in commissioning mode
- Commission devices with a QR payload or manual pairing code, including Multi-Admin sharing
- List commissioned devices and read on/off, brightness, and color
- Control On/Off, level, color temperature, and color
- Read arbitrary Matter attributes and invoke arbitrary commands
- Open a commissioning window to share a device with Apple Home, Home Assistant, or another controller

### Requirements

- macOS 15.4 or later
- Swift 6.2+ / Xcode 26.2+
- The Mac and Matter devices must be on the same LAN
- For Matter over Thread, the Mac must be able to reach the device through a Thread Border Router on the LAN

### Build

Run these commands from the repository root. The second prints the absolute path for your client configuration. Rebuild and restart the client after updating the source.

```bash
swift build -c release
printf '%s\n' "$PWD/.build/release/swift-mcp-matter"
```

Grant local network access if macOS prompts you. The executable waits for MCP requests on stdio, so let the client launch it. Stop any other process using the same controller data before switching clients.

### Connect Codex

**Verified on hardware.** Codex used the local MCP server to turn a Matter over Thread light on and off and read back its state after each command. Home Assistant, paired with the same bulb via Multi-Admin, recorded both changes.

[Codex CLI](https://developers.openai.com/codex/mcp) can start the server directly on your Mac. Add the following section to `~/.codex/config.toml`, replacing `command` with the path printed above. Edit the existing section if present.

```toml
[mcp_servers.matter]
command = "/absolute/path/to/swift-mcp-matter/.build/release/swift-mcp-matter"
enabled_tools = ["matter_status", "list_devices", "get_device"]
default_tools_approval_mode = "prompt"
```

Run `codex mcp get matter` to check the configuration. Start a new Codex session, check `/mcp`, and try this prompt.

> Call only matter_status and list_devices. Report whether the controller is running, how many devices are paired and how many are reachable. Omit identifiers, names and paths. Do not change any device state.

If `running` is true and the list is empty, the controller has no paired nodes on its own fabric. [Commission a device locally](#commission-lan-devices) first. If you see an Application Support error, check that the client process can write to the controller directory. Even a status query can require writes during initialization.

#### Control a light with natural language

The configuration above is read-only. To control a light, **replace** the `enabled_tools` line in `[mcp_servers.matter]` with the line below. Keep `default_tools_approval_mode = "prompt"` and restart Codex.

```toml
enabled_tools = ["matter_status", "list_devices", "get_device", "set_on_off"]
```

`set_on_off` can also control outlets and other devices. The tool allowlist cannot restrict access to one light. Choose a light that is off. Replace “Test light” with its local name from `list_devices` and send these prompts one at a time.

> Find “Test light” and check that it is a light with exactly one matching on/off endpoint. Ask me first if the target is ambiguous. If the light is off, turn it on and read back its state.

> Turn off that same light and read back its state. Leave brightness and color temperature unchanged.

Check that Codex called `set_on_off` on the same device and endpoint both times and used `get_device` after each command. The endpoint’s `on` value should be `true` after `action = "on"` and `false` after `action = "off"`. A missing `on` value means the state is unconfirmed.

Remove `set_on_off` and restart Codex to return to read-only access. To test dimming separately, add `set_level` and restart. Confirm the light and endpoint, request level 127 (about 50%), then verify with `get_device`.

### Use with Cursor

Add the following to your Cursor MCP configuration and replace the absolute path. This example exposes the full tool list.

```json
{
  "mcpServers": {
    "matter": {
      "command": "/absolute/path/to/swift-mcp-matter/.build/release/swift-mcp-matter"
    }
  }
}
```

Logs go to stderr. stdout is reserved for the MCP protocol.

### Commission LAN devices

Devices already in Home Assistant or Apple Home do not automatically appear in `list_devices`. The server talks directly to Matter devices without a Home Assistant API token. Multi-Admin keeps the original pairing intact.

1. Open a commissioning window in the existing platform to get a temporary pairing code. In Home Assistant, open the Matter device page, select [Share device](https://www.home-assistant.io/integrations/matter/#sharing-a-device-across-platforms) and confirm sharing in the dialog.
2. In a trusted local tool interface such as [MCP Inspector](https://modelcontextprotocol.io/docs/tools/inspector) in stdio mode, manually call `commission_device` with the code as a string in `payload`. The read-only Codex example excludes this tool.
3. Call `list_devices`, then pass the returned integer `node_id` to `get_device` to verify endpoints and state. Close the commissioning client before starting Codex.

For first-time commissioning, use the QR payload or manual code for devices already advertising on the LAN. Supply `wifi_ssid` and `wifi_password` if Wi-Fi setup is required, or `thread_dataset_hex` for initial Thread provisioning. Keep credentials, pairing codes and raw tool results out of chats and public repositories.

**Check the state in Home Assistant**

Each controller manages its own fabric, so the same device can have different node IDs. Use the `node_id` from the local `list_devices` result for MCP calls. After trying the [light control example](#control-a-light-with-natural-language), check the switch and activity history on the Home Assistant device page. The local controller sends commands directly to the device, independently of Home Assistant.

### MCP tools

| Tool | Purpose |
|---|---|
| `matter_status` | Show fabric and controller status |
| `list_operational_devices` | Scan commissioned Matter devices on the LAN |
| `list_commissionable_devices` | Scan devices currently in commissioning mode |
| `commission_device` | Commission a device |
| `list_devices` | List commissioned devices and their state |
| `get_device` | Read details for one device |
| `set_on_off` | Turn on, off, or toggle |
| `set_level` | Set brightness from 0 to 254 |
| `set_color` | Set color or color temperature |
| `read_attribute` | Read any attribute |
| `invoke_command` | Invoke any command |
| `open_commissioning_window` | Open a commissioning window |
| `forget_device` | Make the controller forget a node |

### Development and security notes

- The controller stores fabric keys and node data in `~/Library/Application Support/SwiftMCPMatter`. Keep this directory private, out of version control and intact.
- This version uses a Matter test vendor ID and continues commissioning after logging a device attestation failure. Use it only in a trusted test environment.
- `invoke_command` requires `confirm=true` for the door lock cluster. A client can supply this flag automatically. Require separate human approval for sensitive actions.

## License

[MIT](LICENSE)
