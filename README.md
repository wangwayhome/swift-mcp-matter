# swift-mcp-matter

在 Mac 上用 Swift 实现的 Matter MCP 服务器。它会创建自己的 Matter fabric，通过局域网发现、配对和控制 Matter 设备，并把这些能力暴露给 Cursor、Claude 等 MCP 客户端。

本机使用系统自带的 `Matter.framework`，不依赖厂商云。

## 能做什么

- 扫描局域网里已经入网的 Matter 设备，以及正处于配对模式的设备
- 用二维码内容或手动配对码做 commissioning / Multi-Admin 配对
- 列出已配对设备，读取开关、亮度、颜色
- 控制 On/Off、亮度、色温和色彩
- 读写任意 Matter 属性和命令
- 打开配对窗口，把设备再分享给 Apple Home 或其他控制器

## 环境要求

- macOS 15.4 或更高版本
- Swift 6.2+ / Xcode 26.2+
- 与 Matter 设备同一局域网
- Thread 设备需要家里已有 Thread Border Router，例如 HomePod mini 或 Apple TV 4K

## 构建

```bash
swift build -c release
```

生成的可执行文件在：

```bash
.build/release/swift-mcp-matter
```

首次启动时，macOS 可能会询问是否允许访问本地网络。请选择允许。

## 接入 Cursor

在 Cursor 的 MCP 配置中加入：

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

## 配对局域网设备

Matter 控制器只能控制已经加入自己 fabric 的设备。你家里现有的设备通常已经在 Apple Home 或其他 App 里，这时用 Multi-Admin：

1. 在原来的 App 中打开该设备的配对窗口，拿到新的配对码
2. 让 MCP 客户端调用 `commission_device`，传入配对码
3. 之后用返回的 `node_id` 调用 `list_devices`、`set_on_off` 等工具

如果设备已经恢复出厂、正在等待首次配对：

- 已在局域网上广播的设备，可以直接用配对码 commission
- 需要 Wi-Fi 凭据时，额外传入 `wifi_ssid` 和 `wifi_password`
- Thread 首次入网需要 `thread_dataset_hex`；更省事的做法是先加入 Apple Home，再对本控制器打开配对窗口

本地 fabric 密钥和节点信息保存在：

```text
~/Library/Application Support/SwiftMCPMatter
```

请不要把这个目录提交到 git。

## MCP 工具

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

门锁命令默认拒绝，除非 `invoke_command` 传入 `confirm=true`。

## 开发说明

这是面向家庭局域网的本地控制器，默认使用 Matter 测试 Vendor ID `0xFFF1`。设备认证失败时会记录日志并继续配对，方便接入消费级设备。它不会改动 Apple Home 里原有的配对关系。

## License

MIT
