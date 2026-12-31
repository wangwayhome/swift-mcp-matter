import Foundation

/// Delay rendering until the view asks for the message. The same failed read
/// can stay on screen across language changes without retrying an operation.
struct DeskMessage: Error, Sendable {
    let render: @Sendable (DeskLanguage) -> String

    init(_ render: @escaping @Sendable (DeskLanguage) -> String) {
        self.render = render
    }

    init(_ error: Error) {
        if let message = error as? Self {
            self = message
        } else if let matter = error as? MatterError {
            self.init { $0.matterError(matter) }
        } else {
            let description = error.localizedDescription
            self.init { _ in description }
        }
    }
}

extension DeskLanguage {
    func matterError(_ error: MatterError) -> String {
        switch error {
        case .notStarted: return text("The Matter controller hasn’t started.", "Matter 控制器尚未启动。", "Matter コントローラが起動していません。")
        case .invalidPayload: return text("Invalid pairing code or QR code.", "无效的配对码或二维码内容", "ペアリングコードまたは QR コードが無効です。")
        case .deviceNotFound(let id):
            return text("No paired device with node ID \(id).", "未找到 node_id=\(id) 的已配对设备。", "ノード ID \(id) のペアリング済みデバイスが見つかりません。")
        case .doorLockRequiresConfirm:
            return text("Door lock actions require confirm=true.", "门锁操作需要 confirm=true。", "ドアロックの操作には confirm=true が必要です。")
        case .commissioningFailed(let cause):
            return text("Pairing failed. ", "配对失败：", "ペアリング失敗。") + diagnostic(cause)
        case .timeout(let cause):
            return text("Operation timed out. ", "操作超时：", "タイムアウトしました。") + diagnostic(cause)
        case .security(let cause):
            return text("Key or certificate error. ", "密钥或证书错误：", "鍵または証明書のエラー。") + diagnostic(cause)
        case .storage(let cause):
            return text("Local storage error. ", "本地存储错误：", "ローカルストレージのエラー。") + diagnostic(cause)
        case .invalidArgument(let cause), .underlying(let cause), .clusterUnavailable(let cause):
            return diagnostic(cause)
        }
    }
}

extension DeskLanguage {
    // Some shared results contain a flattened diagnostic rather than an Error.
    // Match the entire known pattern. Do not replace characters in arbitrary
    // paths, product names, firmware versions or other user-provided strings.
    func diagnosticDetails(_ message: String) -> String {
        if let (_, id, detail) = message.wholeMatch(of: #/端点 ([0-9]+) (.+)/#)?.output {
            let name = text("Endpoint \(id)", "端点 \(id)", "エンドポイント \(id)")
            switch detail {
            case "的描述信息不完整": return text("\(name) has an incomplete descriptor.", message, "\(name) の記述情報が不完全です。")
            case "不支持开关": return text("\(name) doesn’t support power control.", message, "\(name) は電源操作に対応していません。")
            case "不支持调光": return text("\(name) doesn’t support dimming.", message, "\(name) は調光に対応していません。")
            case "不支持调色温": return text("\(name) doesn’t support color temperature.", message, "\(name) は色温度の変更に対応していません。")
            default:
                if let match = detail.wholeMatch(of: #/未报告 (0x[0-9A-F]+)，未发送命令/#) {
                    return text("\(name) didn’t report \(match.1). No command sent.", message,
                                "\(name) は \(match.1) を報告していないため、コマンドを送信しませんでした。")
                }
            }
        }
        if let m = message.wholeMatch(of: #/设备未报告 (0x[0-9A-F]+)，未发送命令/#) {
            return text("The device didn’t report \(m.1). No command sent.", message,
                        "デバイスが \(m.1) を報告していないため、コマンドを送信しませんでした。")
        }
        if let m = message.wholeMatch(of: #/多个端点支持 (0x[0-9A-F]+) (\[[0-9, ]+\])，请明确指定 endpoint。未发送命令/#) {
            return text("Several endpoints support \(m.1) \(m.2). Specify the endpoint. No command sent.", message,
                        "\(m.1) に対応するエンドポイントが複数あります \(m.2)。対象を指定してください。コマンドは送信されていません。")
        }
        if let m = message.wholeMatch(of: #/未找到 node_id=([0-9]+) 的已配对设备。/#), let id = UInt64(m.1) {
            return matterError(.deviceNotFound(id))
        }
        if let m = message.wholeMatch(of: #/([a-zA-Z0-9._-]+) 长度不正确/#) {
            return text("Invalid length for \(m.1).", message, "\(m.1) の長さが無効です。")
        }
        if let m = message.wholeMatch(of: #/每台设备最多保存 ([0-9]+) 份基线，请在桌面端导出并移除不再需要的基线。/#) {
            return text("Keep up to \(m.1) baselines per device. Export and remove older baselines in Matter Desk.", message,
                        "保存できる基準は 1 台につき \(m.1) 件までです。不要な基準を書き出して削除してください。")
        }
        if let m = message.wholeMatch(of: #/归档时长应在 0–([0-9]+) 秒之间/#) {
            return text("Recording duration must be 0–\(m.1) seconds.", message, "記録時間は 0～\(m.1) 秒で指定してください。")
        }
        if let m = message.wholeMatch(of: #/分卷名称不连续，缺少或误放了第 ([0-9]+) 卷/#) {
            return text("Part \(m.1) is missing or misplaced.", message, "分割ファイル \(m.1) がないか、保存場所が違います。")
        }
        if let m = message.wholeMatch(of: #/第 ([0-9]+) 卷来源或结束标记不一致，已停止合并/#) {
            return text("Part \(m.1) has a different source or end marker. Merge stopped.", message,
                        "分割ファイル \(m.1) の記録元または終了マーカーが一致しないため、結合を停止しました。")
        }
        if let m = message.wholeMatch(of: #/缺少 #([0-9]+)–#([0-9]+)，无法生成连续归档/#) {
            return text("Entries #\(m.1)–#\(m.2) are missing. Can’t create a continuous archive.", message,
                        "#\(m.1)～#\(m.2) が欠落しているため、連続した記録を作成できません。")
        }
        if let m = message.wholeMatch(of: #/第 #([0-9]+) 条的时间或内容不一致，无法合并/#) {
            return text("Entry #\(m.1) has a different timestamp or value. Can’t merge.", message,
                        "#\(m.1) の時刻または内容が一致しないため、結合できません。")
        }
        if let m = message.wholeMatch(of: #/HA 历史第 ([0-9]+) 行无效或超出 10 万行。时间需带时区。/#) {
            return text("HA history row \(m.1) is invalid or exceeds 100,000 rows. Include a time zone with each timestamp.", message,
                        "HA 履歴の \(m.1) 行目が無効か、10 万行を超えています。時刻にはタイムゾーンが必要です。")
        }
        for (prefix, label) in [
            ("读取状态不完整，", text("Incomplete read. ", "读取状态不完整，", "状態の取得が不完全です。")),
            ("本地存储错误：", text("Local storage error. ", "本地存储错误：", "ローカルストレージのエラー。")),
            ("密钥或证书错误：", text("Key or certificate error. ", "密钥或证书错误：", "鍵または証明書のエラー。")),
            ("配对失败：", text("Pairing failed. ", "配对失败：", "ペアリング失敗。")),
            ("操作超时：", text("Operation timed out. ", "操作超时：", "タイムアウトしました。"))
        ] where message.hasPrefix(prefix) {
            return label + diagnostic(String(message.dropFirst(prefix.count)))
        }
        return message
    }
}
