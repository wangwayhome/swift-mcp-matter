import Foundation

extension DeskLanguage {
    func testResult(_ report: StabilityReport) -> String {
        switch report.state {
        case .running: return sampling
        case .completed:
            return report.passed ? text("All tests passed", report.resultText, "すべて合格")
                                 : text("Issues found", report.resultText, "異常あり")
        case .cancelled: return text("Stopped", report.resultText, "停止済み")
        case .interrupted: return text("Interrupted", report.resultText, "中断")
        }
    }

    func outcome(_ result: StabilitySample.Outcome) -> String {
        switch result {
        case .ok: return text("OK", result.text, "正常")
        case .incomplete: return text("Incomplete data", result.text, "データ不足")
        case .topologyChanged: return text("Endpoint or cluster changed", result.text, "エンドポイントまたはクラスタが変更されました")
        case .timeout: return text("Timed out", result.text, "タイムアウト")
        case .readFailed: return text("Read failed", result.text, "読み取り失敗")
        }
    }

    var haComparisonNote: String {
        text("HA diagnostics are cached and may predate the download. A matching model doesn’t identify the device. Differences alone can’t establish a fault or sync delay.",
             HAComparison.note,
             "HA の診断はキャッシュ情報で、ダウンロード時より古い場合があります。同じ型番でも同一の実機とは限りません。差異だけでは異常や同期の遅延を判断できません。")
    }

    var haCacheNote: String {
        text("This is a cached HA export. Check current capacity in Manage fabrics in HA before pairing.",
             HomeAssistantSnapshot.note,
             "HA から書き出したキャッシュです。ペアリング前に HA の「ファブリックの管理」で実際の空き枠を確認してください。")
    }

    func haSummary(_ report: HAComparison) -> String {
        text("\(report.same) matched · \(report.different) different · \(report.unknown) unconfirmed",
             report.summary,
             "一致 \(report.same) 件 · キャッシュ差異 \(report.different) 件 · 未確認 \(report.unknown) 件")
    }

    func haState(_ state: HAComparison.Row.State) -> String {
        switch state {
        case .same: return text("Match", state.title, "一致")
        case .different: return text("Cache differs", state.title, "差異あり")
        case .unknown: return text("Unconfirmed", state.title, "未確認")
        }
    }

    func haField(_ row: HAComparison.Row) -> String {
        switch row.key {
        case "firmware": return text("Firmware", row.label, "ファームウェア")
        case "device_types": return text("Device types", row.label, "デバイスの種類")
        case "clusters": return text("Server clusters", row.label, "サーバークラスタ")
        default:
            return MeasurementSpec.all.first { $0.key == row.key }.map(measurementLabel) ?? row.key
        }
    }

    func haValue(_ value: String?, key: String) -> String {
        guard let value else { return "—" }
        switch key {
        case "on", "state", "bridged_reachable", "occupied":
            switch value {
            case "开", "可达", "有人": return state(true, key: key)
            case "关", "不可达", "无人": return state(false, key: key)
            default: return value
            }
        case "clusters":
            let parts = value.components(separatedBy: "，仅此侧 ")
            guard let count = listCount(parts[0]) else { return value }
            let extra = parts.count == 2 ? text(", only here ", "，仅此侧 ", "、この側のみ ") + parts[1] : ""
            return itemCount(count) + extra
        default: return value
        }
    }

    func profileSummary(_ comparison: ProfileDiff) -> String {
        if comparison.changes.isEmpty { return text("Profiles match", comparison.summary, "機能一覧は一致しています") }
        let count = comparison.differences
        return text("\(count) difference\(count == 1 ? "" : "s") · \(comparison.unknown) unconfirmed",
                    comparison.summary, "差異 \(count) 件 · 未確認 \(comparison.unknown) 件")
    }

    func changeName(_ kind: ProfileChange.Kind) -> String {
        switch kind {
        case .added: return text("Added", kind.text, "追加")
        case .removed: return text("Removed", kind.text, "削除")
        case .changed: return text("Changed", kind.text, "変更")
        case .unknown: return text("Unconfirmed", kind.text, "未確認")
        }
    }

    // Only localize the controlled vocabulary of comparison rows. Firmware
    // versions and vendor-supplied values must never be translated.
    func profileField(_ field: String) -> String {
        let pair = field.split(separator: " ", maxSplits: 1)
        let name: String
        switch pair.first {
        case "设备": return device
        case "端点": return endpoint
        case "固件": return text("Firmware", field, "ファームウェア")
        case "集群": return text("Cluster", field, "クラスタ")
        case "集群版本": return text("Cluster revision", field, "クラスタリビジョン")
        case "功能位": return text("Feature map", field, "機能ビット")
        case "设备类型清单": return text("Device type list", field, "デバイス種別一覧")
        case "属性清单": return text("Attribute list", field, "属性一覧")
        case "命令清单": return text("Command list", field, "コマンド一覧")
        case "设备类型": name = text("Device type", "设备类型", "デバイス種別")
        case "属性": name = text("Attribute", "属性", "属性")
        case "命令": name = text("Command", "命令", "コマンド")
        default: return field
        }
        return pair.count == 2 ? name + " " + pair[1] : name
    }

    private func listCount(_ value: String) -> Int? {
        value.hasSuffix(" 项") ? Int(value.dropLast(2)) : nil
    }

    func profileValue(_ value: String?, for entry: ProfileChange) -> String {
        guard let value else { return "—" }
        if entry.subject.hasSuffix("清单"), let count = listCount(value) { return itemCount(count) }
        return value
    }
}
