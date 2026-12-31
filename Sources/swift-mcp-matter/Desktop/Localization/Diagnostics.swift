// Messages shared with the CLI arrive in their original language. Match only
// known diagnostics and leave native system and vendor messages untouched.
extension DeskLanguage {
    func diagnostic(_ message: String) -> String {
        if self == .simplifiedChinese { return message }
        switch message {
        case DeskLanguage.simplifiedChinese.duplicateGroup: return duplicateGroup

        // Attributes
        case "读取 Matter 属性":
            return text("Reading Matter attributes.", message, "Matter 属性を読み取っています。")

        // Capabilities
        case "未读到指定端点或集群的全局属性":
            return text("No global attributes were returned for this endpoint or cluster.", message,
                        "指定のエンドポイントまたはクラスタのグローバル属性を取得できませんでした。")

        // CommandPolicy
        case "命令不能使用通配标识":
            return text("Commands can’t use wildcard IDs.", message, "コマンドにはワイルドカード ID を使用できません。")
        case "网络、配对、凭据与访问管理操作需明确确认并传 confirm=true":
            return text("Network, pairing, credential and access management require explicit confirmation and confirm=true.", message,
                        "ネットワーク、ペアリング、認証情報、アクセス管理の操作には明示的な確認と confirm=true が必要です。")

        // ControlReadback

        // ControllerDirectory
        case "无法确认本机在结构列表中的位置。请刷新后重试":
            return text("This Mac’s fabric could not be identified. Refresh and try again.", message,
                        "この Mac のファブリックを特定できません。更新してもう一度お試しください。")
        case "控制器列表与设备报告的名额不一致或不完整，请重新核对":
            return text("The controller list is incomplete or differs from the reported slot count. Check again.", message,
                        "コントローラ一覧が不完全か、報告された登録枠数と一致しません。再確認してください。")
        case "无法读取此设备的控制器信息":
            return text("Couldn’t read controller information from this device.", message, "このデバイスのコントローラ情報を読み取れませんでした。")
        case "未返回本机结构位置":
            return text("No local fabric index was returned.", message, "この Mac のファブリックインデックスが返されませんでした。")
        case "核对本机控制器":
            return text("Checking this Mac’s controller.", message, "この Mac のコントローラを確認しています。")
        case "设备返回的结构列表不完整":
            return text("The device returned an incomplete fabric list.", message, "デバイスから返されたファブリック一覧が不完全です。")
        case "读取控制器厂商统计":
            return text("Reading controller counts by vendor.", message, "ベンダーごとのコントローラ数を取得しています。")

        // DeviceAccess
        case "设备处于只读模式，未发送命令。请在 Matter Desk 里修改权限。":
            return text("This device is read-only. No command was sent. Change permissions in Matter Desk.", message,
                        "読み取り専用のためコマンドを送信しませんでした。Matter Desk で権限を変更してください。")
        case "此设备的 MCP 权限不允许该操作，未发送命令。只能在 Matter Desk 本机设置中修改。":
            return text("MCP access for this device blocks this action. No command was sent. Change permissions locally in Matter Desk.", message,
                        "このデバイスの MCP 権限では許可されていないため、コマンドを送信しませんでした。権限は Matter Desk でのみ変更できます。")

        // DeviceWatch
        case "本次订阅已结束":
            return text("This subscription has ended.", message, "この購読は終了しました。")
        case "当前会话未监听此设备，请先调用 watch_device":
            return text("This session isn’t subscribed. Call watch_device first.", message,
                        "このセッションでは購読していません。先に watch_device を呼び出してください。")
        case "订阅已变更。请通过 watch_device 获取新 watch_id 并从头读取。":
            return text("The subscription changed. Use watch_device to get a new watch_id and read from the beginning.", message,
                        "購読が変更されました。watch_device で新しい watch_id を取得し、最初から読み取ってください。")

        // EndpointSelection

        // EnvironmentControls
        case "仅 position 需要提供 open_percent (0–100)":
            return text("Only position takes open_percent (0–100).", message, "open_percent（0～100）が必要なのは position のみです。")
        case "指定 heating 或 cooling，以及最多两位小数的摄氏温度":
            return text("Specify heating or cooling and a Celsius temperature with up to two decimal places.", message,
                        "heating または cooling と、小数点以下 2 桁までの摂氏温度を指定してください。")
        case "温控器不支持此设定或不在设备允许的温度范围":
            return text("This thermostat doesn’t support the setting or the temperature is outside its range.", message,
                        "温度設定が未対応か、デバイスの許容温度範囲外です。")
        case "无法满足设备要求的制冷与制热最小温差":
            return text("The heating and cooling setpoints are too close together.", message, "冷暖房の設定温度差がデバイスの最小値を下回っています。")
        case "此端点不支持窗帘":
            return text("This endpoint doesn’t support window coverings.", message, "このエンドポイントはカーテンをサポートしていません。")
        case "风速百分比必须为 0–100":
            return text("Fan speed must be between 0 and 100%.", message, "風速は 0～100% で指定してください。")
        case "等待属性写入回执":
            return text("Waiting for the attribute write acknowledgment.", message, "属性の書き込み応答を待っています。")
        case "属性缺少已知的读数单位":
            return text("Unknown unit for this attribute.", message, "この属性の単位が不明です。")

        // FabricStore
        case "无法打开控制器锁":
            return text("Couldn’t open the controller lock.", message, "コントローラのロックを開けません。")
        case "另一进程正在使用控制器，请先退出桌面应用或其他 MCP 客户端。":
            return text("Another process is using the controller. Quit the other desktop app or MCP client first.", message,
                        "別のプロセスがコントローラを使用しています。先に他のデスクトップアプリまたは MCP クライアントを終了してください。")
        case "存在控制器密钥但设备清单缺失。请从同一份本机备份恢复，已停止创建新 Fabric。":
            return text("Controller keys exist but the device list is missing. A new fabric was not created. Restore from the same local backup.", message,
                        "コントローラの鍵はありますが、デバイス一覧がありません。新規ファブリックの作成を停止しました。同じローカルバックアップから復元してください。")
        case "配对记录存在但控制器根密钥缺失，请从原备份恢复。":
            return text("Pairings exist but the controller root key is missing. Restore it from the original backup.", message,
                        "ペアリング記録に対応するルート鍵がありません。元のバックアップから復元してください。")
        case "已配对的设备缺少控制器存储目录，请从同一份备份恢复。":
            return text("The controller storage folder for paired devices is missing. Restore it from the same backup.", message,
                        "ペアリング済みデバイスの保存フォルダがありません。同じバックアップから復元してください。")
        case "节点号不在设备允许的范围":
            return text("Node ID is outside the supported range.", message, "ノード ID が許容範囲外です。")
        case "设备名称或房间名称过长":
            return text("Device or room name is too long.", message, "デバイス名または部屋名が長すぎます。")
        case "配对记录存在但控制器密钥缺失，请从原备份恢复。":
            return text("Pairings exist but the controller key is missing. Restore from the original backup.", message,
                        "ペアリング記録はありますがコントローラの鍵がありません。元のバックアップから復元してください。")
        case "无法生成随机密钥":
            return text("Couldn’t generate a random key.", message, "ランダム鍵を生成できませんでした。")

        // HomeAssistantSnapshot
        case "请选择不超过 16 MB 的 HA 设备诊断 JSON 文件":
            return text("Choose an HA device diagnostics JSON file no larger than 16 MB.", message,
                        "16 MB 以下の HA デバイス診断 JSON ファイルを選んでください。")
        case "未找到 HA Matter 设备的诊断属性。请从单个设备页下载诊断信息。":
            return text("No Matter device attributes found. Download diagnostics from a single device page in HA.", message,
                        "Matter の診断属性が見つかりません。HA で個別のデバイス画面から診断データをダウンロードしてください。")
        case "设备描述列表无效":
            return text("Invalid device descriptor list.", message, "デバイスの記述子一覧が無効です。")
        case "设备描述编号超出范围":
            return text("Device descriptor ID is out of range.", message, "デバイスの記述子 ID が範囲外です。")
        case "诊断文件包含过多端点":
            return text("The diagnostics file has too many endpoints.", message, "診断ファイルのエンドポイント数が多すぎます。")

        // Inspector
        case "端点信息不完整，无法安全自动选择。请刷新后重试或明确指定端点":
            return text("Endpoint information is incomplete. Refresh or specify an endpoint explicitly.", message,
                        "エンドポイント情報が不完全なため、自動選択できません。更新するか、エンドポイントを指定してください。")
        case "未读到根端点的服务列表，无法确认设备可达":
            return text("Couldn’t read the root endpoint’s server list. Reachability is unconfirmed.", message,
                        "ルートエンドポイントのサーバー一覧を取得できず、接続を確認できませんでした。")
        case "未完整读取根端点的 PartsList":
            return text("Couldn’t read the complete PartsList for the root endpoint.", message,
                        "ルートエンドポイントの PartsList をすべて取得できませんでした。")

        // MatterController
        case "请在本机桌面端修改设备设置":
            return text("Change device settings locally in Matter Desk.", message, "この Mac の Matter Desk でデバイス設定を変更してください。")
        case "设备正在执行操作，请稍后修改":
            return text("The device is busy. Wait before changing its settings.", message, "デバイスは処理中です。しばらく待ってから設定を変更してください。")
        case "无法开始扫描可配对 Matter 设备":
            return text("Couldn’t start discovery of pairable Matter devices.", message, "ペアリング可能な Matter デバイスの検索を開始できませんでした。")
        case "请等待当前配对完成":
            return text("Wait for the current pairing to finish.", message, "進行中のペアリングが完了するまでお待ちください。")
        case "设备名称不能超过 80 字":
            return text("Device names can have up to 80 characters.", message, "デバイス名は 80 文字以内にしてください。")
        case "请检查网络参数，Wi-Fi 和 Thread 首次配网信息不能同时提供":
            return text("Check the network settings. Provide either Wi-Fi or Thread credentials for initial setup.", message,
                        "ネットワーク設定を確認してください。初期設定では Wi-Fi と Thread の情報を同時に指定できません。")
        case "等待配对会话建立":
            return text("Waiting for a pairing session.", message, "ペアリングセッションの確立を待っています。")
        case "等待配对完成":
            return text("Waiting for pairing to finish.", message, "ペアリングの完了を待っています。")
        case "配对回调的节点与请求不一致，请检查原平台的已连接结构。":
            return text("The paired node differs from the requested one. Check the connected fabrics on the original platform.", message,
                        "ペアリング結果のノードが要求と一致しません。元のプラットフォームで接続済みのファブリックを確認してください。")
        case "标记本机 Fabric":
            return text("Labeling this Mac’s fabric.", message, "この Mac のファブリックにラベルを設定しています。")
        case "action 必须是 on、off 或 toggle":
            return text("The action must be on, off or toggle.", message, "action は on、off、toggle のいずれかを指定してください。")
        case "无法确认切换前状态，未发送命令":
            return text("Couldn’t confirm the initial state. No command was sent.", message,
                        "切り替え前の状態を確認できなかったため、コマンドを送信しませんでした。")
        case "亮度应为 0–254，过渡时间应为 0–65534":
            return text("Brightness must be 0–254 and transition time must be 0–65534.", message,
                        "明るさは 0～254、遷移時間は 0～65534 で指定してください。")
        case "色温应为 1–65534，不能同时指定色相或饱和度":
            return text("Set color temperature to 1–65534 without hue or saturation.", message,
                        "色温度は 1～65534 で指定し、色相や彩度は同時に指定しないでください。")
        case "色相和饱和度需同时提供，范围为 0–254":
            return text("Set hue and saturation together, each from 0 to 254.", message, "色相と彩度の両方を 0～254 で指定してください。")
        case "该端点不支持指定色温，未发送命令":
            return text("This endpoint doesn’t support that color temperature. No command was sent.", message,
                        "指定した色温度には対応していないため、コマンドを送信しませんでした。")
        case "该端点不支持色相和饱和度，未发送命令":
            return text("Hue and saturation are unsupported. No command was sent.", message, "色相と彩度に対応していないため、コマンドを送信しませんでした。")
        case "请提供有效的颜色参数":
            return text("Provide valid color settings.", message, "有効なカラー設定を指定してください。")
        case "未返回属性值":
            return text("No attribute value returned.", message, "属性値が返されませんでした。")
        case "等待命令结果，设备可能已执行":
            return text("Waiting for the command result. The device may already have acted.", message,
                        "コマンドの結果を待っています。デバイスがすでに動作した可能性があります。")
        case "配对窗口应为 180–900 秒":
            return text("Pairing window must be 180–900 seconds.", message, "ペアリング受付時間は 180～900 秒で指定してください。")
        case "打开配对窗口失败":
            return text("Couldn’t open the pairing window.", message, "ペアリングを開始できませんでした。")
        case "等待打开配对窗口":
            return text("Waiting for the pairing window to open.", message, "ペアリング受付の開始を待っています。")
        case "请先停止包含此设备的稳定性测试":
            return text("Stop the stability test that includes this device first.", message, "このデバイスを含む安定性テストを先に停止してください。")
        case "此设备正在执行其他操作，请稍后再试":
            return text("This device is busy. Try again later.", message, "デバイスは別の処理を実行中です。後でもう一度お試しください。")
        case "未返回 node ID":
            return text("No node ID returned.", message, "ノード ID が返されませんでした。")
        case "控制器报告配对失败":
            return text("The controller reported a pairing failure.", message, "コントローラがペアリングの失敗を報告しました。")
        case "设备认证未通过，已停止配对。请确认已同步 CSA 生产证书。仅可信的实验设备可在桌面端单次允许。":
            return text("Pairing stopped because device attestation failed. Check that CSA production certificates are up to date. Only trusted test devices may use the one-time exception in Matter Desk.", message,
                        "デバイス認証に失敗したためペアリングを停止しました。CSA の本番証明書が最新か確認してください。信頼できるテスト機器に限り、アプリで今回のみ許可できます。")
        case "等待控制回执，设备可能已执行":
            return text("Waiting for a control acknowledgment. The device may already have acted.", message,
                        "操作の応答を待っています。デバイスがすでに動作した可能性があります。")

        // MatterKeypair
        case "无法生成 P-256 密钥":
            return text("Couldn’t generate a P-256 key.", message, "P-256 鍵を生成できませんでした。")
        case "无法恢复根密钥":
            return text("Couldn’t restore the root key.", message, "ルート鍵を復元できませんでした。")
        case "无法导出根密钥":
            return text("Couldn’t export the root key.", message, "ルート鍵を書き出せませんでした。")

        // PendingResult
        case "操作已在等待中":
            return text("This operation is already waiting.", message, "すでに操作の完了を待っています。")

        // ProductionTrust
        case "生产设备认证证书损坏，请重新运行 Scripts/refresh-trust.py":
            return text("Production attestation certificates are damaged. Run Scripts/refresh-trust.py again.", message,
                        "本番用の認証証明書が破損しています。Scripts/refresh-trust.py を再実行してください。")

        // LocalBridge
        case "本机通信路径过长":
            return text("The local socket path is too long.", message, "ローカル通信のパスが長すぎます。")
        case "无法启动本机通信":
            return text("Couldn’t start local communication.", message, "ローカル通信を開始できませんでした。")
        case "本机通信位置已被占用":
            return text("The local socket path is in use.", message, "ローカル通信のパスは使用中です。")
        case "无法监听本机通信":
            return text("Couldn’t listen for local clients.", message, "ローカルクライアントの接続を待ち受けられませんでした。")
        case "无法连接本机控制器":
            return text("Couldn’t connect to the local controller.", message, "ローカルコントローラに接続できませんでした。")
        case "连接 Matter Desk 失败":
            return text("Couldn’t connect to Matter Desk.", message, "Matter Desk に接続できませんでした。")
        case "本机服务的用户不匹配":
            return text("The local service belongs to a different user.", message, "ローカルサービスのユーザーが一致しません。")
        case "请先启动 Matter Desk 桌面应用":
            return text("Start the Matter Desk app first.", message, "先に Matter Desk を起動してください。")

        // CapabilityProfile
        case "读取不完整，无法确认拓扑，未保存或比较。请刷新后重试":
            return text("The read was incomplete. Topology couldn’t be confirmed, so no profile was saved or compared. Refresh and retry.", message,
                        "読み取りが不完全で構成を確認できなかったため、保存や比較を行いませんでした。更新して再試行してください。")
        case "端点清单与能力读取结果不同。请重新读取，避免误报能力移除":
            return text("The endpoint list differs from the capability scan. Read again before concluding a capability was removed.", message,
                        "エンドポイント一覧と機能の読み取り結果が異なります。機能の削除と誤認しないよう再読み取りしてください。")
        case "清单版本不支持、路径重复或字段无效":
            return text("Unsupported profile version, duplicate paths or invalid fields.", message,
                        "機能一覧のバージョンが未対応、パスが重複、または項目が無効です。")
        case "基线索引无效":
            return text("Invalid baseline index.", message, "基準のインデックスが無効です。")
        case "基线数据不完整":
            return text("Incomplete baseline data.", message, "基準データが不完全です。")
        case "本机基线文件不可用。已停止写入以保留原始记录。":
            return text("The local baseline file is unavailable. Writes have stopped to preserve the original data.", message,
                        "この Mac の基準ファイルを利用できません。元の記録を保護するため書き込みを停止しました。")
        case "型号或集群信息不全，未保存基线":
            return text("Model or cluster information is incomplete. The baseline was not saved.", message,
                        "型番またはクラスタの情報が不完全なため、基準を保存しませんでした。")
        case "未打开基线目录":
            return text("Baseline folder is not open.", message, "基準のフォルダが開かれていません。")
        case "读取期间设备版本、端点发生变化或信息不全，请稍后重试":
            return text("The device version or endpoints changed during the read, or some data was incomplete. Try again later.", message,
                        "読み取り中にデバイスのバージョンやエンドポイントが変わったか、情報が不完全です。後で再試行してください。")

        // HAComparison
        case "厂商或产品编号不一致或缺失，不能比对。请核对所选设备":
            return text("Vendor or product IDs are missing or differ. Check the selected device before comparing.", message,
                        "ベンダー ID または製品 ID が不明か一致しないため比較できません。選択したデバイスを確認してください。")

        // HAReference
        case "HA 文件缺少厂商或产品编号，仍可离线查看，无法与本机对比":
            return text("The HA file lacks a vendor or product ID. You can view it offline, but can’t compare it with a local device.", message,
                        "HA ファイルにベンダー ID または製品 ID がありません。オフラインで閲覧できますが、ローカルデバイスとは比較できません。")
        case "HA 对照摘要字段无效，请重新导出":
            return text("The HA reference contains invalid fields. Export it again.", message, "HA 比較データに無効な項目があります。再度書き出してください。")
        case "超出 MCP 摘要大小上限，请在桌面端对比":
            return text("The summary exceeds the MCP size limit. Compare it in Matter Desk.", message,
                        "MCP の概要サイズの上限を超えています。Matter Desk で比較してください。")

        // PrivateLabFiles
        case "文件无效或超过大小限制":
            return text("File is invalid or exceeds the size limit.", message, "ファイルが無効か、サイズの上限を超えています。")
        case "文件过大":
            return text("File is too large.", message, "ファイルが大きすぎます。")
        case "验收记录目录无效":
            return text("Invalid test history folder.", message, "テスト履歴フォルダが無効です。")
        case "验收记录超出本机存储上限":
            return text("Test history exceeds the local storage limit.", message, "テスト履歴がローカル保存の上限を超えています。")

        // ProfileDiff
        case "厂商或产品编号不同或缺失，已取消对比":
            return text("Vendor or product IDs are missing or differ. Comparison canceled.", message,
                        "ベンダー ID または製品 ID が不明か一致しないため、比較を中止しました。")

        // Stability
        case "请选择 1–32 台不同设备、1–600 轮、5–3600 秒间隔，计划等待总时长不能超过 24 小时":
            return text("Choose 1–32 different devices, 1–600 rounds and a 5–3600 second interval. Total wait must be at most 24 hours.", message,
                        "異なるデバイスを 1～32 台、測定回数を 1～600 回、間隔を 5～3600 秒で指定してください。合計待ち時間の上限は 24 時間です。")

        // StabilityRunner
        case "本机稳定性记录不完整":
            return text("Local stability test history is incomplete.", message, "この Mac の安定性テスト履歴が不完全です。")
        case "无法读取已有稳定性记录。本次测试仅留在内存，不覆盖原文件。":
            return text("Couldn’t read existing stability history. This test will stay in memory and won’t overwrite the original file.", message,
                        "既存の安定性テスト履歴を読み取れません。元のファイルは上書きせず、今回はメモリ内にのみ保持します。")
        case "本轮未能保存到本机，请在退出前导出报告。":
            return text("Couldn’t save this round locally. Export the report before quitting.", message,
                        "今回の結果を保存できませんでした。アプリを終了する前にレポートを書き出してください。")
        case "已有稳定性测试在运行，请查看当前报告":
            return text("A stability test is already running. See the current report.", message,
                        "安定性テストはすでに進行中です。現在のレポートを確認してください。")
        case "清单包含未配对设备":
            return text("The list includes unpaired devices.", message, "一覧にペアリングされていないデバイスがあります。")
        case "只能停止本会话发起且编号一致的运行中测试。也可在 Matter Desk 中停止。":
            return text("Only the session that started the running test can stop it by ID. You can also stop it in Matter Desk.", message,
                        "このセッションで開始した実行中のテストのみ、同じ ID で停止できます。Matter Desk からも停止できます。")
        case "测试报告不可用":
            return text("Test report unavailable.", message, "テストレポートを利用できません。")
        case "没有对应的稳定性测试":
            return text("No matching stability test.", message, "該当する安定性テストがありません。")

        // HardwareDriver
        case "指定的灯具端点不存在":
            return text("The specified light endpoint doesn’t exist.", message, "指定の照明エンドポイントが存在しません。")
        case "未收到开关回读":
            return text("No power state was returned.", message, "電源状態を読み取れませんでした。")

        // LightVerification
        case "仅支持能读回开关状态的灯具端点，禁止在开关、插座或其他设备上运行":
            return text("Only light endpoints with readable power states are supported. Don’t run this test on switches, outlets or other devices.", message,
                        "電源状態を読み取れる照明のエンドポイントのみが対象です。スイッチ、コンセント、その他の機器では実行しないでください。")
        case "未获得灯具原始亮度，不能保证恢复":
            return text("Couldn’t read the original brightness. Restoration can’t be assured.", message,
                        "元の明るさを取得できず、復元を保証できません。")
        case "未获得原始色温，不能保证恢复":
            return text("Couldn’t read the original color temperature. Restoration can’t be assured.", message,
                        "元の色温度を取得できず、復元を保証できません。")
        case "原始亮度超出可恢复范围":
            return text("The original brightness is outside the restorable range.", message, "元の明るさが復元可能な範囲外です。")
        case "预检后灯具状态发生变化，未执行测试":
            return text("The light changed after the initial check. The test was not run.", message,
                        "事前確認後に照明の状態が変わったため、テストを実行しませんでした。")

        // Report
        case "samples 范围为 1–10":
            return text("Choose 1–10 samples.", message, "測定回数は 1～10 回で指定してください。")

        // ActivityReport
        case "没有可汇总的记录":
            return text("No entries to summarize.", message, "集計できる記録がありません。")
        case "归档时间范围无效":
            return text("Invalid archive time range.", message, "アーカイブの時間範囲が無効です。")
        case "活动报告含意外文本":
            return text("The activity report contains unexpected text.", message, "履歴レポートに想定外の文字列があります。")

        // ArchiveGroup
        case "请选择 1–16 台不重复的设备、0–259200 秒及每卷 512、4096、16384 或 65536 条":
            return text("Choose 1–16 distinct devices, 0–259200 seconds and 512, 4096, 16384 or 65536 entries per part.", message,
                        "異なるデバイスを 1～16 台、記録時間を 0～259200 秒、1 ファイルあたりの件数を 512、4096、16384、65536 のいずれかで指定してください。")
        case "请选择本机目录":
            return text("Choose a local folder.", message, "この Mac のフォルダを選択してください。")
        case "需要新的归档目录，请确认名称未使用且上层目录可写":
            return text("Choose a new folder name and make sure the parent folder is writable.", message,
                        "新しいフォルダ名を選び、親フォルダが書き込み可能か確認してください。")
        case "归档目录无效，不能使用符号链接":
            return text("Invalid archive folder. Symbolic links aren’t supported.", message, "アーカイブフォルダが無効です。シンボリックリンクは使用できません。")
        case "请选择含 session.json 的多设备归档目录":
            return text("Choose a multi-device archive folder containing session.json.", message,
                        "session.json を含む複数デバイスのアーカイブフォルダを選択してください。")
        case "设备不在本次归档中":
            return text("The device is not part of this recording.", message, "この記録に対象デバイスは含まれていません。")
        case "请选择多设备归档中的 device-序号 子目录":
            return text("Choose a numbered device- subfolder in a multi-device archive.", message,
                        "複数デバイスのアーカイブにある device-番号 のサブフォルダを選んでください。")
        case "没有已写入的分卷，或分卷数量超出上限":
            return text("No parts have been saved or there are too many parts.", message, "保存された分割ファイルがないか、ファイル数が上限を超えています。")
        case "缺少下一卷。若正在换卷，请稍后重新读取":
            return text("The next part is missing. If the file is rotating, try reading again shortly.", message,
                        "次のファイルがありません。切り替え中の場合は少し待ってから再読み取りしてください。")

        // ArchiveJoin
        case "请选择同一次订阅的 2–8 份独立归档":
            return text("Choose 2–8 standalone archives from the same subscription.", message, "同じ購読の単独アーカイブを 2～8 個選んでください。")
        case "重复选择了同一份归档，请移除重复的文件或副本":
            return text("The same archive was selected twice. Remove duplicate files or copies.", message,
                        "同じアーカイブが重複しています。重複ファイルやコピーを除いてください。")
        case "请选择已正常封存的归档或整台设备的归档目录。不能单独拼接分卷、未封存、缺口或中断的文件":
            return text("Select finalized archives or a complete device folder. Individual parts, unfinished files and recordings with gaps or interruptions can’t be merged.", message,
                        "記録が完了したアーカイブまたはデバイスのフォルダ全体を選択してください。分割ファイル単体や、未完了、欠落、中断のある記録は結合できません。")
        case "订阅起点不同，不能跨重启或跨订阅合并":
            return text("Subscription start times differ. Files can’t be merged across restarts or subscriptions.", message,
                        "購読の開始時刻が異なります。再起動や異なる購読をまたいで結合できません。")
        case "所选文件合计超过 524288 条，请分批核对":
            return text("More than 524,288 entries selected. Check the files in smaller groups.", message,
                        "選択した記録が合計 524,288 件を超えています。分けて確認してください。")
        case "没有可合并的归档":
            return text("No archives available to merge.", message, "結合可能なアーカイブがありません。")
        case "序号相邻但没有重叠记录，无法核对来源":
            return text("The sequences are adjacent but don’t overlap, so their source can’t be verified.", message,
                        "連番が隣接していますが重複がないため、記録元を確認できません。")
        case "重叠部分至少需要两个不同接收时刻的值变化，初值和连接状态不足以核对来源":
            return text("The overlap must include value changes at two or more different receipt times. Initial values and connection states alone can’t verify the source.", message,
                        "重複部分には受信時刻の異なる値の変化が 2 件以上必要です。初期値や接続状態だけでは記録元を確認できません。")
        case "合并后超过 262144 条，请减少输入文件":
            return text("The merged archive would exceed 262,144 entries. Select fewer files.", message,
                        "結合後の記録が 262,144 件を超えます。ファイル数を減らしてください。")
        case "请选择新的 .matterlog 文件":
            return text("Choose a new .matterlog file.", message, "新しい .matterlog ファイルを指定してください。")
        case "合并后的归档超出文件容量限制":
            return text("The merged archive exceeds the file size limit.", message, "結合したアーカイブがファイル容量の上限を超えています。")

        // ArchiveRecorder
        case "无法打开设备归档目录":
            return text("Couldn’t open the device archive folder.", message, "デバイスのアーカイブフォルダを開けません。")
        case "归档批次过大":
            return text("Archive batch is too large.", message, "記録するバッチが大きすぎます。")
        case "归档容量不足":
            return text("Not enough archive capacity.", message, "アーカイブの容量が足りません。")
        case "请选择新的归档文件名，不会覆盖已有文件":
            return text("Choose a new archive name. Existing files won’t be overwritten.", message,
                        "新しいアーカイブ名を指定してください。既存ファイルは上書きしません。")
        case "无法创建归档":
            return text("Couldn’t create the archive.", message, "アーカイブを作成できませんでした。")
        case "归档写入中断，请检查剩余空间和权限":
            return text("Recording was interrupted. Check free space and permissions.", message,
                        "書き込みが中断されました。空き容量とアクセス権を確認してください。")
        case "缺少有效的订阅记录或时间":
            return text("Valid subscription entries or timestamps are missing.", message, "有効な購読記録または時刻がありません。")
        case "归档未能保存到磁盘，请检查剩余空间":
            return text("Couldn’t save the archive to disk. Check free space.", message, "アーカイブを保存できませんでした。ディスクの空き容量を確認してください。")
        case "没有可保存的记录，请确认订阅后重试":
            return text("No entries to save. Check the subscription and try again.", message, "保存できる記録がありません。購読状態を確認して再試行してください。")
        case "订阅返回的分页信息不一致，已停止写入":
            return text("Inconsistent subscription pagination. Recording stopped.", message, "購読データのページ情報に矛盾があるため、書き込みを停止しました。")

        // GroupReport
        case "没有时间连续的有效记录，无法绘制多设备活动":
            return text("No valid, continuous timeline is available for a multi-device chart.", message,
                        "時刻が連続する有効な記録がないため、複数デバイスのグラフを表示できません。")
        case "归档已变更，请重新核对目录":
            return text("The archive changed. Verify the folder again.", message, "アーカイブが変更されました。フォルダを再確認してください。")

        // GroupSummary
        case "无法读取设备目录，请检查文件与权限":
            return text("Couldn’t read the device folder. Check files and permissions.", message,
                        "デバイスのフォルダを読み込めません。ファイルとアクセス権を確認してください。")
        case "归档缺失计数超过上限":
            return text("The missing entry count exceeds the limit.", message, "欠落した記録の件数が上限を超えています。")

        // HAHistoryFile
        case "无法读取 CSV。请选择不超过 8 MiB 的 HA 历史文件。":
            return text("Couldn’t read the CSV. Choose an HA history file no larger than 8 MiB.", message,
                        "CSV を読み込めません。8 MiB 以下の HA 履歴ファイルを選んでください。")
        case "HA 历史文件需使用 UTF-8 编码":
            return text("The HA history file must use UTF-8.", message, "HA 履歴ファイルには UTF-8 を使用してください。")
        case "需要 HA 历史 CSV，表头为 entity_id、state、last_changed":
            return text("Choose an HA history CSV with the headers entity_id, state and last_changed.", message,
                        "見出しが entity_id、state、last_changed の HA 履歴 CSV を選んでください。")
        case "请选择不超过 128 个 HA 实体":
            return text("Choose no more than 128 HA entities.", message, "HA エンティティは 128 個以内で選んでください。")
        case "这份历史文件没有数据行":
            return text("This history file has no data rows.", message, "この履歴ファイルにデータ行がありません。")
        case "请指定文件中的一个 HA 实体":
            return text("Select an HA entity in this file.", message, "このファイルの HA エンティティを選んでください。")
        case "一个实体不能混合二值状态和数字":
            return text("An entity can’t mix binary states and numbers.", message, "同じエンティティで二値状態と数値を混在させることはできません。")
        case "只支持数值或 on/off 状态。请核对实体和单位。":
            return text("Only numbers and on/off states are supported. Check the entity and units.", message,
                        "数値または on/off 状態のみ対応しています。エンティティと単位を確認してください。")
        case "同一毫秒内有相互矛盾的 HA 状态，无法确定先后顺序":
            return text("Conflicting HA states in the same millisecond can’t be ordered.", message,
                        "同じミリ秒内に矛盾する HA の状態があり、順序を判断できません。")
        case "所选实体没有有效读数":
            return text("No valid readings for this entity.", message, "選択したエンティティに有効な測定値がありません。")
        case "HA 历史数据不完整、时间无序或数值无效":
            return text("HA history is incomplete, out of order or has invalid values.", message, "HA 履歴が不完全、時刻が順不同、または値が無効です。")
        case "超出 MCP 历史数据上限，请缩短 HA 时间范围，或使用桌面端对照":
            return text("The history exceeds the MCP limit. Shorten the HA time range or compare in Matter Desk.", message,
                        "履歴が MCP の上限を超えています。HA の期間を短くするか、Matter Desk で比較してください。")

        // HistoryComparison
        case "允许的时间差范围为 1–30000 毫秒":
            return text("The match window must be between 1 and 30,000 ms.", message, "照合範囲は 1～30,000 ミリ秒で指定してください。")
        case "回放中没有该端点和测量项，请检查选择":
            return text("The selected endpoint and measurement aren’t in this replay.", message, "選択したエンドポイントと測定項目は再生データにありません。")
        case "二值状态与数字不能互比。请确认 HA 实体和测量单位。":
            return text("Binary states can’t be compared with numbers. Check the HA entity and units.", message,
                        "二値状態と数値は比較できません。HA エンティティと単位を確認してください。")
        case "两份记录没有共同时间段，请检查时区和 HA 导出范围":
            return text("The recordings don’t overlap. Check the time zone and HA export range.", message,
                        "共通期間がありません。タイムゾーンと HA の書き出し範囲を確認してください。")

        // HistoryInput
        case "回放中本机时间发生倒退，无法可靠对照":
            return text("Time moved backward in the replay. A reliable comparison isn’t possible.", message,
                        "再生データの時刻が逆行しているため正確に比較できません。")
        case "归档中本机时间发生倒退，无法可靠对照":
            return text("Time moved backward in the archive. A reliable comparison isn’t possible.", message,
                        "アーカイブ内の時刻が逆行しているため正確に比較できません。")

        // HistoryReport
        case "请选择 1–6 对不重复的测量项和 HA 实体":
            return text("Choose 1–6 distinct pairs of measurements and HA entities.", message,
                        "測定項目と HA エンティティの組を重複なしで 1～6 組選択してください。")
        case "缺少对照窗口":
            return text("No match window specified.", message, "照合範囲が指定されていません。")
        case "导出内容无效":
            return text("Invalid export data.", message, "書き出しデータが無効です。")
        case "需要新的可写文件名，不会覆盖已有报告":
            return text("Choose a new writable filename. Existing reports won’t be overwritten.", message,
                        "書き込み可能な新しいファイル名を指定してください。既存レポートは上書きしません。")
        case "写入未完成，请检查磁盘空间与文件权限":
            return text("Write incomplete. Check free space and file permissions.", message,
                        "書き込みが完了しませんでした。空き容量とファイルのアクセス権を確認してください。")

        // WatchArchive
        case "归档格式、序号或来源不连续，无法合并读取":
            return text("Archive formats, sequence numbers or sources are inconsistent. Can’t load them together.", message,
                        "記録形式、連番、または記録元が一致せず、まとめて読み込めません。")
        case "归档文件无效，请选择不超过 64 MiB 的 Matter Desk 归档":
            return text("Invalid archive. Choose a Matter Desk archive no larger than 64 MiB.", message,
                        "アーカイブが無効です。64 MiB 以下の Matter Desk アーカイブを選んでください。")
        case "请指定归档中存在的起始序号和 1–16384 条记录":
            return text("Choose an existing start number and 1–16,384 entries.", message, "記録内の開始番号と 1～16,384 件の範囲を指定してください。")

        // WatchJournal
        case "回放游标不在本次订阅范围内，请核对 watch_id、after、through 与 limit":
            return text("The replay cursor is outside this subscription. Check watch_id, after, through and limit.", message,
                        "再生カーソルが購読の範囲外です。watch_id、after、through、limit を確認してください。")

        // WatchTrace
        case "回放版本、序号或测量值无效。请导出同一次订阅的完整保留段。":
            return text("Invalid replay version, sequence or value. Export the entire retained segment from one subscription.", message,
                        "再生データのバージョン、連番、または測定値が無効です。同じ購読の保持範囲全体を書き出してください。")
        case "归档片段超出原始序号范围":
            return text("The archive segment is outside the original sequence range.", message, "指定した区間が元の記録の連番範囲外です。")
        case "无法读取回放。请选择不超过 8 MiB 的 Matter Desk 回放 JSON 文件。":
            return text("Couldn’t load replay. Choose a Matter Desk replay JSON file no larger than 8 MiB.", message,
                        "再生データを読み込めません。8 MiB 以下の Matter Desk 再生用 JSON ファイルを選んでください。")
        default: return diagnosticDetails(message)
        }
    }
}
