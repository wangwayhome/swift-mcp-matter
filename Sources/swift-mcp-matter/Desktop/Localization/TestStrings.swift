extension DeskLanguage {
    // MARK: - ProfilePanel

    var chooseProfile: String {
        text("Choose a capability profile for the same model",
             "选取同型号设备的能力清单",
             "同じ型番のデバイスの機能一覧を選択")
    }

    var importedProfile: String { text("Imported profile", "导入清单", "読み込んだ機能一覧") }
    var baselineTitle: String { text("Capability Baselines", "设备能力基线", "デバイス機能の基準") }

    func baselineCount(_ used: Int, _ total: Int) -> String {
        text("\(used) / \(total) saved",
             "\(used) / \(total) 份",
             "\(used) / \(total) 件を保存済み")
    }

    var baselineHelp: String {
        text("Save a baseline before an update, then compare it with the device. You can also import a profile for the same model. This only reads capabilities and never installs firmware.",
             "升级前保存一次，升级后与实机对比。也可以导入同型号清单。只读取设备能力，不安装固件。",
             "更新前に基準を保存して、更新後の実機と比較できます。同じ型番の機能一覧も読み込めます。機能を読み取るだけで、ファームウェアはインストールしません。")
    }

    var saveBaseline: String { text("Save Baseline", "保存当前基线", "現在の状態を保存") }
    var importProfile: String { text("Import & Compare…", "导入并对比…", "読み込んで比較…") }
    var exportProfile: String { text("Export Current Profile…", "导出当前清单…", "現在の一覧を書き出す…") }
    var savedBaselines: String { text("Saved baselines", "已存基线", "保存した基準") }

    func baselineDate(_ date: String, _ firmware: String) -> String {
        text("\(date) · Firmware \(firmware)",
             "\(date) · 固件 \(firmware)",
             "\(date) · ファームウェア \(firmware)")
    }

    func profileCounts(_ endpoints: Int, _ clusters: Int, _ attributes: Int, _ commands: Int) -> String {
        text("\(endpoints) endpoint\(endpoints == 1 ? "" : "s")  ·  \(clusters) cluster\(clusters == 1 ? "" : "s")  ·  \(attributes) attribute\(attributes == 1 ? "" : "s")  ·  \(commands) command\(commands == 1 ? "" : "s")",
             "\(endpoints) 个端点  ·  \(clusters) 个集群  ·  \(attributes) 个属性  ·  \(commands) 个命令",
             "エンドポイント \(endpoints) 個  ·  クラスタ \(clusters) 個  ·  属性 \(attributes) 件  ·  コマンド \(commands) 件")
    }

    var compareDevice: String { text("Compare with Device", "与当前设备对比", "現在のデバイスと比較") }
    var localBaseline: String { text("Local baseline", "本机基线", "この Mac の基準") }
    var exportBaseline: String { text("Export Baseline…", "导出这份基线…", "基準を書き出す…") }
    var remove: String { text("Remove…", "移除…", "削除…") }
    var removeQuestion: String { text("Remove this local baseline?", "移除选中的本机基线？", "選択した基準をこの Mac から削除しますか？") }
    var removeBaseline: String { text("Remove Baseline", "移除本机基线", "基準を削除") }

    var removeHelp: String {
        text("The device and pairing won’t change. Export this profile first if you want to keep a copy.",
             "不会修改设备或配对关系。需要保留时，请先导出这份清单。",
             "デバイスやペアリングには影響しません。残しておきたい場合は、先にこの機能一覧を書き出してください。")
    }

    var exportComparison: String { text("Export Comparison", "导出对比", "比較結果を書き出す") }

    // MARK: - ReportPanel
    var deviceTests: String { text("Device Tests", "设备验收", "デバイステスト") }

    var auditHelp: String {
        text("The read-only test reads the device three times and checks endpoints, values and clusters.",
             "只读验收将连续读取三次，并核对设备的端点、读数和集群清单。",
             "読み取り専用テストでは 3 回連続で読み取り、エンドポイント、測定値、クラスタ一覧を確認します。")
    }

    var audit: String { text("Run Read-Only Test", "开始只读验收", "読み取りテストを実行") }

    func lightTest(_ endpoint: UInt16) -> String {
        text("Test Light · Endpoint \(endpoint)…",
             "灯光实控测试 · 端点 \(endpoint)…",
             "照明操作テスト · EP \(endpoint)…")
    }

    var running: String { text("Running…", "正在执行…", "実行中…") }

    func confirmLightTest(_ name: String, _ endpoint: UInt16) -> String {
        text("Test the light on \(name), endpoint \(endpoint), with real commands?",
             "对 \(name) 端点 \(endpoint) 执行实控测试？",
             "\(name) のエンドポイント \(endpoint) で照明を実際に操作してテストしますか？")
    }

    var runAndRestore: String { text("Run and Attempt Restore", "执行并尝试恢复", "実行して復元を試みる") }

    var lightWarning: String {
        text("The light will switch on or off. Brightness and color temperature may also change. The test will try to restore the original settings and verify them. Make sure it’s safe and wait for the result before quitting.",
             "灯会实际开关，并按能力改变亮度和色温。测试后将尝试恢复原值并回读。请确保现场安全，等待结果后再退出。",
             "照明が実際に点灯・消灯し、対応機種では明るさや色温度も変わります。テスト後に元の状態への復元を試み、読み取って確認します。周囲の安全を確認し、結果が出るまでアプリを終了しないでください。")
    }

    var session: String { text("This session", "本次会话", "今回のセッション") }
    var lightControlTest: String { text("Light control", "灯光实控", "照明操作") }
    var readOnlyTest: String { text("Read-only test", "只读验收", "読み取りテスト") }

    func reportTitle(_ time: String, _ mode: String, _ result: String) -> String {
        text("\(time)  ·  \(mode)  ·  \(result)",
             "\(time)  ·  \(mode)  ·  \(result)",
             "\(time)  ·  \(mode)  ·  \(result)")
    }

    func reportLimit(_ limit: Int) -> String {
        text("Last \(limit) reports. Export before quitting.",
             "保留最近 \(limit) 份，退出前可导出",
             "直近 \(limit) 件を保持します。終了前に書き出せます")
    }

    var testPassed: String { text("Test Passed", "验收通过", "合格") }
    var testFailed: String { text("Test Failed", "验收未通过", "不合格") }
    var exportReport: String { text("Export Report", "导出报告", "レポートを書き出す") }

    var restored: String {
        text("Final readback matches the original state.",
             "最终回读与测试前一致",
             "最終読み取り値はテスト前と一致しました")
    }

    var notRestored: String {
        text("Restore unconfirmed. Check the light.",
             "未确认恢复，请检查灯具",
             "復元を確認できません。照明を確認してください")
    }

    func expected(_ value: String) -> String {
        text("Expected  \(value)",
             "预期  \(value)",
             "期待値  \(value)")
    }

    func actual(_ value: String) -> String {
        text("Actual  \(value)",
             "实际  \(value)",
             "実際の値  \(value)")
    }

    // MARK: - LabView
    var compareHA: String { text("Compare HA Diagnostics…", "对照 HA 诊断…", "HA の診断と比較…") }
    var testing: String { text("Stability Test in Progress", "稳定性测试进行中", "安定性テストを実行中") }

    func roundCount(_ completed: Int, _ total: Int) -> String {
        text("\(completed) / \(total) rounds",
             "\(completed) / \(total) 轮",
             "\(completed) / \(total) 回")
    }

    var stopTest: String { text("Stop…", "停止…", "停止…") }

    func testProgress(_ devices: Int, _ seconds: Int) -> String {
        text("Testing \(devices) device\(devices == 1 ? "" : "s") with a \(seconds)-second wait after each round. You can change pages or close the window. Quitting the app stops the test.",
             "\(devices) 台设备，每轮结束后等待 \(seconds) 秒。可切换页面或关闭窗口。退出应用将停止本次测试。",
             "\(devices) 台を測定し、各回の終了後に \(seconds) 秒待ちます。画面を移動したりウインドウを閉じたりできます。アプリを終了するとテストが停止します。")
    }

    var addFirst: String { text("Add a Device First", "请先添加设备", "先にデバイスを追加してください") }
    var previousReports: String { text("Test history", "历史报告", "テスト履歴") }

    func historyTitle(_ time: String, _ count: Int, _ result: String) -> String {
        text("\(time) · \(count) device\(count == 1 ? "" : "s") · \(result)",
             "\(time) · \(count) 台 · \(result)",
             "\(time) · \(count) 台 · \(result)")
    }

    func historyLimit(_ limit: Int) -> String {
        text("This Mac keeps the last \(limit) tests, including partial results. Exports use device numbers and omit device names, node IDs and raw sensor values.",
             "本机保留最近 \(limit) 次测试，包括已停止的部分报告。导出使用序号，不包含设备名称、节点号或传感器原始值。",
             "この Mac には停止したテストも含めて直近 \(limit) 件を保存します。書き出しには通し番号を使い、デバイス名、ノード ID、センサーの生データは含めません。")
    }

    var stopQuestion: String {
        text("Stop the stability test and keep completed samples?",
             "停止稳定性测试并保留已完成的采样？",
             "安定性テストを停止して、測定済みの結果を保存しますか？")
    }

    var stopAndSave: String { text("Stop & Save", "停止并保存", "停止して保存") }
    var stabilityTest: String { text("Read-Only Stability Test", "只读稳定性测试", "読み取り専用の安定性テスト") }

    func chooseDevices(_ count: Int) -> String {
        text("Devices · \(count)",
             "选择设备 · \(count) 台",
             "デバイスを選択 · \(count) 台")
    }

    var rounds: String { text("Rounds", "轮次", "回数") }
    var interval: String { text("Interval", "间隔", "間隔") }

    func seconds(_ value: Int) -> String {
        text("\(value) s",
             "\(value) 秒",
             "\(value) 秒")
    }

    var startSampling: String { text("Start Test", "开始采样", "測定開始") }

    var waitingLimit: String {
        text("Total wait exceeds 24 hours. Reduce the rounds or shorten the interval.",
             "等待时间超过 24 小时，请减少轮数或缩短间隔。",
             "合計待ち時間が 24 時間を超えます。回数を減らすか間隔を短くしてください。")
    }

    func planSummary(_ reads: Int) -> String {
        text("\(reads) read\(reads == 1 ? "" : "s") in total. The interval starts after each round. Tests check connectivity, endpoints and attributes without switching devices.",
             "共 \(reads) 次读取。每轮结束后计时间隔，检查连接、端点和属性，不会切换设备。",
             "合計 \(reads) 回読み取ります。各回の終了後に待ち時間を計ります。接続、エンドポイント、属性を確認し、デバイスの状態は変更しません。")
    }

    var sampleDevices: String { text("Devices to Test", "采样设备", "測定するデバイス") }
    var first32: String { text("First 32", "前 32 台", "先頭 32 台") }
    var selectAll: String { text("Select All", "全选", "すべて選択") }
    var clear: String { text("Clear", "清空", "選択を解除") }

    func deviceNumber(_ number: Int) -> String {
        text("Device \(number)",
             "设备 \(number)",
             "デバイス \(number)")
    }

    func normalCount(_ count: Int) -> String {
        text("\(count) passed",
             "\(count) 正常",
             "正常 \(count) 件")
    }

    func issueCount(_ count: Int) -> String {
        text("\(count) issue\(count == 1 ? "" : "s")",
             "\(count) 异常",
             "異常 \(count) 件")
    }

    func sampleCount(_ completed: Int, _ target: Int) -> String {
        text("\(completed) / \(target) reads",
             "\(completed) / \(target) 次",
             "\(completed) / \(target) 回")
    }

    var device: String { text("Device", "设备", "デバイス") }
    var successRatio: String { text("Passed / Tested", "正常 / 已测", "正常 / 測定済み") }
    var recoveries: String { text("Recoveries", "恢复", "復帰") }
    var changes: String { text("Changes", "变化", "変化") }
    var peak: String { text("Max", "最大", "最大") }

    var latencyHelp: String {
        text("Times are in milliseconds for reads with a response. Changes count attributes that differ between consecutive successful samples.",
             "耗时单位为毫秒，仅统计有响应的读取。变化为相邻正常采样中改变的属性数量。",
             "所要時間は応答のあった読み取りのみを対象とし、単位はミリ秒です。変化は、連続した正常な測定の間で値が変わった属性の数です。")
    }

    func latencyChart(_ name: String) -> String {
        text("Read Time · \(name)",
             "读取耗时 · \(name)",
             "読み取り時間 · \(name)")
    }

    var selectChartHint: String {
        text("Select a device above to change the chart.",
             "选择上表设备切换曲线",
             "上の表でデバイスを選ぶとグラフが切り替わります")
    }

    var elapsedMS: String { text("Time (ms)", "耗时（毫秒）", "所要時間（ミリ秒）") }

    func sampleResult(_ round: Int, _ time: String, _ outcome: String, _ elapsed: Int) -> String {
        text("Round \(round) · \(time) · \(outcome) · \(elapsed) ms",
             "第 \(round) 轮 · \(time) · \(outcome) · \(elapsed) ms",
             "\(round) 回目 · \(time) · \(outcome) · \(elapsed) ms")
    }

    var noSamples: String { text("No completed samples yet.", "尚无已完成的采样", "測定結果はまだありません") }

    // MARK: - OfflinePanel

    var chooseDiagnostics: String {
        text("Choose a Home Assistant Matter device diagnostic file",
             "选择 Home Assistant 的 Matter 设备诊断文件",
             "Home Assistant の Matter デバイス診断ファイルを選択")
    }

    var haDiagnostics: String { text("HA Diagnostics Comparison", "HA 诊断对照", "HA 診断との比較") }
    var cachedOnline: String { text("Cached as online", "缓存标记为在线", "キャッシュではオンライン") }
    var cachedOffline: String { text("Cached as offline", "缓存标记为离线", "キャッシュではオフライン") }
    var confirmSameDevice: String { text("Select the same physical device", "请确认并选择同一台设备", "同じ実機であることを確認して選択") }
    var compareLive: String { text("Compare Live Readings", "比对实时读数", "現在の値と比較") }
    var showAll: String { text("Show all", "显示全部", "すべて表示") }

    var incompleteFields: String {
        text("Some fields are incomplete. Read again to confirm.",
             "存在未完整读取的字段，请重新读取确认。",
             "一部の項目を取得できませんでした。再読み取りして確認してください。")
    }

    var export: String { text("Export", "导出", "書き出す") }
    var exportOffline: String { text("Offline Summary (JSON)…", "离线摘要 JSON…", "オフライン概要（JSON）…") }
    var exportReference: String { text("MCP Reference (JSON)…", "MCP 对照数据 JSON…", "MCP 比較用データ（JSON）…") }
    var compareMarkdown: String { text("Comparison Report (Markdown)…", "对比报告 Markdown…", "比較レポート（Markdown）…") }
    var compareJSON: String { text("Comparison Report (JSON)…", "对比报告 JSON…", "比較レポート（JSON）…") }
    var backToCache: String { text("Back to Cached Values", "返回缓存详情", "キャッシュの詳細に戻る") }
    var field: String { text("Field", "字段", "項目") }
    var haCache: String { text("HA Cache", "HA 缓存", "HA キャッシュ") }
    var matterLive: String { text("Live Matter", "Matter 实时", "Matter 現在値") }
    var result: String { text("Result", "结果", "結果") }

    // MARK: - OperationsView
    var unknownDevice: String { text("Unregistered device", "未登记设备", "未登録のデバイス") }

    func exportCalls(_ count: Int) -> String {
        text("Export \(count) Call\(count == 1 ? "" : "s")…",
             "导出 \(count) 条…",
             "\(count) 件を書き出す…")
    }

    func operationHelp(_ limit: Int) -> String {
        text("Only the last \(limit) completed MCP calls in this session are kept. A successful call doesn’t guarantee the device acted. Check the readback to confirm.",
             "仅保留本次运行最近 \(limit) 条已结束的 MCP 调用。返回成功不代表设备动作完成，验收请查看回读结果。",
             "今回のセッションで完了した直近 \(limit) 件の MCP 呼び出しを保持します。成功応答だけでは実機の動作は確認できません。読み取り結果も確認してください。")
    }

    var filter: String { text("Filter", "筛选", "絞り込み") }
    var all: String { text("All", "全部", "すべて") }
    var writes: String { text("Device Writes", "设备写入", "書き込み") }
    var issues: String { text("Issues", "异常", "異常") }
    var operationSearch: String { text("Search tools or devices", "搜索工具或设备", "ツールまたはデバイスを検索") }
    var waitingForMCP: String { text("Waiting for MCP Calls", "等待 MCP 客户端调用", "MCP 呼び出しを待っています") }
    var noCalls: String { text("No Matching Calls", "没有符合条件的记录", "該当する履歴がありません") }

    var operationPrivacy: String {
        text("Arguments, responses and error text aren’t logged. Exports contain only the time, tool, result category and duration.",
             "不记录参数、返回内容或错误原文。导出仅含时间、工具、结果分类和耗时。",
             "引数、応答内容、エラー原文は記録しません。時刻、ツール名、結果の分類、所要時間だけを書き出します。")
    }

    var completedAt: String { text("Completed at", "完成时间", "完了時刻") }
    var tool: String { text("Tool", "工具", "ツール") }
    var elapsed: String { text("Duration", "耗时", "所要時間") }
}
