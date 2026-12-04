// Köprü Alıcı (iOS) — aynı tel protokolü: 4 bayt uzunluk + [tür][gövde]
// tür 0 = düz JSON, tür 1 = AES-GCM şifreli JSON. PIN'den PBKDF2 ile anahtar.

import Foundation
import CryptoKit
import CommonCrypto
import Security

enum Proto {
    static let version = 1
    static let kdfIterations: UInt32 = 40_000
}

func b64(_ data: Data) -> String { data.base64EncodedString() }
func b64d(_ text: String) -> Data { Data(base64Encoded: text) ?? Data() }

func randomBytes(_ count: Int) -> Data {
    var data = Data(count: count)
    _ = data.withUnsafeMutableBytes { buffer in
        SecRandomCopyBytes(kSecRandomDefault, count, buffer.baseAddress!)
    }
    return data
}

/// PBKDF2-HMAC-SHA256 (CommonCrypto).
func pbkdf2(pin: String, salt: Data, iterations: UInt32, keyLength: Int) -> Data {
    let pinBytes = Array(pin.utf8)
    var derived = Data(count: keyLength)
    let status = derived.withUnsafeMutableBytes { derivedBuffer -> Int32 in
        salt.withUnsafeBytes { saltBuffer -> Int32 in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2),
                pinBytes, pinBytes.count,
                saltBuffer.bindMemory(to: UInt8.self).baseAddress, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                iterations,
                derivedBuffer.bindMemory(to: UInt8.self).baseAddress, keyLength
            )
        }
    }
    if status != kCCSuccess { return Data() }
    return derived
}

/// AES-256-GCM. Çerçeve: iv(12) + ciphertext + tag(16).
enum SecureBox {
    static func seal(_ plain: Data, key: SymmetricKey) throws -> Data {
        let box = try AES.GCM.seal(plain, using: key, nonce: AES.GCM.Nonce(data: randomBytes(12)))
        var out = Data()
        out.append(contentsOf: box.nonce)
        out.append(box.ciphertext)
        out.append(box.tag)
        return out
    }

    static func open(_ data: Data, key: SymmetricKey) throws -> Data {
        guard data.count > 28 else { throw BridgeError.protocolError("kısa şifreli çerçeve") }
        // Dilim (slice) indeksleriyle uğraşmamak için baytları kopyala.
        let nonceData = Data(data[0..<12])
        let cipherData = Data(data[12..<(data.count - 16)])
        let tagData = Data(data[(data.count - 16)..<data.count])
        let nonce = try AES.GCM.Nonce(data: nonceData)
        let box = try AES.GCM.SealedBox(nonce: nonce, ciphertext: cipherData, tag: tagData)
        return try AES.GCM.open(box, using: key)
    }
}

enum BridgeError: LocalizedError {
    case notConnected
    case protocolError(String)
    case refused(String)

    var errorDescription: String? {
        switch self {
        case .notConnected: return "Bağlantı yok"
        case .protocolError(let message): return message
        case .refused(let message): return message
        }
    }
}
