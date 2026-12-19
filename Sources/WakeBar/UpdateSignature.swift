import CryptoKit
import Foundation

enum UpdateSignature {
    private static let publisher = "s+6JVkEK0ab1xUx+I0BdN63T2ejFaPwuMB1Po3620gg="

    static func isValid(_ signature: Data, for checksums: Data) -> Bool {
        guard let bytes = Data(base64Encoded: publisher),
            let key = try? Curve25519.Signing.PublicKey(rawRepresentation: bytes)
        else { return false }
        return key.isValidSignature(signature, for: checksums)
    }
}
