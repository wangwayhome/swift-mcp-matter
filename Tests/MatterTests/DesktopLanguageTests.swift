import Foundation
import SwiftUI
import Testing
@testable import swift_mcp_matter

@Test @MainActor func interfaceLanguageDefaultsToEnglishAndPersistsLocally() throws {
    let suite = "MatterDesk.LanguageTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    func preference() -> AppStorage<DeskLanguage> {
        AppStorage(wrappedValue: .english, DeskLanguage.preferenceKey, store: defaults)
    }
    #expect(DeskLanguage.allCases.map(\.name) == ["English", "简体中文", "日本語"])
    #expect(DeskLanguage.allCases.map(\.rawValue) == ["en", "zh-Hans", "ja"])
    #expect(EnvironmentValues().deskLanguage == .english)
    #expect(preference().wrappedValue == .english)
    let originalSystemLanguages = defaults.stringArray(forKey: "AppleLanguages")
    for language in [DeskLanguage.japanese, .simplifiedChinese, .english] {
        preference().wrappedValue = language
        #expect(defaults.string(forKey: DeskLanguage.preferenceKey) == language.rawValue)
        #expect(preference().wrappedValue == language)
    }
    defaults.set("unsupported", forKey: DeskLanguage.preferenceKey)
    #expect(preference().wrappedValue == .english)
    #expect(defaults.stringArray(forKey: "AppleLanguages") == originalSystemLanguages)
}

@Test func desktopPagesAndPermissionsUseTheSelectedLanguage() {
    let languages = DeskLanguage.allCases
    #expect(languages.map(\.languageLabel) == ["Language", "语言", "言語"])
    #expect(languages.map(\.overview) == ["Device Overview", "设备总览", "デバイス一覧"])
    #expect(languages.map(\.lab) == ["Test Center", "验收中心", "テストセンター"])
    #expect(languages.map(\.replay) == ["Subscription Replay", "订阅回放", "購読データの再生"])
    #expect(languages.map(\.archives) == ["Archives", "归档中心", "アーカイブ"])
    #expect(languages.map(\.operations) == ["MCP Activity", "MCP 调用记录", "MCP 呼び出し履歴"])
    for access in MCPAccess.allCases {
        #expect(Set(languages.map { $0.accessTitle(access) }).count == 3)
        #expect(Set(languages.map { $0.accessDetail(access) }).count == 3)
    }
    #expect(languages.map { $0.confirmPower(turnOn: false, endpoint: 9) } ==
            ["Turn off endpoint 9?", "确认关闭端点 9？", "エンドポイント 9 をオフにしますか？"])
    #expect(DeskLanguage.english.entries(1) == "1 entry")
    #expect(DeskLanguage.english.entries(2) == "2 entries")
    #expect(DeskLanguage.english.entries(16_384) == "16,384 entries")
    #expect(DeskLanguage.japanese.entries(16_384) == "16,384 件")
    #expect(DeskLanguage.simplifiedChinese.entries(16_384) == "16,384 条")
}

@Test func measurementTranslationsKeepProtocolKeysAndPrecision() throws {
    for spec in MeasurementSpec.all {
        #expect(DeskLanguage.simplifiedChinese.measurementLabel(spec) == spec.label)
        for language in DeskLanguage.allCases {
            let label = language.measurementLabel(spec)
            #expect(!label.isEmpty && label != spec.key)
            let channel = TraceChannel(endpoint: 7, key: spec.key)
            #expect(language.channelLabel(channel) == "EP 7 · " + label)
            #expect(channel.id == "7/" + spec.key)
            #expect(language.traceValue(channel, nil) == language.unavailable)
        }
    }
    let uptime = TraceChannel(endpoint: 0, key: "uptime_s")
    let energy = TraceChannel(endpoint: 3, key: "energy_kwh")
    #expect(DeskLanguage.english.traceValue(uptime, 15) == "15 s")
    #expect(DeskLanguage.japanese.traceValue(uptime, 15) == "15 秒")
    #expect(DeskLanguage.english.traceValue(energy, 0.000001) == "0.000001 kWh")
    #expect(DeskLanguage.japanese.state(false, key: "occupied") == "不在")
    #expect(DeskLanguage.english.state(false, key: "bridged_reachable") == "Unreachable")
    #expect(DeskLanguage.english.haValue("开", key: "firmware") == "开")
    #expect(DeskLanguage.english.haValue("开", key: "on") == "On")
    #expect(DeskLanguage.english.haValue("unknown", key: "occupied") == "unknown")
    #expect(DeskLanguage.japanese.haValue("不可达", key: "bridged_reachable") == "接続不可")
}

