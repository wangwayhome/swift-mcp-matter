extension DeskLanguage {
    // MARK: - DesktopApp
    var openDesk: String { text("Open Matter Desk", "打开 Matter Desk", "Matter Desk を開く") }
    var viewTestProgress: String { text("View Test Progress", "查看稳定性进度", "テストの進捗を表示") }
    var lab: String { text("Test Center", "验收中心", "テストセンター") }
    var viewRecording: String { text("View Active Recording", "查看正在进行的归档", "記録状況を表示") }
    var replay: String { text("Subscription Replay", "订阅回放", "購読データの再生") }

    func recordingMenu(_ count: Int) -> String {
        text("Archives · \(number(count)) recording\(count == 1 ? "" : "s")",
             "归档中心 · \(number(count)) 台录制中",
             "アーカイブ · \(number(count)) 台を記録中")
    }

    var archives: String { text("Archives", "归档中心", "アーカイブ") }
    var online: String { text("Online", "在线", "オンライン") }
    var pending: String { text("Unconfirmed", "待确认", "未確認") }
    var quitDesk: String { text("Quit Matter Desk", "退出 Matter Desk", "Matter Desk を終了") }
    var overview: String { text("Device Overview", "设备总览", "デバイス一覧") }
    var sampling: String { text("Sampling", "采样中", "測定中") }
    var operations: String { text("MCP Activity", "MCP 调用记录", "MCP 呼び出し履歴") }
    var localDevices: String { text("Local Devices", "本机设备", "ローカルデバイス") }
    var searchPrompt: String { text("Name, room or model", "搜索名称、房间或型号", "名前・部屋・型番で検索") }
    var mcpReady: String { text("Local MCP ready", "本机 MCP 已就绪", "ローカル MCP 準備完了") }
    var mcpConnecting: String { text("Connecting to controller…", "正在连接本机控制器", "コントローラに接続中…") }
    var startupFailed: String { text("Couldn’t Start the Controller", "无法启动控制器", "コントローラを起動できません") }
    var retry: String { text("Retry", "重试", "再試行") }
    var starting: String { text("Starting Matter…", "正在启动 Matter…", "Matter を起動中…") }
    var firstDevice: String { text("Connect Your First Device", "连接第一台设备", "最初のデバイスを接続") }

    var sharingHelp: String {
        text("In Home Assistant, open the device page, choose Share device, then enter the temporary pairing code here.",
             "在 Home Assistant 打开设备页，选择「共享设备」，然后输入临时配对码。",
             "Home Assistant のデバイス画面で「デバイスの共有」を選び、発行された一時ペアリングコードをここに入力します。")
    }

    var addDevice: String { text("Add Device", "添加设备", "デバイスを追加") }
    var refresh: String { text("Refresh Devices", "刷新设备", "デバイスを更新") }
    var inspectDiagnostics: String { text("Inspect HA Diagnostics", "分析 HA 诊断文件", "HA の診断ファイルを解析") }
    var ok: String { text("OK", "好", "OK") }

    // MARK: - Overview

    func onlineCount(_ online: Int, _ total: Int) -> String {
        text("\(online) / \(number(total)) online",
             "\(online) / \(number(total)) 在线",
             "\(online) / \(number(total)) 台がオンライン")
    }

    var controllers: String { text("Controllers", "控制器总览", "コントローラ一覧") }

    var controllersHelp: String {
        text("Check controller slots and vendors without changing devices",
             "只读核对本机设备的控制器名额和厂商",
             "各デバイスの登録枠とベンダーを読み取り専用で確認します")
    }

    func subscriptions(_ active: Int, _ retained: Int) -> String {
        text("\(active) subscribed · \(number(retained)) retained",
             "\(active) 台订阅中 · 保留 \(number(retained)) 条",
             "\(active) 台を購読中 · \(number(retained)) 件保持")
    }

    var subscriptionsHelp: String {
        text("View subscription counts and replay data for each device",
             "查看各设备的订阅计数与回放",
             "デバイスごとの購読件数と再生データを表示")
    }

    func readOnlyCount(_ count: Int) -> String {
        text("\(number(count)) read-only",
             "\(number(count)) 台只读",
             "\(number(count)) 台が読み取り専用")
    }

    var systemTrust: String { text("System trust", "系统认证", "システムの信頼設定") }

    func trustRoots(_ count: Int) -> String {
        text("\(number(count)) production root certificate\(count == 1 ? "" : "s")",
             "\(number(count)) 个生产根证书",
             "本番用ルート証明書 \(number(count)) 件")
    }

    var room: String { text("Room", "房间", "部屋") }
    var allRooms: String { text("All Rooms", "全部房间", "すべての部屋") }
    var unassigned: String { text("Unassigned", "未分配", "未設定") }
    var allAccess: String { text("All Access Levels", "全部权限", "すべての権限") }
    var clearFilters: String { text("Clear Filters", "清除筛选", "絞り込みを解除") }

    func deviceCount(_ count: Int) -> String {
        text("\(number(count)) device\(count == 1 ? "" : "s")",
             "\(number(count)) 台",
             "\(number(count)) 台")
    }

    var noMatchingDevices: String { text("No Matching Devices", "没有匹配的设备", "該当するデバイスがありません") }

    var overviewHelp: String {
        text("Select a device to see endpoints, live activity and test reports.",
             "选择设备可查看端点、实时变化和验收报告。",
             "デバイスを選ぶと、エンドポイント、最新の変化、テスト結果を確認できます。")
    }

    var reading: String { text("Reading…", "读取中…", "読み取り中…") }
    var unconfirmed: String { text("Connection unconfirmed", "未确认在线", "接続未確認") }
    var readOnly: String { text("Read-only", "只读", "読み取り専用") }

    var readOnlyHelp: String {
        text("Read-only in both Matter Desk and MCP",
             "本机与 MCP 均只读",
             "アプリと MCP はどちらも読み取り専用です")
    }

    func desktopAccess(_ detail: String) -> String {
        text("Desktop control is enabled. \(detail)",
             "桌面可控制。\(detail)",
             "アプリから操作できます。\(detail)")
    }

    var testDevice: String { text("Test device with unverified identity", "实验设备，身份未验证", "身元未確認のテスト機器") }
    var fullPrefix: String { text("Full ", "已满 ", "満杯 ") }
    var controllerPrefix: String { text("Slots ", "控制器 ", "登録枠 ") }

    var fullHelp: String {
        text("All controller slots are in use. Check the original platform before adding another controller.",
             "控制器名额已满。请在原平台核对后再添加其他控制器。",
             "登録枠に空きがありません。コントローラを追加する前に元のプラットフォームで確認してください。")
    }

    var slotsHelp: String {
        text("Controller slots in use and total capacity",
             "已连接控制器和总容量",
             "使用中の登録枠と総数")
    }

    func viewDevice(_ name: String, _ status: String) -> String {
        text("View \(name), \(status)",
             "查看 \(name)，\(status)",
             "\(name)を表示、\(status)")
    }

    var localSettings: String { text("Local Device Settings", "本机设备设置", "この Mac でのデバイス設定") }
    var nameLabel: String { text("Name", "名称", "名前") }
    var defaultName: String { text("Use device name", "使用设备名称", "デバイス名を使用") }
    var optional: String { text("Optional", "可留空", "省略可") }
    var readOnlyDevice: String { text("Read-only device", "只读设备", "読み取り専用にする") }
    var clients: String { text("MCP clients", "MCP 客户端", "MCP クライアント") }

    var readOnlyExplanation: String {
        text("Matter Desk and MCP can only read this device. Other controllers are unaffected.",
             "本机应用和 MCP 都只读。其他控制器不受影响。",
             "アプリと MCP は読み取り専用です。他のコントローラには影響しません。")
    }

    var cancel: String { text("Cancel", "取消", "キャンセル") }
    var save: String { text("Save", "保存", "保存") }
}
