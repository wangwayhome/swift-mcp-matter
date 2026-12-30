import Foundation

/// Values shared by one-shot reads, subscription reports, verification and the desktop.
enum Reading: Equatable, Sendable {
    case flag(Bool)
    case number(Double)

    var number: Double? {
        if case .number(let v) = self { return v }
        return nil
    }

    var flag: Bool? {
        if case .flag(let v) = self { return v }
        return nil
    }

    var json: Any {
        switch self {
        case .flag(let flag): return flag
        case .number(let value): return value
        }
    }

    var text: String {
        switch self {
        case .flag(let flag): return flag ? "开" : "关"
        case .number(let value): return value.formatted(.number.precision(.fractionLength(0...3)))
        }
    }
}

struct MeasurementSpec: Sendable {
    let cluster: UInt32
    let attribute: UInt32
    let key: String
    let label: String
    let unit: String
    let divisor: Double

    init(_ cluster: UInt32, _ attribute: UInt32, _ key: String, _ label: String,
         _ unit: String = "", _ divisor: Double = 1) {
        self.cluster = cluster
        self.attribute = attribute
        self.key = key
        self.label = label
        self.unit = unit
        self.divisor = divisor
    }

    func path(_ endpoint: UInt16) -> AttributeKey { AttributeKey(endpoint, cluster, attribute) }

    var isBoolean: Bool { ["on", "state", "bridged_reachable", "occupied"].contains(key) }

    // Stored readings use engineering units. Convert back to the integer wire
    // value so imported traces and snapshots follow the same limits as reports.
    func acceptsNormalized(_ number: Double) -> Bool {
        if isBoolean { return number == 0 || number == 1 }
        let scaled = number * divisor
        guard scaled.isFinite, abs(scaled) <= Double(UInt64.max),
              abs(scaled.rounded() - scaled) < 0.000_001 else { return false }
        let raw: Any = cluster == 0x91 ? ["0": scaled.rounded()] : scaled.rounded()
        return decode(raw) != nil
    }

    func decode(_ value: Any?) -> Reading? {
        // CumulativeEnergyImported is an EnergyMeasurementStruct. Tag 0 is in mWh.
        let raw = cluster == 0x91 ? (value as? [String: Any])?["0"] : value
        guard let number = raw as? NSNumber, number.doubleValue.isFinite else { return nil }
        switch key {
        case "on", "state", "bridged_reachable":
            guard number.doubleValue == 0 || number.doubleValue == 1 else { return nil }
            return .flag(number.boolValue)
        case "occupied": return .flag((number.intValue & 1) != 0)
        case "level", "hue", "saturation", "min_level", "max_level":
            guard (0...254).contains(number.doubleValue) else { return nil }
        case "fan_setting_percent", "fan_percent":
            guard (0...100).contains(number.doubleValue) else { return nil }
        case "color_mode", "color_capabilities", "min_mireds", "max_mireds":
            guard (0...65535).contains(number.doubleValue) else { return nil }
        case "color_temperature_mireds": guard (1...65534).contains(number.intValue) else { return nil }
        case "battery_percent": guard (0...200).contains(number.intValue) else { return nil }
        case "humidity_percent", "lift_closed_percent": guard (0...10000).contains(number.intValue) else { return nil }
        case "temperature_c", "local_temperature_c", "heating_c", "cooling_c":
            guard (-27315...32767).contains(number.doubleValue) else { return nil }
        default: break
        }
        return .number(number.doubleValue / divisor)
    }

    static let all: [Self] = [
        .init(6, 0, "on", "开关"),
        .init(8, 0, "level", "亮度"),
        .init(8, 2, "min_level", "最低亮度"),
        .init(8, 3, "max_level", "最高亮度"),
        .init(0x0300, 0, "hue", "色相"),
        .init(0x0300, 1, "saturation", "饱和度"),
        .init(0x0300, 7, "color_temperature_mireds", "色温", " mired"),
        .init(0x0300, 8, "color_mode", "颜色模式"),
        .init(0x0300, 0x400a, "color_capabilities", "颜色能力"),
        .init(0x0300, 0x400b, "min_mireds", "最小色温值", " mired"),
        .init(0x0300, 0x400c, "max_mireds", "最大色温值", " mired"),
        .init(0x0402, 0, "temperature_c", "温度", " °C", 100),
        .init(0x0405, 0, "humidity_percent", "相对湿度", "%", 100),
        .init(0x0406, 0, "occupied", "有人"),
        .init(0x0045, 0, "state", "二值状态"),
        .init(0x002f, 0x0c, "battery_percent", "电池", "%", 2),
        .init(0x0090, 4, "voltage_v", "电压", " V", 1000),
        .init(0x0090, 5, "current_a", "电流", " A", 1000),
        .init(0x0090, 8, "power_w", "有功功率", " W", 1000),
        .init(0x0091, 1, "energy_kwh", "累计用电量", " kWh", 1_000_000),
        .init(0x0102, 14, "lift_closed_percent", "窗帘闭合", "%", 100),
        .init(0x0102, 10, "motion_status", "运动状态"),
        .init(0x0201, 0, "local_temperature_c", "室温", " °C", 100),
        .init(0x0201, 0x11, "cooling_c", "制冷目标", " °C", 100),
        .init(0x0201, 0x12, "heating_c", "制热目标", " °C", 100),
        .init(0x0201, 0x1c, "system_mode", "温控模式"),
        .init(0x0202, 0, "fan_mode", "风机模式"),
        .init(0x0202, 2, "fan_setting_percent", "设定风速", "%"),
        .init(0x0202, 3, "fan_percent", "当前风速", "%"),
        .init(0x0039, 0x11, "bridged_reachable", "桥接设备可达"),
        .init(0x0033, 1, "reboots", "重启次数"),
        .init(0x0033, 2, "uptime_s", "已运行", " 秒"),
        .init(0x0035, 0, "thread_channel", "Thread 信道"),
        .init(0x0035, 1, "thread_role", "Thread 角色"),
        .init(0x0036, 3, "wifi_channel", "Wi-Fi 信道"),
        .init(0x0036, 4, "wifi_rssi_dbm", "Wi-Fi 信号", " dBm"),
        .init(0x003e, 2, "supported_fabrics", "控制器容量"),
        .init(0x003e, 3, "commissioned_fabrics", "已连接控制器"),
    ]

    static func find(_ path: AttributeKey) -> Self? {
        all.first { $0.cluster == path.cluster && $0.attribute == path.attribute }
    }
}
