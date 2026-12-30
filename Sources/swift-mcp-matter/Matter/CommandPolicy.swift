import Foundation

enum CommandPolicy {
    /// A generic TLV invocation must not bypass the safeguards of administrative tools.
    static func validate(cluster: UInt32, command: UInt32, confirmed: Bool) throws {
        guard cluster != UInt32.max, command != UInt32.max else {
            throw MatterError.invalidArgument("命令不能使用通配标识")
        }
        guard !confirmed else { return }
        switch cluster {
        case 0x0101: throw MatterError.doorLockRequiresConfirm
        case 0x001f, 0x0030, 0x0031, 0x003c, 0x003e, 0x003f:
            throw MatterError.invalidArgument("网络、配对、凭据与访问管理操作需明确确认并传 confirm=true")
        default: break
        }
    }
}
