import Foundation
import Matter
import Security

final class MatterKeypair: NSObject, MTRKeypair, @unchecked Sendable {
    private let privateKey: SecKey

    init(privateKey: SecKey) {
        self.privateKey = privateKey
    }

    static func generate() throws -> MatterKeypair {
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            kSecAttrKeySizeInBits as String: 256,
            kSecPrivateKeyAttrs as String: [
                kSecAttrIsPermanent as String: false,
            ],
        ]
        var error: Unmanaged<CFError>?
        guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, &error) else {
            throw MatterError.security(error?.takeRetainedValue().localizedDescription ?? "无法生成 P-256 密钥")
        }
        return MatterKeypair(privateKey: key)
    }

    static func restore(from data: Data) throws -> MatterKeypair {
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
            kSecAttrKeySizeInBits as String: 256,
        ]
        var error: Unmanaged<CFError>?
        guard let key = SecKeyCreateWithData(data as CFData, attributes as CFDictionary, &error) else {
            throw MatterError.security(error?.takeRetainedValue().localizedDescription ?? "无法恢复根密钥")
        }
        return MatterKeypair(privateKey: key)
    }

    func exportPrivateKey() throws -> Data {
        var error: Unmanaged<CFError>?
        guard let data = SecKeyCopyExternalRepresentation(privateKey, &error) as Data? else {
            throw MatterError.security(error?.takeRetainedValue().localizedDescription ?? "无法导出根密钥")
        }
        return data
    }

    func copyPublicKey() -> SecKey {
        guard let publicKey = SecKeyCopyPublicKey(privateKey) else {
            fatalError("Matter root key is missing a public key")
        }
        return publicKey
    }

    func signMessageECDSA_DER(_ message: Data) -> Data {
        var error: Unmanaged<CFError>?
        guard let signature = SecKeyCreateSignature(
            privateKey,
            .ecdsaSignatureMessageX962SHA256,
            message as CFData,
            &error
        ) as Data? else {
            return Data()
        }
        return signature
    }
}
