# 订阅回放与 Home Assistant 历史对照

「设备 → 动态」适合看刚发生的变化。「订阅回放」可以固定一个时段，检查较早的变化和连接中断，并与 HA 记录逐项核对。以下操作均不向设备发送控制命令。

## 在桌面端核对一次变化

1. 打开 Matter Desk，等目标设备开始上报。侧栏选择「订阅回放」，点击设备行。每台设备的订阅在内存中最多保留 16,384 条。切换页面不会停止接收。「取最新」会重新固定当前保留段。
2. 在「读数曲线」选择端点和测量项，点曲线、移动滑杆或用左右按钮逐条查看。「连接与事件」可按连接、重启与运行时长、开关、事件与失效筛选。安静的设备可能很久没有变化。一次报告可含多个属性，也可能没有新值。
3. 在 Home Assistant 的「历史」页，选择同一设备上的实体和一个与回放重叠的时间段。尽量在两端留出余量，用菜单中的「下载数据」取得 CSV。HA 历史记录需要覆盖目标时段。
4. 返回「HA 历史对照」导入 CSV，手动选择对应实体。核对实物、通道和单位，例如温度均为 °C，二值状态的 on 与 off 含义一致。HA 的百分比亮度、华氏温度等不能直接跟 Matter 原始档位、摄氏温度互比。程序不会猜测映射关系。
5. 选择匹配窗口，点击「对照变化」。可切换「仅未匹配」查看原因。要同时查看多个通道，逐项完成对照后点「加入联合报告」，再从「导出」选择联合报告 HTML。同一实体只可使用一次，最多 6 项。可在「已选」菜单移除。重新固定回放或更换 CSV 会清空联合报告的选择。

**保存与分享**　退出应用或最后一个会话停止监听后，内存记录会释放。导出回放 JSON 后可用「打开回放」离线重看。回放、对照明细和 HA 单实体数据包含真实时间与读数。摘要有绝对时间，HTML 仅含相对时间、时间差、汇总和测量项，仍可能反映活动规律。分享前请检查。HTML 无外部依赖，打开后可选择窗口、定位最大绝对值、用方向键查看点，或打印当前测量项。

**长期记录**　可打开[连续归档](archives.md)。在「归档中心」打开目录后，点一台设备的「回放」即可一次读取它的全部分卷。只打开其中一卷时，无法取得相邻卷中的基准值。曲线和事件列表按片段显示，HA 对照和活动报告使用读取时的全部完整批次，保留跨页的前后值和候选关系。翻页保留已完成的对照。对仍在写入的归档点「重新读取」后，需重新对照。要单独核对某一段，请导出该段的回放 JSON 再打开。分段计算会重置起始值，分段结果不能直接相加。

## 如何解释结果

| 项目 | 解释 |
| --- | --- |
| 共同时间段 | 从两侧首条记录较晚者，到回放固定时刻与该 HA 实体最后一行中较早者。缺少重叠或回放有时钟倒退时，无法对照 |
| 区间外变化 | `outside_overlap` 分别列出两侧早于或晚于共同时间段的变化。它们不计入未匹配数。HA 最后一行可能早于下载时刻，靠近边界的区间外变化仍可能造成候选歧义 |
| 基准 | 每侧第一条读数、离线或不可用后恢复的第一条读数只作为起点。重复相同值不增加变化数 |
| 唯一匹配 | 两侧的变化前后值必须一致，在窗口内互为唯一候选且顺序一致。比较时只校正距可表示的 Matter 读数不超过两个浮点间隔的舍入误差。过宽的窗口可引入多个候选，匹配数可能减少 |
| 未匹配 | 两侧分别计数。一次变化超过窗口可能各留一条。重复候选、顺序冲突、时间边界和中断附近的记录有单独标记，不能直接推断设备漏报 |
| 记录时间差 | HA 的 `last_changed` 减去 Mac 接收回调的时刻。正数表示 HA 记录时间较晚。两台主机的时钟、记录精度和软件处理都会影响它，无法据此推断网络单程延迟或是哪一个平台操作了设备 |
| 中位数和 P95 | 中位数保留正负号。P95 将绝对值从小到大排列，取序号向上取整的第 95 百分位。没有匹配时这两项为空 |

CSV 只接受 UTF-8、单行字段和 `entity_id,state,last_changed` 三列，支持带引号、BOM 和时区的时间。最多 8 MiB、10 万行、128 个实体。支持数字或 on/off，unknown、unavailable 和空状态会中断连续性。时间截取到毫秒，同一毫秒内相互冲突的状态会被拒绝。

## Command line

Run `Scripts/build-app.sh release` in the repository root first. Use the CLI and scripts from the same checkout. Keep your input CSV and generated reports private. The example sample number, endpoint IDs and entity names are placeholders. Check `list_devices` for the current 1-based device order and confirm the mapping yourself.

~~~bash
umask 077
python3 Scripts/capture_trace.py --sample 1 --seconds 60 .build/trace.json
.build/release/swift-mcp-matter --trace-summary .build/trace.json
.build/release/swift-mcp-matter --compare-ha-history .build/trace.json 1 temperature_c history.csv sensor.temperature 2000
.build/release/swift-mcp-matter --history-report .build/trace.json history.csv .build/comparison.html \
  1 temperature_c sensor.temperature 2 humidity_percent sensor.humidity
.build/release/swift-mcp-matter --ha-history-reference history.csv sensor.temperature
~~~

The first command joins the desktop subscription if available. In standalone mode it starts a fresh subscription. `--seconds` adds 0–3,600 seconds of observation before capturing the retained timeline. Existing output files are protected. The other commands work offline. The comparison window defaults to ±2,000 ms and accepts 1–30,000 ms. HTML recomputes each of eight presets separately for up to six distinct mappings. Use a new output path.

Both `--compare-ha-history` and `--history-report` also accept a complete `.matterlog` or a group recording's `device-1` directory in place of `.build/trace.json`. The CSV limit is 8 MiB and 100,000 rows across all entities. A source with a reversed clock can be inspected in an activity report but cannot be compared against HA.

## MCP

1. Call `watch_device` with `node_id`. Use `get_watch_overview` with no arguments for counts across this session's watches. Pass the returned `watch_id` from `watch_device` and the same node in this session to `get_watch_health` and `get_watch_timeline`. `reports` counts incoming batches. `changes` counts new values after a baseline. Silence alone does not establish an outage.
2. `get_events` covers the latest 256 events. If it reports a gap, try `get_watch_timeline` with the last good `after` cursor. Its default page size is 128 and maximum is 512. For a complete export, start at 0. Pin `page.through` from the first response and pass `page.next` as `after` until `page.complete`. `page.evicted` counts lost older events. A gap mid-export requires a new capture. Do not splice sessions.
3. Invoke `compare_ha_history` with `node_id`, `watch_id`, `endpoint`, `key` and `history_json` containing the string output of `--ha-history-reference`. Optional `window_ms` controls tolerance. The reference contains actual readings without the entity name. It must fit in 512 KiB. For longer periods use local CLI or desktop comparison. Never put credentials, a file path or raw CSV into an MCP request.
4. Call `stop_watch` when finished. It releases this client's interest only. After reconnecting, rejoin and check the watch ID before continuing. A changed ID starts a different timeline.

Only distinct before/after values that match uniquely in both directions and in order count. The first reading and the first after an interruption set a baseline. Differences are HA timestamps minus local receipt timestamps. Clock offsets, precision and software processing all contribute. Unmatched counts are per side. They cannot establish packet loss, latency or controller identity.
