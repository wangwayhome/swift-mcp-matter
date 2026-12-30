import Foundation

enum EndpointSelection {
    static func resolve(matches: [UInt16], preferred: UInt16?, clusterID: UInt32) throws -> UInt16 {
        let cluster = String(format: "0x%04X", clusterID)
        if let preferred {
            guard matches.contains(preferred) else {
                throw MatterError.clusterUnavailable("端点 \(preferred) 未报告 \(cluster)，未发送命令")
            }
            return preferred
        }
        guard let first = matches.first else {
            throw MatterError.clusterUnavailable("设备未报告 \(cluster)，未发送命令")
        }
        guard matches.count == 1 else {
            throw MatterError.invalidArgument("多个端点支持 \(cluster) \(matches)，请明确指定 endpoint。未发送命令")
        }
        return first
    }
}
