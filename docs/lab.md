# Matter Desk 验收中心

这些检查使用当前 Mac 已配对的节点。稳定性测试、能力对比和 HA 对照均不发送设备控制指令。配对、写入与实控验收是独立工具。不要在原始诊断文件中搜索节点号并用于本机操作。

## 先选合适的检查

| 要回答的问题 | 从哪里进入 | 应当看什么 |
| --- | --- | --- |
| 一段时间内是否一直可达 | 验收中心 | 正常数、失败时间、恢复数和 P95 |
| 升级后少了什么功能 | 设备 → 基线对比 | 版本、端点、集群、功能位、属性和命令变化 |
| HA 导出的读数和此刻是否一样 | 验收中心 → 对照 HA 诊断 | 缓存与实时读数两列，以及各自的完整性提示 |
| HA 和本机是否记录了相同的变化 | [订阅回放](replay.md) → HA 历史对照 | 两侧转变的前后读数、记录时间差、无法唯一匹配的原因 |
| 还有几个平台能连接 | 设备总览 → 控制器总览 | 当前读回的名额与本机所在分组 |
| MCP 在什么时候调用了什么 | MCP 调用记录 | 工具名、调用结果和耗时。设备最终状态以回读为准 |

**稳定性测试**　最多选择 32 台设备。每轮每批最多 3 台并发，批次间依次进行。间隔从一轮完成后计时，计划耗时还要加上读取时间。让 Mac 保持唤醒和联网。可以关闭窗口，退出应用或关闭持有控制器的独立进程会结束采样。应用每轮保存进度，异常退出后只能查看上次保存的部分结果。

- 正常要求设备响应、拓扑与首次有效采样一致、必查读数完整。开始采样后已返回过的可选验收读数若消失，标为数据不全。只要有一次异常或未完成，整轮验收就不标记为全部通过。
- P50 和 P95 按有响应的请求耗时排序，取向上取整的序号。比如 40 次有效响应的 P95 是第 38 个值。失败和超时不作为 0 毫秒参与统计。
- 恢复按读取失败后下一次收到响应计数。变化是相邻正常快照之间必查属性变化的数量。采样之间的短暂掉线或变化可能没有被观察到。
- 导出使用设备序号，不含设备名称、节点号和属性原值。MCP 的逐台查询仍含本机节点号，避免对外转发原始返回。

**离线交互报告**　执行 `python3 Scripts/stability_report.py run.json report.html`，输入可以是桌面导出的稳定性 JSON、包含逐轮明细的 MCP 报告，或附带稳定性测试的 `verify.py` 输出。脚本按样本重新计算统计值，拒绝仅含摘要、统计不一致或内容无效的报告。生成的 HTML 单文件不需要服务器，使用设备序号。图中橙色柱表示异常，虚线标记 P95。超时的等待时间会显示在图里，不计入成功响应的统计。

**基线**　升级前保存一份完整基线。升级后确认选择了原设备，再与最新状态对比。若有变化，可以展开「能力」核对具体的属性和命令编号。缺失清单标记为待核实。设备版本或拓扑在采集过程中变化时应重新采集。应用不负责升级固件，也不会通过写入探测属性权限。导出的能力文件含型号与版本，可离线携带到另一台 Mac。

**HA 诊断**　从单个 Matter 设备页下载 JSON。选择同一实物时请核对房间、名称、型号和用途。HA 的控制器数量和开关读数都可能来自旧缓存，操作前用 HA 实时设备页或「管理结构」重新核对。调光值按 Matter 原始范围 0–254 记录，色温用 mired。例如 69 约为 27%，344 mired 约为 2907 K。传感器可能在两次读取之间变化。

## Examples

After `swift build -c release`, run these examples from the repository root. Replace the input names with paths to your private files. These offline commands do not start a controller.

~~~sh
.build/release/swift-mcp-matter --compare-profiles before.json after.json
.build/release/swift-mcp-matter --inspect-ha device-diagnostic.json
.build/release/swift-mcp-matter --ha-reference device-diagnostic.json
~~~

The following examples show tool arguments. Replace `1` with the local ID from `list_devices`. The desktop settings apply to all MCP clients on this Mac. `read_only` overrides `mcp_access`. Device permissions do not restrict other controllers on their own fabrics.

| Tool | Arguments | Result |
| --- | --- | --- |
| `start_stability_test` | `{"node_id":1,"rounds":3,"interval_seconds":5}` | New run ID. Replace `"node_id":1` with `"all_devices":true` to include every local device. |
| `get_stability_report` | `{"test_id":"<id>","details":true}` | Per-device results. Omit the ID to inspect the latest run. |
| `stop_stability_test` | `{"test_id":"<id>"}` | Only the initiating session or the desktop UI may stop the run. |
| `capture_device_profile` | `{"node_id":1}` | Portable profile without names, rooms or sensor readings. |
| `save_device_baseline` | `{"node_id":1}` | Saves a new local baseline and returns its ID. |
| `list_device_baselines` | `{"node_id":1}` | Up to six summaries, newest first. |
| `compare_device_baseline` | `{"node_id":1,"baseline_id":"<id>"}` | Select a baseline by ID or omit it for the most recent baseline. |
| `compare_ha_snapshot` | `{"node_id":1,"snapshot_json":"<compact JSON string>"}` | Compare the output of `--ha-reference` with a fresh Matter read. |

Keep the initiating MCP connection open when using standalone mode. Only one stability test can run at a time. Limits are 1–600 rounds, 5–3600 seconds per gap and 24 hours of combined planned waits. A finished run passes only if all planned samples pass. Capture the run ID to avoid mistaking another session's report for yours.

For HA comparisons, pass the compact JSON as a string using your client's JSON encoder. Keep the original file local. The compact data and comparison report still contain device readings. A matching model cannot establish physical identity. Compare both platforms' live views before drawing conclusions about synchronization.

To check a complete build, run `python3 Scripts/verify.py --live --controllers --profiles --report .build/check.json`. Use a new report path every time. Add `--multi` with the desktop open to exercise concurrent clients and subscription isolation. Add `--stability-rounds 3 --interval-seconds 5` for three additional samples per device and one local history entry. Ctrl+C requests cancellation of this script’s own active run. This script never saves a baseline or sends a control command.

Use `python3 Scripts/stability_report.py .build/check.json .build/report.html` to render a portable, self-contained chart. Input must include individual samples. The script verifies the statistics and omits device names, identifiers, and raw sensor readings. Open the output in a browser with JavaScript enabled.
