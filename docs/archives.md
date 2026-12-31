# 订阅统计与连续归档

要给多台设备留存一晚的变化，可从侧栏进入「归档中心」。要看当前有多少记录，点「订阅回放」。顶部的「本机订阅」显示实时计数，点击设备行会固定一份回放。上面的计数会继续变化，下面的回放会保持在选中时刻。需要看新变化时点「取最新」。

## 一共有多少条

| 项目 | 口径 |
| --- | --- |
| 报告 | Mac 收到的回调批次。一批可能含多项更新，也可能没有变化 |
| 值变化 | 同一端点、同一测量项有基准后，收到不同的有效值。初值、失效和连接状态另计 |
| 累计记录 | 从本次订阅开始录入的初值、值变化、读数失效、连接状态和设备事件。等于当前保留加已覆盖 |
| 当前保留 | 现在还可回放的记录。每台设备最多 16,384 条，「动态」只展示最近 256 条 |
| 已覆盖 | 从内存移出的较早记录。提前启动归档后，这些记录仍可能在归档文件里 |
| 预计写满 | 按本次订阅平均变化频率估算。在线且订阅满 60 秒、至少有 100 次值变化、最近一分钟仍有变化、未曾离线且无时钟倒退时才估算。写满后停止估算 |

暂停最后一个监听者或退出桌面应用会释放该订阅。重新开始时从新的序号计数。导出「订阅统计 JSON」可保存当时的数字，按本机列表顺序标号。设备序号随列表变化，不宜用于跨次识别。

## 多设备连续归档

1. 在「归档中心」勾选 1–16 台已订阅设备。页面显示当前仍可保存的条数、预计卷数和已经被覆盖的记录。合计只算选中设备。开始前的缺失不能从内存补回。
2. 选「仅当前」立即复制保留段，或选 5 分钟至 72 小时的预设时长。每卷可选 512、4,096、16,384 或 65,536 条。点「选择保存位置…」，选择本机私有目录。应用会创建一个新的 `Matter-时间戳` 子目录。
3. 每台先保存当前可读的记录，再约每 15 秒追加。新数据到来时自动换卷，沿用原始序号。每台每次合计最多 262,144 条或 64 MiB，先到为准。缩小每卷条数只影响文件数量。请保持 Mac 清醒、联网、应用运行。
4. 可单独点一台的「停止」，也可「全部停止并保存」。这两种方式均会补读最后一批。关闭窗口仍会录制，可从菜单栏返回。暂停某台的桌面订阅会结束该台的桌面归档。正常退出应用会结束所有桌面归档，重启后需手动开始新任务。
5. 点「核对目录」或「打开目录…」，选择含 `session.json` 的目录。每行显示录制当时的列表序号。点击「回放」读取该设备全部分卷，按原始序号翻页或[对照 HA 历史](replay.md)。要只看单卷，可在「订阅回放」中打开 `.matterlog`。
6. 在「目录快照」选择「导出 → 多设备活动 HTML」，把多台设备放到同一时间轴。选择记录、值变化、开关、离线或恢复等分类，切换各台峰值或统一比例。点击色块、拖动滑杆或按左右方向键查看同一时段的原始序号与计数。斜纹表示该台没有覆盖这个区间。时钟倒退或无法读取的设备只列状态。摘要 JSON 包含绝对时间，活动 HTML 只使用相对时间。

**保存整个目录**　索引只保存录制参数、设备序号和每台本次归档的随机标识。各卷按 `device-1/part-0001.matterlog` 等名称排列。不要改名或只复制部分文件。每卷都会核对来源、顺序、结束标记和跨卷序号。损坏或遗漏一台的分卷时，仍可读取其他设备。单独打开后续卷，`in_prior_parts` 表示此前分卷已写入的条数，`missing_before` 仅指启动前已经缺失的条数。

