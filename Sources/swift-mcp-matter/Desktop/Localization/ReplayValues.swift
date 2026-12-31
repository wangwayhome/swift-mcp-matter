import Foundation

extension DeskLanguage {
    // A chart axis has no AM/PM marker. Use the same unambiguous clock
    // for its labels, selection readout and the event list in all languages.
    var replayClock: Date.VerbatimFormatStyle {
        .init(format: "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)",
              locale: locale, timeZone: .current, calendar: .current)
    }

    func clock(_ ms: Int) -> String {
        let base = Date(epochMS: ms).formatted(replayClock)
        return "\(base).\(String(format: "%03d", ms % 1000))"
    }

    func timestamp(_ ms: Int) -> String {
        date(Date(epochMS: ms), date: .numeric, time: .omitted) + " " + clock(ms)
    }

    func channelLabel(_ channel: TraceChannel) -> String {
        "EP \(channel.endpoint) · \(channel.spec.map(measurementLabel) ?? channel.key)"
    }

    func channelUnit(_ channel: TraceChannel) -> String {
        channel.spec.map(unit) ?? ""
    }

    func traceValue(_ channel: TraceChannel, _ value: Double?) -> String {
        guard let value else { return unavailable }
        if channel.isFlag { return state(value == 1, key: channel.key) }
        let precision = channel.key == "energy_kwh" ? 6 : 3
        return value.formatted(.number.locale(locale).precision(.fractionLength(0...precision))) + channelUnit(channel)
    }

    func signalDescription(_ signal: ActivitySignal) -> String {
        let item = signal.item
        let name: String
        switch signal.kind {
        case .online: return online
        case .offline: return offline
        case .unknown: return text("Connection unknown", signal.kind.rawValue, "接続状態不明")
        case .rise: name = text("Reboot count increased", signal.kind.rawValue, "再起動回数が増加")
        case .fall: name = text("Reboot count decreased", signal.kind.rawValue, "再起動回数が減少")
        case .uptime: name = text("Uptime dropped", signal.kind.rawValue, "稼働時間が減少")
        case .power: name = text("Power changed", signal.kind.rawValue, "オン・オフの変化")
        case .invalid:
            guard let channel = item.channel else { return unavailable }
            return channelLabel(channel) + " · " + unavailable
        case .event:
            guard let endpoint = item.endpoint, let cluster = item.cluster, let event = item.event else {
                return text("Device event", signal.kind.rawValue, "デバイスイベント")
            }
            return "EP \(endpoint) · " + text("Cluster", "集群", "クラスタ") + " \(cluster) · " + eventNumber(event)
        }
        guard let channel = item.channel else { return name }
        return "EP \(channel.endpoint) · \(name) · \(traceValue(channel, item.value))"
    }

    func unsealedNote(_ bytes: Int) -> String {
        bytes > 0 ? unsealed + skippedBytes(bytes) : unsealed
    }

    func endReason(_ reason: RecordingEnd) -> String {
        switch reason {
        case .rotated: return text("Part full. Continued in the next file.", reason.title, "上限に達したため次のファイルに移行")
        case .joined: return text("Overlap verified and merged", reason.title, "重複を確認して結合済み")
        case .stopped: return text("Stopped manually", reason.title, "手動で停止")
        case .duration: return text("Scheduled duration reached", reason.title, "設定時間に到達")
        case .capacity: return text("Archive size limit reached", reason.title, "記録容量の上限に到達")
        case .gap: return text("Stopped due to a gap in subscription data", reason.title, "購読記録に欠落があったため停止")
        case .disconnected: return text("Subscription ended or disconnected", reason.title, "購読終了または接続切断")
        }
    }

    func matchStatus(_ status: HistoryMatch.Status) -> String {
        switch status {
        case .matched: return text("Matched", status.title, "一致")
        case .matterOnly: return text("Matter only", status.title, "Matter のみ")
        case .haOnly: return text("HA only", status.title, "HA のみ")
        case .ambiguous: return text("Ambiguous", status.title, "一意に照合不可")
        case .boundary: return text("At boundary", status.title, "時間境界")
        case .unavailable: return text("Data gap", status.title, "記録の中断")
        }
    }

    func coverageNote(_ coverage: HistoryComparison.Coverage) -> String {
        let local = coverage.matterBefore + coverage.matterAfter
        let ha = coverage.haBefore + coverage.haAfter
        return text("Changes outside the overlap were excluded (Mac \(local), HA \(ha)). The last HA entry may predate the export.",
                    coverage.note,
                    "共通期間外の変化（この Mac で \(local) 回、HA で \(ha) 回）は照合対象外です。HA の最終行は書き出し時刻より前のことがあります。")
    }

    var historyNote: String {
        text("The offset is the HA timestamp minus the time this Mac received the report. Clocks, sampling and processing affect it. It can’t identify network latency or which controller acted.",
             HistoryComparison.note,
             "時刻差は HA の記録時刻からこの Mac の受信時刻を引いた値です。双方の時計、測定、処理の影響を受けるため、ネットワーク遅延や操作元の特定には使えません。")
    }
}