@Test @MainActor func languageChangesOnlyThePresentationOfDevicesAndFrozenReplay() throws {
    let model = DeskModel()
    let name = "归档中心 · 100% · 日本語"
    let named = DeviceRecord(nodeID: 10, name: name, commissionedAt: .now, room: "工作室", readOnly: true)
    let unnamed = DeviceRecord(nodeID: 11, commissionedAt: .now)
    model.records = [named, unnamed]
    model.selected = .replay
    var journal = WatchJournal(started: .init(epochMS: 1000))
    journal.report(.init(1, 6, 0), raw: true, at: .init(epochMS: 1001))
    journal.report(.init(1, 6, 0), raw: false, at: .init(epochMS: 1002))
    let trace = journal.trace(at: .init(epochMS: 1003))
    let originalJSON = try trace.text
    model.replay.set(trace, node: named.id, title: name)
    model.replay.tab = 2
    let snapshot = try #require(model.replay.snapshot)
    let signal = try #require(snapshot.activity.signals.first)
    #expect(DeskLanguage.allCases.map { model.title(unnamed, in: $0) } == ["Device #11", "设备 #11", "デバイス #11"])
    #expect(DeskLanguage.allCases.map { $0.signalDescription(signal) } ==
            ["EP 1 · Power changed · Off", "EP 1 · 开关变化 · 关", "EP 1 · オン・オフの変化 · オフ"])
    for language in DeskLanguage.allCases {
        #expect(model.title(named, in: language) == name)
        #expect(snapshot.title(in: language) == name)
        #expect(model.selected == .replay && model.replay.tab == 2)
        #expect(model.replay.snapshot?.id == snapshot.id)
        #expect(model.records == [named, unnamed])
        #expect(try snapshot.trace.text == originalJSON)
    }
}

@Test func pendingMessagesAndChecksRenderInTheCurrentLanguage() {
    let message = DeskMessage(MatterError.invalidPayload)
    #expect(message.render(.english) == "Invalid pairing code or QR code.")
    #expect(message.render(.simplifiedChinese) == MatterError.invalidPayload.localizedDescription)
    #expect(message.render(.japanese) == "ペアリングコードまたは QR コードが無効です。")
    let detailed = DeskMessage(MatterError.timeout("等待控制回执，设备可能已执行"))
    #expect(detailed.render(.english).contains("may already have acted"))
    #expect(detailed.render(.japanese).contains("すでに動作"))
    #expect(DeskLanguage.english.diagnostic("端点 12 的描述信息不完整") == "Endpoint 12 has an incomplete descriptor.")
    #expect(DeskLanguage.english.checkText("端点 3 · 色温") == "Endpoint 3 · Color temperature")
    #expect(DeskLanguage.japanese.checkText("恢复 · 关灯") == "復元 · オフにする")
    #expect(DeskLanguage.english.checkText("开 · 亮度 72 · 250 mired") == "On · Brightness 72 · 250 mired")
    let occupied = CheckStep("端点 3 · 有人", "有效属性值", "开", .passed, 120)
    #expect(DeskLanguage.allCases.map { $0.checkResult(occupied) } == ["Occupied", "有人", "在室"])
    #expect(occupied.actual == "开")
    let status = "2 个端点，端点 1 的描述信息不完整，读取状态不完整，操作超时：等待控制回执，设备可能已执行，端点、设备类型或集群发生变化"
    let english = DeskLanguage.english.checkText(status)
    #expect(english.contains("Endpoint 1 has an incomplete descriptor"))
    #expect(english.contains("Incomplete read. Operation timed out."))
    #expect(english.contains("may already have acted"))
    #expect(english.contains("Endpoints, device types or clusters changed"))
    #expect(DeskLanguage.simplifiedChinese.checkText(status) == status)
    let unknown = "Custom device error 42 / 文件"
    #expect(DeskLanguage.english.diagnostic(unknown) == unknown)
}

@Test func replayClockShowsAfternoonAndMidnightWithoutAmbiguity() throws {
    let calendar = Calendar.current
    for hour in [0, 9, 21] {
        let date = try #require(calendar.date(bySettingHour: hour, minute: 13, second: 27, of: .now))
        let expected = String(format: "%02d:13:27", hour)
        for language in DeskLanguage.allCases {
            #expect(date.formatted(language.replayClock) == expected)
            #expect(language.clock(date.epochMS + 5) == expected + ".005")
        }
    }
}

@Test @MainActor func replayLabelsUseTheActualSourceEvenWhenJSONHasAnArchiveRange() throws {
    var journal = WatchJournal(started: .init(epochMS: 1000))
    journal.report(.init(1, 6, 0), raw: true, at: .init(epochMS: 1001))
    let trace = journal.trace(at: .init(epochMS: 1002))
    let exported = WatchTrace(startedMS: trace.startedMS, capturedMS: trace.capturedMS, evicted: 0,
                              events: trace.events, archiveRange: .init(first: 1, last: trace.events.count))
    let workspace = ReplayWorkspace()
    workspace.set(exported, node: nil)
    let imported = try #require(workspace.snapshot)
    #expect(DeskLanguage.allCases.map { imported.title(in: $0) } == ["Local file", "本地文件", "ローカルファイル"])
    workspace.set(trace, node: 8)
    let unnamed = try #require(workspace.snapshot)
    #expect(DeskLanguage.allCases.map { unnamed.title(in: $0) } == ["Device #8", "设备 #8", "デバイス #8"])
}