**正在录制或意外中断**　快照只包含已写完的批次。正在换卷时若提示缺少下一卷，稍后重新核对。未封存文件可能缺少末尾数据，安静的设备可能很久没有新批次。正在录制时，点「重新核对」更新目录快照，回放页的「重新读取」则只刷新当前设备。导出活动 HTML 时只统计快照中的记录，之后追加的批次留到下一次核对。若原记录已被改写，请重新核对后再导出。分卷和合并结果请用 1.3 或更高版本打开。

## 核对重叠的独立归档

同一设备在同一次订阅中先后录了两份独立文件，可以在「归档中心 → 合并归档…」选取 2–8 份，确认来源后另存一份新文件。支持 1.2 的单文件归档。已按卷保存的目录请用「打开目录…」，不必逐卷合并。

- 原文件不含设备身份。多台设备可能恰好在同一毫秒开始订阅。只有自己能确认来源时才合并。程序会比对订阅起点、全部重叠记录的序号、接收时间和内容。每次扩展至少需要两个不同时刻的值变化作为重叠证据。
- 按序号去重，保留最早一份的缺失数量、任何时钟倒退警告和最后一条记录对应的观测截止时间。合并前最多合计 524,288 条，合并后仍受 262,144 条和 64 MiB 限制。
- 选中同一文件的副本、录制尚未封存、来源不符、缺口、连接中断、仅序号相邻或只有相同初值都会拒绝。无法把应用重启前后的两次订阅合为一段。

## 单台保存和重看

1. 选中正在订阅的设备，在「连续归档」选时长，点「开始归档…」。此入口每次录一台，支持 5 分钟、1 小时、6 小时、12 小时和 24 小时。选择本机私有目录中的新文件。
2. 先保存当时还在内存的记录，此后每隔约 15 秒向文件追加新记录。每轮固定上界，每批最多 512 条。启动前已覆盖的记录会标明缺失数量。请保持 Mac 清醒、应用运行和订阅开启。
3. 点「停止归档」会再读一次并写入结束标记。关闭窗口后仍可从菜单栏返回。暂停该设备的桌面订阅或正常退出应用会结束桌面端的归档。重启后不会自动续录。
4. 点「查看已保存记录」或「打开归档…」。正在写入的文件只能看到上次读取时已完整写入的批次，点「重新读取」取得新快照。每份文件最多 262,144 条或 64 MiB，先到为准。达到上限后另选新文件开始。
5. 曲线和事件列表默认显示最后最多 16,384 条，可翻页或按原始序号定位。导出的回放 JSON 只含当前片段。活动报告和 [HA 历史对照](replay.md)使用整份已读取的归档，跨页保留同一测量项的前值和匹配候选。

归档会记录本机收到的时间和实际读数，可能反映住家活动。新建的 `.matterlog` 文件仅限当前用户读写，不含节点号、订阅标识、名称、房间或配对码。请避免把文件、回放 JSON、历史 CSV 或对照明细放入共享目录或提交到仓库。

## 看懂活动报告

「导出 → 活动报告 HTML」可在浏览器离线打开。选择指标和分段数，点「定位峰值」或用方向键查看区间。下方事件可筛选，点击记录会跳到对应区间。分布和计数覆盖所有已读条目，事件列表最多展示最近 512 条相关记录。时钟倒退时按原始顺序排列，不能据此对照 HA。

- 重启计数增加按连续读数间的上升次数统计。一次上升可能跨过多个数值。运行时长回退单独记录，两者可能来自同一次重启。发生离线或读数失效后先重建基准。
- 离线从收到不可达通知算起，直到明确恢复在线。中间的未知状态不会再次计为离线。没有收到离线通知也可能发生了重启。
- 开关变化只表示本机观察到了新状态。无法根据时间差确定操作来自哪个平台、谁触发了操作或实际网络延迟。活动 HTML 只使用相对时间、序号、端点、类别与计数，分享前仍请检查。

## Command line

Run `Scripts/build-app.sh release` from the repository root. The commands below set the CLI path and switch to a private example directory. Use the same shell for each example. Put a copy of your HA export there as `history.csv` before comparing. Choose a location outside `.build/` for recordings you want to keep across clean builds.

