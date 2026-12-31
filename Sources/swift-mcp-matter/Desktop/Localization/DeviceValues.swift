import Foundation

extension DeskLanguage {
    var languageLabel: String { text("Language", "语言", "言語") }
    var verified: String { text("Verified", "认证通过", "認証済み") }
    var unverified: String { text("Unverified", "未验证", "未認証") }
    var passed: String { text("Passed", "通过", "合格") }
    var failed: String { text("Failed", "未通过", "不合格") }

    func accessTitle(_ access: MCPAccess) -> String {
        switch access {
        case .readOnly: return text("View Only", access.title, "閲覧のみ")
        case .control: return text("Daily Control", access.title, "日常操作")
        case .full: return text("Full Access", access.title, "フルアクセス")
        }
    }

    func accessDetail(_ access: MCPAccess) -> String {
        switch access {
        case .readOnly:
            return text("MCP can read state, subscribe, save baselines and run read-only tests. It can’t send control commands.",
                        access.detail,
                        "MCP では状態の読み取り、購読、基準の保存、読み取りテストができます。操作コマンドは送信できません。")
        case .control:
            return text("MCP can control power, brightness, color, covers, fans and thermostats. It can’t send raw commands, run physical tests, share or remove devices.",
                        access.detail,
                        "MCP では電源、明るさ、色、カーテン、ファン、温度を操作できます。汎用コマンド、実機の操作テスト、共有、削除はできません。")
        case .full:
            return text("MCP can also send raw commands, run physical tests, share and remove devices. Sensitive actions still require separate confirmation.",
                        access.detail,
                        "MCP では汎用コマンド、実機の操作テスト、共有、削除も可能です。重要な操作には別途確認が必要です。")
        }
    }

    func operationResult(_ result: MCPOperation.Result) -> String {
        switch result {
        case .returned: return text("Returned", result.title, "応答あり")
        case .refused: return text("Rejected", result.title, "引数を拒否")
        case .error: return text("Failed", result.title, "呼び出し失敗")
        }
    }

    func controllerSummary(_ inventory: ControllerInventory) -> String {
        inventory.groups.map { group in
            let count = group.count == 1 ? "" : " × \(group.count)"
            let suffix = group.includesLocal ? text(" (this Mac included)", "（含本机）", "（この Mac を含む）") : ""
            return group.name + count + suffix
        }.joined(separator: "  ·  ")
    }

    // Use the stable Matter keys for all views, including historical data.
    func measurementLabel(_ spec: MeasurementSpec) -> String {
        switch spec.key {
        case "on": return power
        case "level": return brightness
        case "min_level": return text("Min brightness", spec.label, "最小の明るさ")
        case "max_level": return text("Max brightness", spec.label, "最大の明るさ")
        case "hue": return text("Hue", spec.label, "色相")
        case "saturation": return text("Saturation", spec.label, "彩度")
        case "color_temperature_mireds": return colorTemperature
        case "color_mode": return text("Color mode", spec.label, "カラーモード")
        case "color_capabilities": return text("Color capabilities", spec.label, "対応カラー機能")
        case "min_mireds": return text("Min color temp.", spec.label, "最小色温度値")
        case "max_mireds": return text("Max color temp.", spec.label, "最大色温度値")
        case "temperature_c": return text("Temperature", spec.label, "温度")
        case "humidity_percent": return text("Relative humidity", spec.label, "相対湿度")
        case "occupied": return text("Occupancy", spec.label, "在室状況")
        case "state": return text("Binary state", spec.label, "二値状態")
        case "battery_percent": return text("Battery", spec.label, "バッテリー")
        case "voltage_v": return text("Voltage", spec.label, "電圧")
        case "current_a": return text("Current", spec.label, "電流")
        case "power_w": return text("Active power", spec.label, "有効電力")
        case "energy_kwh": return text("Energy used", spec.label, "積算電力量")
        case "lift_closed_percent": return text("Cover closed", spec.label, "閉じた割合")
        case "motion_status": return text("Motion status", spec.label, "動作状態")
        case "local_temperature_c": return text("Room temperature", spec.label, "室温")
        case "cooling_c": return text("Cooling setpoint", spec.label, "冷房設定温度")
        case "heating_c": return text("Heating setpoint", spec.label, "暖房設定温度")
        case "system_mode": return text("Thermostat mode", spec.label, "温度調節モード")
        case "fan_mode": return text("Fan mode", spec.label, "ファンモード")
        case "fan_setting_percent": return fanSpeed
        case "fan_percent": return text("Current fan speed", spec.label, "現在の風速")
        case "bridged_reachable": return text("Bridge reachability", spec.label, "ブリッジ先の接続")
        case "reboots": return text("Reboots", spec.label, "再起動回数")
        case "uptime_s": return text("Uptime", spec.label, "稼働時間")
        case "thread_channel": return text("Thread channel", spec.label, "Thread チャンネル")
        case "thread_role": return text("Thread role", spec.label, "Thread の役割")
        case "wifi_channel": return text("Wi-Fi channel", spec.label, "Wi-Fi チャンネル")
        case "wifi_rssi_dbm": return text("Wi-Fi signal", spec.label, "Wi-Fi 信号強度")
        case "supported_fabrics": return text("Controller slots", spec.label, "登録枠の総数")
        case "commissioned_fabrics": return text("Connected controllers", spec.label, "登録済みコントローラ")
        default: return spec.key
        }
    }

    func unit(_ spec: MeasurementSpec) -> String {
        spec.key == "uptime_s" ? text(" s", spec.unit, " 秒") : spec.unit
    }

    func powerState(_ on: Bool) -> String {
        on ? text("On", "开", "オン") : text("Off", "关", "オフ")
    }

    func state(_ flag: Bool, key: String?) -> String {
        switch key {
        case "occupied":
            return flag ? text("Occupied", "有人", "在室") : text("Vacant", "无人", "不在")
        case "bridged_reachable":
            return flag ? text("Reachable", "可达", "接続可") : text("Unreachable", "不可达", "接続不可")
        default: return powerState(flag)
        }
    }

    func readingValue(_ reading: Reading, spec: MeasurementSpec? = nil) -> String {
        switch reading {
        case .flag(let value): return state(value, key: spec?.key)
        case .number(let value):
            return value.formatted(.number.locale(locale).precision(.fractionLength(0...3))) + (spec.map(unit) ?? "")
        }
    }
}
