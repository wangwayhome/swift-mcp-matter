import Foundation

enum MatterError: LocalizedError {
    case notStarted
    case invalidPayload(String)
    case commissioningFailed(String)
    case timeout(String)
    case deviceNotFound(UInt64)
    case clusterUnavailable(String)
    case invalidArgument(String)
    case storage(String)
    case security(String)
    case doorLockRequiresConfirm
    case underlying(String)

    var errorDescription: String? {
        switch self {
        case .notStarted:
            return "Matter 控制器尚未启动。"
        case .invalidPayload(let value):
            return "无效的配对码或二维码内容：\(value)"
        case .commissioningFailed(let message):
            return "配对失败：\(message)"
        case .timeout(let message):
            return "操作超时：\(message)"
        case .deviceNotFound(let nodeID):
            return "未找到 node_id=\(nodeID) 的已配对设备。"
        case .clusterUnavailable(let message):
            return message
        case .invalidArgument(let message):
            return message
        case .storage(let message):
            return "本地存储错误：\(message)"
        case .security(let message):
            return "密钥或证书错误：\(message)"
        case .doorLockRequiresConfirm:
            return "门锁操作需要 confirm=true。"
        case .underlying(let message):
            return message
        }
    }
}