Only the watch summary and recording commands need a running desktop (1.1 or later). Choose the current 1-based sample from `list_devices`. The sample and entity below are examples. The recorder runs in the foreground. Use Ctrl-C to drain pending pages and stop, or specify zero seconds to copy only the retained records.

~~~bash
umask 077
cli="$PWD/.build/release/swift-mcp-matter"
mkdir -p .build/archive-examples
cd .build/archive-examples
"$cli" --watch-summary
"$cli" --record-watch 1 3600 session.matterlog
"$cli" --archive-summary session.matterlog
"$cli" --activity-report session.matterlog activity.html
"$cli" --compare-ha-history session.matterlog 1 temperature_c history.csv sensor.temperature
"$cli" --history-report session.matterlog history.csv report.html 1 temperature_c sensor.temperature
~~~

### Multiple devices and rotation

Use a new directory for each run. Select 1–16 distinct list positions, a duration in seconds (0–259,200) and an optional record count per part (512, 4096, 16384 by default, or 65536). The example saves the first two devices for up to 12 hours. Ctrl-C drains each active recorder. Use zero seconds for a single snapshot. Each device is limited to 262,144 records or 64 MiB across all parts. A stopped or failed device leaves the other recorders running.

~~~bash
"$cli" --record-group 1,2 43200 overnight 16384
"$cli" --group-summary overnight
"$cli" --group-report overnight activity-by-device.html
"$cli" --archive-summary overnight/device-1
"$cli" --history-report overnight/device-1 history.csv overnight.html 1 temperature_c sensor.temperature
~~~

Keep the entire directory with its `session.json` index. The directory for one device works as an input wherever a single archive is accepted. A full track keeps baselines, outage episodes and original sequence numbers across parts. Only the final part can be unsealed. Missing or mixed parts are reported per device. The group commands for recording and summary exit nonzero for any incomplete device, including a live snapshot or a capacity stop. Check each row for the reason. Counts exclude unreadable tracks. The offline HTML timeline also excludes clocks that ran backwards.

For independent recordings of **the same watch**, run `"$cli" --archive-join new.matterlog first.matterlog second.matterlog`. Select 2–8 sealed recordings with overlapping events, including value changes at two distinct receipt times. The command checks all overlapping fields and writes each sequence once. Adjacent ranges, conflicting events, gaps and separate subscriptions cannot be joined. Verify the source yourself. Matching start times alone do not identify a device.

### Counters and segments

`--watch-summary` temporarily joins the listed devices. It can start a watch if none is active. It returns sample numbers, counts and timestamps. A 1.1 desktop has no live activity counters, so that field is null. An MCP client can call `get_watch_overview` with no arguments to inspect only its own joined watches. This tool does not start a watch. Leaving one client never stops other clients' subscriptions.

`--record-watch` accepts 0–86,400 seconds. Keep the desktop running until the command returns. File paths stay local. Recording and report commands require unused output names. To export a replay JSON segment, use the `first_sequence` from `--archive-summary` instead of 1 if earlier records have been evicted.

~~~bash
"$cli" --archive-extract session.matterlog 1 16384 part.json
"$cli" --trace-summary part.json
~~~

`--archive-extract` uses an inclusive original sequence number and a limit of 1–16,384. In the portable trace, `evicted` is the offset before this segment and `archiveRange` describes the source recording. In its summary, `evicted` counts only records missing from the beginning of the archive.

| Archive field | Meaning |
| --- | --- |
| `missing_before` | Earlier records already unavailable when recording started |
| `end` | `duration`, `stopped`, `capacity`, `gap`, `disconnected`, `rotated` (a following part is required) or `joined` (validated offline merge). Gaps and disconnects end the affected recording |
| `sealed` | A closing block was found. Check `end` to see why recording stopped |
| `unfinished_bytes` | Bytes after the last complete line of an unsealed file. Only complete blocks are read. Broken, reordered or mixed completed blocks fail validation |
| `clock_reversed` | A clock regression was observed. Inspect records in sequence order |
