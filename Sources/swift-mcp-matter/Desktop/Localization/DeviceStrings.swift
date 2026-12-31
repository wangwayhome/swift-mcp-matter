extension DeskLanguage {
    // MARK: - DeviceDetail
    var connecting: String { text("Connecting", "连接中", "接続中") }
    var controllable: String { text("Control enabled", "可控制", "操作可能") }
    var settings: String { text("Device Settings", "设备设置", "デバイス設定") }
    var details: String { text("Details", "详情", "詳細") }
    var status: String { text("Status", "状态", "状態") }
    var capabilities: String { text("Capabilities", "能力", "機能") }
    var baseline: String { text("Baseline", "基线对比", "基準と比較") }
    var activity: String { text("Activity", "动态", "履歴") }
    var tests: String { text("Tests", "验收", "テスト") }
    var readFailed: String { text("Read failed. ", "本次读取失败。", "読み取れませんでした。") }

    var staleRead: String {
        text("Read failed. Showing previous values. ",
             "本次读取失败，显示上次读数。",
             "読み取りに失敗したため、前回の値を表示しています。")
    }

    var unverifiedDevice: String {
        text("This test device did not pass attestation during pairing.",
             "实验设备，配对时未通过设备认证。",
             "このテスト機器はペアリング時のデバイス認証に合格していません。")
    }

    func endpointNumber(_ id: UInt16) -> String {
        text("Endpoint \(id)",
             "端点 \(id)",
             "エンドポイント \(id)")
    }

    func clusters(_ count: Int) -> String {
        text("\(number(count)) cluster\(count == 1 ? "" : "s")",
             "\(number(count)) 个集群",
             "クラスタ \(number(count)) 個")
    }

    var deviceNetwork: String { text("Device & Network", "设备与网络", "デバイスとネットワーク") }
    var noSlots: String { text("No free controller slots", "控制器名额已满", "コントローラの空き枠なし") }

    func fabricLabel(_ label: String) -> String {
        text("Local controller label  \(label)",
             "本机控制器标签  \(label)",
             "この Mac のコントローラ名  \(label)")
    }

    func nodeDetails(_ id: UInt64, _ attestation: String, _ time: String, _ latency: Int) -> String {
        text("Node \(id)  ·  \(attestation)  ·  Last read \(time)  ·  \(latency) ms",
             "节点 \(id)  ·  \(attestation)  ·  最近读取 \(time)  ·  \(latency) ms",
             "ノード \(id)  ·  \(attestation)  ·  最終読み取り \(time)  ·  \(latency) ms")
    }

    var readingDevice: String { text("Reading device…", "正在读取设备…", "デバイスを読み取り中…") }
    var reload: String { text("Read Again", "重新读取", "再読み取り") }

    // MARK: - Presentation
    var ethernet: String { text("Ethernet", "以太网", "Ethernet") }
    var turnOn: String { text("Turn On", "开启", "オンにする") }
    var turnOff: String { text("Turn Off", "关闭", "オフにする") }

    func channelState(_ channel: UInt16, _ state: String) -> String {
        text("Ch \(channel) \(state)",
             "\(channel) 路\(state)",
             "\(channel) 番 \(state)")
    }

    var on: String { text("On", "已开启", "オン") }
    var off: String { text("Off", "已关闭", "オフ") }
    var bridge: String { text("Bridge", "桥接中枢", "ブリッジ") }
    var connected: String { text("Connected", "已连接", "接続済み") }

    // MARK: - EndpointControls

    func confirmPower(turnOn: Bool, endpoint: UInt16) -> String {
        text("Turn \(turnOn ? "on" : "off") endpoint \(endpoint)?",
             "确认\(turnOn ? "开启" : "关闭")端点 \(endpoint)？",
             "エンドポイント \(endpoint) を\(powerState(turnOn))にしますか？")
    }

    var loadWarning: String {
        text("This changes the connected load immediately. Make sure it’s safe to proceed.",
             "将直接改变连接的负载，请确认现场安全。",
             "接続された負荷がすぐに切り替わります。周囲の安全を確認してください。")
    }

    var lightOffHelp: String { text("Turn on the light first", "请先开灯", "先に照明をオンにしてください") }

    var lightApplyHelp: String {
        text("Adjust the slider, then click Apply",
             "调整后点击应用",
             "スライダーを調整して「適用」をクリックします")
    }

    var openCover: String { text("Open Cover", "打开窗帘", "カーテンを開く") }
    var stop: String { text("Stop", "停止", "停止") }
    var closeCover: String { text("Close Cover", "关闭窗帘", "カーテンを閉じる") }
    var openPercent: String { text("Open", "开启比例", "開度") }
    var fanSpeed: String { text("Fan speed", "设定风速", "設定風速") }
    var heating: String { text("Heating", "制热", "暖房") }
    var cooling: String { text("Cooling", "制冷", "冷房") }
    var brightness: String { text("Brightness", "亮度", "明るさ") }
    var colorTemperature: String { text("Color temperature", "色温", "色温度") }
    var apply: String { text("Apply", "应用", "適用") }

    func applyValue(_ title: String) -> String {
        text("Apply \(title)",
             "应用\(title)",
             "\(title)を適用")
    }

    // MARK: - PairingSheet
    var pairDevice: String { text("Add a Matter Device", "添加 Matter 设备", "Matter デバイスを追加") }

    var pairInstructions: String {
        text("Share the connected device from its current controller to get a temporary pairing code. You can keep using the original platform.",
             "在原控制器中共享已联网的设备，生成临时配对码。原有平台可以继续使用。",
             "接続済みのデバイスを元のコントローラで共有し、一時ペアリングコードを発行します。元のプラットフォームも引き続き利用できます。")
    }

    var deviceName: String { text("Device name", "设备名称", "デバイス名") }
    var namePlaceholder: String { text("Optional local name", "本机备注，可留空", "この Mac での名前（省略可）") }
    var pairingCode: String { text("Pairing code", "配对码", "ペアリングコード") }
    var payloadPlaceholder: String { text("Manual code or MT: payload", "手动配对码或 MT: 内容", "手動コードまたは MT: で始まる文字列") }
    var pairingCodeLabel: String { text("Matter pairing code", "Matter 配对码", "Matter ペアリングコード") }
    var readQR: String { text("Read QR Code from Image…", "从二维码图片读取…", "画像から QR コードを読み取る…") }

    var pairReadOnly: String {
        text("Read-only. Block control and further sharing.",
             "只读设备，禁止控制和再次共享",
             "読み取り専用にして、操作と再共有を禁止する")
    }

    var writableHelp: String {
        text("You can control this device from the app. MCP defaults to Daily Control. Change this in Device Settings after pairing.",
             "桌面可控制，MCP 默认允许日常控制。配对后可在「设备设置」单独调整。",
             "アプリから操作できます。MCP の初期設定は「日常操作」です。ペアリング後に「デバイス設定」で変更できます。")
    }

    var allowTest: String {
        text("Allow an unverified test device this time only",
             "仅本次允许未通过认证的实验设备",
             "今回のみ未認証のテスト機器を許可する")
    }

    var testWarning: String {
        text("The device’s identity may be unverified. Only use this option for a test device you have verified and trust.",
             "设备身份可能未获验证。仅限自己确认过的可信测试样机。",
             "機器の身元を確認できない場合があります。自分で確認した信頼できるテスト機器に限って許可してください。")
    }

    var pairing: String { text("Pairing…", "正在配对…", "ペアリング中…") }
    var pair: String { text("Pair", "开始配对", "ペアリング") }

    var missingQR: String {
        text("No Matter QR code found.",
             "未识别到 Matter 二维码",
             "Matter の QR コードを読み取れませんでした。")
    }

    var retryPair: String {
        text(" If pairing fails or times out, check active fabrics and free slots on the original platform, then get a new code and retry.",
             " 如遇超时或配对失败，请先到原平台核对实时结构和剩余名额，再生成新码重试。",
             " タイムアウトや失敗時は、元のプラットフォームで現在のファブリックと空き枠を確認し、新しいコードで再試行してください。")
    }

    // MARK: - ActivityPanel
    var subscribed: String { text("Subscribed", "正在订阅", "購読中") }
    var paused: String { text("Paused", "已暂停", "一時停止中") }
    var showInitial: String { text("Show initial values", "显示初始值", "初期値を表示") }
    var stopWatch: String { text("Stop Subscription", "停止订阅", "購読を停止") }
    var startWatch: String { text("Start Subscription", "开始订阅", "購読を開始") }

    func recentActivityHelp(_ capacity: Int) -> String {
        text("The last \(number(capacity)) entries appear here. Start recording in Subscription Replay to keep older entries. Pausing this subscription ends desktop recording for this device.",
             "这里显示最近 \(number(capacity)) 条。要保留更早的记录，可在「订阅回放」中启动连续归档。暂停订阅会结束该设备的桌面归档。",
             "直近の \(number(capacity)) 件を表示します。古い記録も残すには「購読データの再生」で連続記録を開始してください。購読を一時停止すると、このデバイスの記録も終了します。")
    }

    func endpointTitle(_ id: UInt16, _ label: String) -> String {
        text("Endpoint \(id) · \(label)",
             "端点 \(id) · \(label)",
             "エンドポイント \(id) · \(label)")
    }

    var recentActivity: String { text("Recent Activity", "最新动态", "最新の履歴") }

    func entries(_ count: Int) -> String {
        text("\(number(count)) \(count == 1 ? "entry" : "entries")",
             "\(number(count)) 条",
             "\(number(count)) 件")
    }

    var waitingForChanges: String { text("Waiting for changes…", "等待设备上报变化…", "デバイスからの変更通知を待っています…") }

    var subscribeHint: String {
        text("Start a subscription to see changes.",
             "开始订阅后可查看设备变化。",
             "購読を開始するとデバイスの変化が表示されます。")
    }

    var connectionStatus: String { text("Connection status", "连接状态", "接続状態") }
    var offline: String { text("Offline", "离线", "オフライン") }
    var unknown: String { text("Unknown", "未知", "不明") }

    func eventNumber(_ id: UInt32) -> String {
        text("Event \(id)",
             "事件 \(id)",
             "イベント \(id)")
    }

    var initial: String { text("Initial", "初始", "初期値") }
    var unavailable: String { text("Unavailable", "不可用", "取得不可") }
    var time: String { text("Time", "时间", "時刻") }

    // MARK: - ControllerPanel
    var controllerVendors: String { text("Controller Vendors", "控制器归属", "コントローラの登録状況") }
    var checkControllers: String { text("Check Controllers", "核对控制器", "コントローラを確認") }
    var recheck: String { text("Check Again", "重新核对", "再確認") }

    var controllerHelp: String {
        text("Authorizations are grouped by vendor ID. One platform may use several slots. Entries named Test may belong to different platforms.",
             "按设备返回的厂商编号统计授权。一个平台可能占用多个名额，同名 Test 不一定属于同一个平台。",
             "ベンダー ID ごとの登録数です。1 つのプラットフォームが複数の枠を使うことがあります。「Test」と表示されても同じプラットフォームとは限りません。")
    }

    func slotsUsed(_ used: Int, _ capacity: Int, _ free: Int) -> String {
        text("\(used) / \(number(capacity)) used · \(free) free",
             "已用 \(used) / \(number(capacity))　剩余 \(free) 个名额",
             "\(used) / \(number(capacity)) 枠使用中　空き \(free) 枠")
    }

    var includesLocal: String { text("Includes this Mac", "含本机 1 项", "この Mac を含む") }

    func itemCount(_ count: Int) -> String {
        text("\(number(count)) \(count == 1 ? "entry" : "entries")",
             "\(number(count)) 项",
             "\(number(count)) 件")
    }

    var inconsistentSlots: String {
        text("The list differs from the last slot count. Refresh the device and check again.",
             "列表与上次读取的占用数不一致，请刷新设备后再核对。",
             "前回読み取った使用枠数と一覧が一致しません。デバイスを更新して再確認してください。")
    }

    // MARK: - ControllerOverview

    func verifiedCount(_ checked: Int, _ total: Int) -> String {
        text("\(checked) / \(number(total)) verified",
             "已核实 \(checked) / \(number(total))",
             "\(checked) / \(number(total)) 台を確認済み")
    }

    func fullCount(_ count: Int) -> String {
        text("\(number(count)) full",
             "\(number(count)) 台已满",
             "空きなし \(number(count)) 台")
    }

    func availableCount(_ count: Int) -> String {
        text("\(number(count)) with space",
             "\(number(count)) 台有空位",
             "空きあり \(number(count)) 台")
    }

    func pendingCount(_ count: Int) -> String {
        text("\(number(count)) unverified",
             "\(number(count)) 台未核实",
             "未確認 \(number(count)) 台")
    }

    var onlyFull: String { text("Full only", "仅看已满", "空きなしのみ") }
    var exportAll: String { text("Export Summary…", "导出全部摘要…", "全件の概要を書き出す…") }

    var controllerExportHelp: String {
        text("The export uses row numbers and omits device names, addresses and IDs.",
             "按序号导出，省略设备名称、地址和标识。",
             "通し番号で書き出し、名前、アドレス、識別子は含めません。")
    }

    var done: String { text("Done", "完成", "完了") }

    func notVerified(_ reason: String) -> String {
        text("Unverified · \(reason)",
             "未核实 · \(reason)",
             "未確認 · \(reason)")
    }

    var noControllerResult: String {
        text("Unverified · No result for this device",
             "未核实 · 未收到该设备的结果",
             "未確認 · このデバイスから応答がありません")
    }

    var checking: String { text("Checking…", "正在核对…", "確認中…") }
    var full: String { text("Full", "已满", "空きなし") }

    func freeCount(_ count: Int) -> String {
        text("\(number(count)) free",
             "剩 \(number(count))",
             "残り \(number(count)) 枠")
    }

    // MARK: - CapabilityPanel

    var capabilityPrompt: String {
        text("Cluster, attribute, command or cluster ID",
             "搜索集群、属性、命令或集群编号",
             "クラスタ、属性、コマンド、クラスタ ID で検索")
    }

    var endpoint: String { text("Endpoint", "端点", "エンドポイント") }
    var allEndpoints: String { text("All Endpoints", "全部端点", "すべてのエンドポイント") }
    var readingCapabilities: String { text("Reading device capabilities…", "正在读取设备能力…", "デバイスの機能を読み取り中…") }

    func capabilityCounts(_ clusters: Int, _ attributes: Int, _ commands: Int) -> String {
        text("\(clusters) cluster\(clusters == 1 ? "" : "s")  ·  \(attributes) attribute\(attributes == 1 ? "" : "s")  ·  \(commands) accepted command\(commands == 1 ? "" : "s")",
             "\(clusters) 个集群  ·  \(attributes) 个属性  ·  \(commands) 个接收命令",
             "クラスタ \(clusters) 個  ·  属性 \(attributes) 件  ·  受信コマンド \(commands) 件")
    }

    var capabilityHelp: String {
        text("The device reports this list. Some attributes may be read-only. No commands are sent here.",
             "清单来自设备上报。属性可能只读，此处不发送命令。",
             "デバイスが報告した一覧です。読み取り専用の属性もあります。この画面ではコマンドを送信しません。")
    }

    var noCapabilities: String { text("Couldn’t retrieve capabilities.", "未获取到能力清单", "機能一覧を取得できませんでした") }
    var noMatches: String { text("No matches", "没有找到匹配项", "該当する項目がありません") }

    func revision(_ value: UInt16) -> String {
        text("Revision \(value)",
             "版本 \(value)",
             "リビジョン \(value)")
    }

    var commands: String { text("Accepted Commands", "接收命令", "受信コマンド") }
    var attributes: String { text("Attributes", "属性", "属性") }
    var none: String { text("None", "无", "なし") }
    var missingList: String { text("The device didn’t return a list.", "设备未返回清单", "デバイスから一覧が返されませんでした") }
}
