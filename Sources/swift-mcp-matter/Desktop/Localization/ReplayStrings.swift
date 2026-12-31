extension DeskLanguage {
    // MARK: - WatchOverviewPanel
    var localSubscriptions: String { text("Local Subscriptions", "本机订阅", "この Mac の購読") }

    func subscribedDevices(_ active: Int, _ total: Int) -> String {
        text("\(active) / \(number(total)) devices",
             "\(active) / \(number(total)) 台",
             "\(active) / \(number(total)) 台")
    }

    func retention(_ capacity: Int) -> String {
        text("Last \(number(capacity)) per device",
             "每台保留最近 \(number(capacity)) 条",
             "各デバイスの直近 \(number(capacity)) 件を保持")
    }

    var archivesHelp: String {
        text("Record multiple devices, open a folder or verify overlapping files",
             "多设备录制、打开归档目录或核对重叠文件",
             "複数デバイスの記録、フォルダの読み込み、重複ファイルの確認")
    }

    var totalEntries: String { text("Total entries", "累计记录", "累計件数") }
    var retainedEntries: String { text("Retained", "当前保留", "保持中") }
    var overwritten: String { text("Overwritten", "已覆盖", "上書き済み") }

    func replayDevice(_ name: String) -> String {
        text("Replay data for \(name)",
             "查看\(name)的订阅回放",
             "\(name)の購読データを再生")
    }

    func lastReport(_ time: String) -> String {
        text("Last report \(time)",
             "最近报告 \(time)",
             "最終報告 \(time)")
    }

    func outages(_ offline: Int, _ recoveries: Int) -> String {
        text("\(offline) outage\(offline == 1 ? "" : "s") · \(recoveries) recover\(recoveries == 1 ? "y" : "ies")",
             "离线 \(offline) 次 · 恢复 \(recoveries) 次",
             "オフライン \(offline) 回 · 復帰 \(recoveries) 回")
    }

    var bufferFull: String { text("Buffer full", "已写满", "上限到達") }

    func estimatedFull(_ time: String) -> String {
        text("At the current average rate, full by \(time)",
             "按平均变化频率，预计 \(time) 写满",
             "平均変化頻度からの上限到達予測 \(time)")
    }

    var subscriptionsNote: String {
        text("Select a device to freeze a snapshot. Totals include initial values, changes, connection updates and events. Reports count batches. Quiet devices may go a long time without changes.",
             "点击设备固定回放。累计记录包括初始值、值变化、连接状态和事件。报告按批次计数，安静的设备可能长时间没有变化。",
             "デバイスを選ぶと再生データが固定されます。累計には初期値、値の変化、接続状態、イベントが含まれます。報告は受信したバッチ単位で数えます。変化が少ない機器では長時間更新されないことがあります。")
    }

    var watchOnline: String { text("Subscription online", "订阅在线", "購読接続中") }
    var reports: String { text("Reports", "报告", "報告") }
    var valueChanges: String { text("Changes", "值变化", "値の変化") }
    var total: String { text("Total", "累计", "累計") }
    var retained: String { text("Kept", "保留", "保持") }

    // MARK: - ReplayDashboard
    var chooseReplay: String { text("Select a Device or Open a Replay", "选择设备或打开回放", "デバイスを選択するか再生ファイルを開く") }

    var replayHelp: String {
        text("Local subscriptions stay in memory by default. Export a replay as JSON or start continuous recording to keep it.",
             "本机订阅默认仅保留在内存。可导出回放 JSON，或主动开始连续归档。",
             "購読データは通常メモリにのみ保持されます。保存するには再生用 JSON を書き出すか、連続記録を開始します。")
    }

    var openReplay: String { text("Open Replay…", "打开回放…", "再生ファイルを開く…") }
    var openArchive: String { text("Open Archive…", "打开归档…", "記録を開く…") }
    var exportSubscriptions: String { text("Subscription Statistics (JSON)…", "订阅统计 JSON…", "購読統計（JSON）…") }
    var activityHTML: String { text("Activity Report (HTML)…", "活动报告 HTML…", "履歴レポート（HTML）…") }

    var archiveHTML: String {
        text("Activity Report for Entire Archive (HTML)…",
             "整份归档的活动报告 HTML…",
             "アーカイブ全体の履歴レポート（HTML）…")
    }

    var replayJSON: String {
        text("Replay with Actual Readings (JSON)…",
             "回放 JSON（含实际读数）…",
             "実測値を含む再生データ（JSON）…")
    }

    var replaySummary: String { text("Replay Summary (JSON)…", "回放摘要 JSON…", "再生データの概要（JSON）…") }

    func combinedHTML(_ count: Int) -> String {
        text("Combined Report (\(number(count)) measurement\(count == 1 ? "" : "s"), HTML)…",
             "联合报告 HTML（\(number(count)) 项）…",
             "統合レポート（\(number(count)) 項目、HTML）…")
    }

    var interactiveHTML: String {
        text("Offline Interactive Report (HTML)…",
             "离线交互报告 HTML…",
             "オフライン対話型レポート（HTML）…")
    }

    var comparisonMarkdown: String { text("Comparison Summary (Markdown)…", "对照摘要 Markdown…", "比較概要（Markdown）…") }
    var comparisonJSON: String { text("Comparison Summary (JSON)…", "对照摘要 JSON…", "比較概要（JSON）…") }

    var comparisonValues: String {
        text("Comparison Details with Actual Readings (JSON)…",
             "对照明细 JSON（含实际读数）…",
             "実測値を含む比較明細（JSON）…")
    }

    var refreshSnapshot: String { text("Get Latest", "取最新", "最新を取得") }
    var clearView: String { text("Clear View", "清除视图", "表示をクリア") }

    func frozen(_ time: String) -> String {
        text("Snapshot at \(time)  ·  Replay JSON includes timestamps and actual readings.",
             "固定于 \(time)  ·  回放 JSON 含时间与实际读数。",
             "固定時刻 \(time)  ·  再生用 JSON には時刻と実測値が含まれます。")
    }

    func archivePart(_ first: Int, _ last: Int) -> String {
        text("Archive segment #\(first) – #\(last)",
             "归档片段 #\(first) – #\(last)",
             "記録範囲 #\(first) – #\(last)")
    }

    func unavailablePrefix(_ count: Int) -> String {
        text("\(number(count)) earlier \(count == 1 ? "entry" : "entries") overwritten and unavailable for replay.",
             "订阅早期有 \(number(count)) 条记录已被覆盖，无法回放。",
             "以前の \(number(count)) 件は上書きされたため再生できません。")
    }

    var clockReversed: String {
        text("Timestamps moved backward. View events by sequence number. Charts and HA comparisons are unavailable.",
             "记录中有时间倒退。可按序号查看事件，暂不可绘图或对照 HA。",
             "記録時刻が逆行しています。連番でイベントを確認できますが、グラフの表示と HA との比較はできません。")
    }

    var replayMode: String { text("Replay content", "回放内容", "再生内容") }
    var readings: String { text("Readings", "读数曲线", "測定値") }
    var haHistory: String { text("HA History", "HA 历史对照", "HA 履歴比較") }
    var events: String { text("Connection & Events", "连接与事件", "接続とイベント") }
    var measurement: String { text("Measurement", "测量项", "測定項目") }

    var noReadings: String {
        text("No readings available. Check Connection & Events for status.",
             "暂无可用的读数。可切换到「连接与事件」查看状态。",
             "表示できる測定値がありません。「接続とイベント」で状態を確認できます。")
    }

    var connection: String { text("Connection", "连接", "接続") }
    var restarts: String { text("Restarts & Uptime", "重启与运行时长", "再起動と稼働時間") }
    var power: String { text("Power", "开关", "オン・オフ") }
    var invalidEvents: String { text("Events & Invalid Readings", "事件与失效", "イベントと無効な値") }

    func signalCounts(_ rises: Int, _ drops: Int, _ toggles: Int) -> String {
        text("Reboot counter increases \(rises) · Uptime drops \(drops) · Power changes \(toggles)",
             "重启计数增加 \(rises) 次 · 运行时长回退 \(drops) 次 · 开关变化 \(toggles) 次",
             "再起動カウンタの増加 \(rises) 回 · 稼働時間の減少 \(drops) 回 · オン・オフの変化 \(toggles) 回")
    }

    var signalsHelp: String {
        text("Changes are counted separately as this Mac receives them. Multiple entries may refer to one restart and may arrive after it happened.",
             "这里按本机收到的变化分别计数。多条记录可能指向同一次重启，上报时间可能晚于实际发生时间。",
             "この Mac で受信した変化を個別に数えます。複数の記録が同じ再起動を指したり、実際の発生時刻より遅れて届いたりする場合があります。")
    }

    var noSignals: String {
        text("No matching events in this segment.",
             "当前片段没有符合条件的记录。",
             "この範囲に該当する記録はありません。")
    }

    // MARK: - ReplayHistoryPanel

    func compareWholeArchive(_ count: Int) -> String {
        text("The comparison uses all \(self.entries(count)) in the archive. Paging changes only the chart and event list.",
             "对照使用归档中全部 \(number(count)) 条记录。翻页只改变曲线和事件列表。",
             "比較にはアーカイブ全体の \(number(count)) 件を使用します。ページを移動してもグラフとイベント一覧のみが変わります。")
    }

    var importHistory: String { text("Import HA History CSV…", "导入 HA 历史 CSV…", "HA 履歴 CSV を読み込む…") }
    var replaceCSV: String { text("Replace CSV…", "更换 CSV…", "CSV を変更…") }
    var haEntity: String { text("HA entity", "HA 实体", "HA エンティティ") }
    var chooseEntity: String { text("Select matching entity", "选择对应实体", "対応するエンティティを選択") }

    var downloadHistory: String {
        text("In HA History, select an entity and download the data from the menu.",
             "在 HA「历史」中选择实体，再从菜单下载数据。",
             "HA の「履歴」でエンティティを選び、メニューからデータをダウンロードします。")
    }

    var window: String { text("Match window", "匹配窗口", "照合範囲") }

    func rows(_ count: Int) -> String {
        text("\(number(count)) row\(count == 1 ? "" : "s")",
             "\(number(count)) 行",
             "\(number(count)) 行")
    }

    var compareChanges: String { text("Compare Changes", "对照变化", "変化を比較") }
    var rawValueLabel: String { text("Raw Matter value", "Matter 原始数值", "Matter の生の値") }

    func matchHelp(_ unit: String) -> String {
        text("Confirm the same device and units (\(unit)). Both the before and after values must match uniquely in both directions within the window.",
             "请确认实物与单位相同（\(unit)）。两边的变化前后值需一致，且在窗口内互相唯一。",
             "同じ実機で単位（\(unit)）が一致することを確認してください。変化前後の値が一致し、照合範囲内で双方向に一意に対応する必要があります。")
    }

    func commonRange(_ begin: String, _ end: String) -> String {
        text("Overlap  \(begin) – \(end)",
             "共同区间  \(begin) – \(end)",
             "共通期間  \(begin) – \(end)")
    }

    var matched: String { text("Unique matches", "唯一匹配", "一意に一致") }
    var unmatched: String { text("Unmatched · Mac / HA", "未匹配 · 本机 / HA", "不一致 · Mac / HA") }
    var medianOffset: String { text("Median offset", "时间差中位数", "時刻差の中央値") }
    var absoluteP95: String { text("Absolute P95", "绝对值 P95", "絶対値 P95") }

    var unmatchedHelp: String {
        text("Unmatched entries are counted on each side. A change outside the window can leave an entry on both sides.",
             "未匹配按两端分别计数。同一次变化超过窗口时，两端可能各留一条记录。",
             "未照合の記録は双方で別々に数えます。同じ変化が照合範囲外になると、両方に 1 件ずつ残る場合があります。")
    }

    var addedToReport: String { text("Added to Report", "已加入联合报告", "統合レポートに追加済み") }
    var replaceSelection: String { text("Update Selection", "更新此项", "この項目を更新") }
    var addToReport: String { text("Add to Report", "加入联合报告", "統合レポートに追加") }

    func selectedCount(_ count: Int) -> String {
        text("\(number(count)) selected",
             "已选 \(number(count)) 项",
             "\(number(count)) 項目を選択中")
    }

    func removeSelection(_ label: String, _ entity: String) -> String {
        text("Remove \(label)  ·  \(entity)",
             "移除 \(label)  ·  \(entity)",
             "\(label) を削除  ·  \(entity)")
    }

    var combineHint: String {
        text("Combine multiple measurements in one report.",
             "可合并多个测量项。",
             "複数の測定項目をまとめられます。")
    }

    var exportCombinedHint: String {
        text("Use Export at the top right to create a combined report.",
             "从右上角「导出」生成联合报告。",
             "右上の「書き出す」から統合レポートを作成できます。")
    }

    func changeDetails(_ count: Int) -> String {
        text("Change Details · \(number(count))",
             "变化明细 · \(number(count))",
             "変化の詳細 · \(number(count)) 件")
    }

    var unmatchedOnly: String { text("Unmatched only", "仅未匹配", "未照合のみ") }

    var noComparableChanges: String {
        text("No comparable state changes during the overlap.",
             "共同时间内没有可比较的状态变化。",
             "共通期間に比較できる状態変化がありません。")
    }

    var emptyFilter: String { text("No entries match this filter.", "当前筛选没有记录。", "条件に一致する記録はありません。") }
    var offset: String { text("Offset", "时间差", "時刻差") }

    // MARK: - TraceChart
    var timestampOffset: String { text("Timestamp offset", "记录时间差", "記録時刻の差") }

    var noUniqueMatch: String {
        text("No unique matches to calculate an offset.",
             "没有唯一匹配的变化，无法计算时间差。",
             "一意に一致する変化がないため、時刻差を計算できません。")
    }

    var noValidReadings: String { text("No valid readings in this segment.", "本段没有有效读数。", "この範囲に有効な測定値はありません。") }
    var largestOffset: String { text("Largest Absolute Offset", "最大绝对值", "最大絶対値") }
    var maximum: String { text("Maximum", "最大值", "最大値") }
    var previousPoint: String { text("Previous point", "上一个点", "前の点") }
    var timeSelection: String { text("Select entry by time", "按时间选择记录", "時刻で記録を選択") }
    var nextPoint: String { text("Next point", "下一个点", "次の点") }

    func chartHelp(_ count: Int) -> String {
        text("The chart keeps each segment’s first, last and extreme values. Use the slider to inspect all \(number(count)) points.",
             "曲线按段保留首尾和极值，拖动滑杆可查看全部 \(number(count)) 个点。",
             "グラフには各区間の始点、終点、最大値、最小値を残しています。スライダーで全 \(number(count)) 点を確認できます。")
    }

    var onePoint: String { text("Only one valid reading.", "只有一条有效记录。", "有効な記録は 1 件だけです。") }
    var receiptTime: String { text("Received on this Mac", "本机接收时间", "この Mac の受信時刻") }
    var milliseconds: String { text("Milliseconds", "毫秒", "ミリ秒") }
    var segment: String { text("Segment", "段", "区間") }
    var selected: String { text("Selection", "选中", "選択中") }
}
