# 订阅统计与连续归档

在侧栏点「订阅回放」。顶部的「本机订阅」显示实时计数，点击设备行会固定一份回放。上面的计数会继续变化，下面的回放会保持在选中时刻。需要看新变化时点「取最新」。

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

## 保存和重看

1. 选中正在订阅的设备，在「连续归档」选时长，点「开始归档…」。桌面端每次录一台，支持 5 分钟、1 小时、6 小时、12 小时和 24 小时。选择本机私有目录中的新文件。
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

Use the executable in the unpacked directory. In a checkout use `.build/release/swift-mcp-matter`. Only the first two commands need a running Matter Desk desktop (1.1 or later). Choose the current 1-based sample from `list_devices`. The sample and entity below are examples. The recorder runs in the foreground. Use Ctrl-C to drain pending pages and stop, or specify zero seconds to copy only the retained records.

~~~bash
umask 077
./swift-mcp-matter --watch-summary
./swift-mcp-matter --record-watch 1 3600 session.matterlog
./swift-mcp-matter --archive-summary session.matterlog
./swift-mcp-matter --activity-report session.matterlog activity.html
./swift-mcp-matter --compare-ha-history session.matterlog 1 temperature_c history.csv sensor.temperature
./swift-mcp-matter --history-report session.matterlog history.csv report.html 1 temperature_c sensor.temperature
~~~

`--watch-summary` temporarily joins the listed devices. It can start a watch if none is active. It returns sample numbers, counts and timestamps. A 1.1 desktop has no live activity counters, so that field is null. An MCP client can call `get_watch_overview` with no arguments to inspect only its own joined watches. This tool does not start a watch. Leaving one client never stops other clients' subscriptions.

`--record-watch` accepts 0–86,400 seconds. Keep the desktop running until the command returns. File paths stay local. Recording and report commands require unused output names. To export a replay JSON segment, use the `first_sequence` from `--archive-summary` instead of 1 if earlier records have been evicted.

~~~bash
./swift-mcp-matter --archive-extract session.matterlog 1 16384 part.json
./swift-mcp-matter --trace-summary part.json
~~~

`--archive-extract` uses an inclusive original sequence number and a limit of 1–16,384. In the portable trace, `evicted` is the offset before this segment and `archiveRange` describes the source recording. In its summary, `evicted` counts only records missing from the beginning of the archive.

| Archive field | Meaning |
| --- | --- |
| `missing_before` | Earlier records already unavailable when recording started |
| `end` | `duration`, `stopped`, `capacity`, `gap` or `disconnected`. A gap or disconnect ends recording and returns a nonzero CLI status. No automatic stitching |
| `sealed` | A closing block was found. Check `end` to see why recording stopped |
| `unfinished_bytes` | Bytes after the last complete line of an unsealed file. Only complete blocks are read. Broken, reordered or mixed completed blocks fail validation |
| `clock_reversed` | A clock regression was observed. Inspect records in sequence order |
