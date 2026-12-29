import Foundation
import CryptoKit

/// 与 kgapi 网关约定的 AES-256-GCM 信封；key 分片存放，避免一眼看到整串。
enum Gateway {
    static let base = "https://kgapi.cunc.top"
    static let path = "/v1/gw"

    private static let keyParts = ["p9w7Qh6sby", "MT714JKB9el", "ms4kJNKyPi6", "gfBTTv6q2Wc="]

    private static var key: SymmetricKey {
        SymmetricKey(data: Data(base64Encoded: keyParts.joined()) ?? Data())
    }

    struct Envelope: Codable {
        let v: Int
        let id: String
        let ts: Int64
        let nonce: String
        let data: String
        let tag: String
    }

    enum GatewayError: Error {
        case badEnvelope
    }

    static func seal(_ plain: [String: Any]) throws -> Envelope {
        let id = UUID().uuidString
        let ts = Int64(Date().timeIntervalSince1970 * 1000)
        let body = try JSONSerialization.data(withJSONObject: plain, options: [])
        let nonceBytes = Data((0..<12).map { _ in UInt8.random(in: 0...255) })
        let nonce = try AES.GCM.Nonce(data: nonceBytes)
        let box = try AES.GCM.seal(body, using: key, nonce: nonce, authenticating: aad(id: id, ts: ts))
        return Envelope(v: 1, id: id, ts: ts,
                        nonce: nonceBytes.base64EncodedString(),
                        data: box.ciphertext.base64EncodedString(),
                        tag: box.tag.base64EncodedString())
    }

    static func open(_ env: Envelope) throws -> Data {
        guard env.v == 1,
              let nonceData = Data(base64Encoded: env.nonce),
              let cipher = Data(base64Encoded: env.data),
              let tag = Data(base64Encoded: env.tag),
              nonceData.count == 12, tag.count == 16 else {
            throw GatewayError.badEnvelope
        }
        let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: nonceData), ciphertext: cipher, tag: tag)
        return try AES.GCM.open(box, using: key, authenticating: aad(id: env.id, ts: env.ts))
    }

    private static func aad(id: String, ts: Int64) -> Data {
        Data("1|\(id)|\(ts)".utf8)
    }
}
