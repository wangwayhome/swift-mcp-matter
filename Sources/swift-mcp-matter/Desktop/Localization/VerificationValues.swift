import Foundation

extension DeskLanguage {
    func checkResult(_ step: CheckStep) -> String {
        // The serialized report stores every boolean as 开/关, including occupancy.
        if step.actual == "开" || step.actual == "关",
           let match = step.name.wholeMatch(of: #/端点 [0-9]+ · (.+)/#),
           let spec = MeasurementSpec.all.first(where: { $0.label == match.1 }) {
            return state(step.actual == "开", key: spec.key)
        }
        return checkText(step.actual)
    }

    /// Verification reports are also consumed by MCP. Their serialized values
    /// stay stable while the desktop presents the known step names and readings.
    func checkText(_ value: String) -> String {
        if self == .simplifiedChinese { return value }
        switch value {
        case "状态冲突": return text("Unexpected state", value, "状態の不一致")
        case "初始状态": return text("Initial state", value, "初期状態")
        case "回读一致": return text("Matching readback", value, "読み取り値が一致")
        case "中止": return text("Aborted", value, "中止")
        case "执行完毕": return text("Completed", value, "完了")
        case "任务取消，转入恢复": return text("Canceled. Attempting to restore.", value, "キャンセルされたため復元を試みます。")
        case "操作前复核": return text("Pre-command check", value, "操作前の再確認")
        case "最终回读": return text("Final readback", value, "最終読み取り")
        case "可达，端点完整且一致": return text("Reachable with complete, consistent endpoints", value, "接続可能でエンドポイントが完全かつ一致")
        case "设备可达": return text("Device reachable", value, "デバイスに接続可能")
        case "能力清单": return capabilities
        case "读取全局属性": return text("Read global attributes", value, "グローバル属性の読み取り")
        case "有效属性值": return text("Valid attribute value", value, "有効な属性値")
        case "未返回": return text("No value returned", value, "応答値なし")
        case "开灯": return turnOn
        case "关灯": return turnOff
        case "亮度": return brightness
        case "色温": return colorTemperature
        case "开": return powerState(true)
        case "关": return powerState(false)
        case "端点、设备类型或集群发生变化":
            return text("Endpoints, device types or clusters changed", value, "エンドポイント、デバイス種別、またはクラスタが変更されました")
        default: break
        }
        if let m = value.wholeMatch(of: #/读取 #([0-9]+)/#) {
            return text("Read #\(m.1)", value, "読み取り #\(m.1)")
        }
        if let m = value.wholeMatch(of: #/端点 ([0-9]+) · (.+)/#), let id = UInt16(m.1),
           let spec = MeasurementSpec.all.first(where: { $0.label == m.2 }) {
            return endpointTitle(id, measurementLabel(spec))
        }
        if let m = value.wholeMatch(of: #/([0-9]+) 个集群(?:，([0-9]+) 条属性)?/#), let count = Int(m.1) {
            guard let n = m.2 else { return clusters(count) }
            return clusters(count) + text(", \(n) attribute\(n == "1" ? "" : "s")", "，\(n) 条属性", "、属性 \(n) 件")
        }
        if let m = value.wholeMatch(of: #/([0-9]+) 个端点(?:，(.+))?/#) {
            let summary = text("\(m.1) endpoint\(m.1 == "1" ? "" : "s")", value, "エンドポイント \(m.1) 個")
            guard let notes = m.2 else { return summary }
            // An incomplete read includes a comma and a nested diagnostic.
            // Split only at the start of the next inspector warning.
            let warnings = notes.split(separator: #/，(?=端点 |端点、|读取状态不完整，)/#)
            return ([summary] + warnings.map { checkText(String($0)) }).joined(separator: " · ")
        }
        if value.hasPrefix("恢复 · ") {
            return text("Restore · ", "恢复 · ", "復元 · ") + checkText(String(value.dropFirst("恢复 · ".count)))
        }
        if let m = value.wholeMatch(of: #/(开|关)(?: · 亮度 ([0-9]+))?(?: · ([0-9]+) mired)?(。检测到预期以外的变化，已停止写入，请现场核对。)?/#) {
            var state = [powerState(m.1 == "开")]
            if let level = m.2 { state.append("\(brightness) \(level)") }
            if let temperature = m.3 { state.append("\(temperature) mired") }
            let warning = m.4 == nil ? "" : text(". Unexpected change detected. Writes stopped. Check the device now.", value,
                                                  "。予期しない変化を検出し、書き込みを停止しました。実機を確認してください。")
            return state.joined(separator: " · ") + warning
        }
        return diagnostic(value)
    }
}
