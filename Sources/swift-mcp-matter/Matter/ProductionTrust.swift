import Foundation
import Security

/// An optional local snapshot. Refresh is explicit so normal controller use stays on the LAN.
struct ProductionTrust: Decodable {
    let source: String
    let updated: String
    let paa: [Data]
    let cd: [Data]

    static func load(in root: URL) throws -> ProductionTrust? {
        let file = root.appendingPathComponent("production-trust.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        let trust = try JSONDecoder().decode(Self.self, from: Data(contentsOf: file))
        guard trust.source == "https://on.dcl.csa-iot.org/dcl/pki",
              !trust.paa.isEmpty, !trust.cd.isEmpty,
              (trust.paa + trust.cd).allSatisfy({ SecCertificateCreateWithData(nil, $0 as CFData) != nil })
        else { throw MatterError.security("生产设备认证证书损坏，请重新运行 Scripts/refresh-trust.py") }
        return trust
    }
}
