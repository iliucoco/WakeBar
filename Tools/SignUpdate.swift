import CryptoKit
import Foundation
import Security

@main
struct SignUpdate {
    private static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(1)
    }

    private static func signingKey() throws -> Curve25519.Signing.PrivateKey {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "local.coco.WakeBar.UpdateSigning",
            kSecAttrAccount: "ed25519",
            kSecReturnData: true,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let encoded = result as? Data, let bytes = Data(base64Encoded: encoded)
        else { fail("Cannot read the WakeBar update signing key from Keychain (\(status)).") }
        return try Curve25519.Signing.PrivateKey(rawRepresentation: bytes)
    }

    static func main() {
        let arguments = CommandLine.arguments
        guard arguments.count == 3, ["sign", "verify"].contains(arguments[1]) else {
            fail("Usage: sign-update sign|verify path/to/SHA256SUMS")
        }
        let signing = arguments[1] == "sign"
        let file = URL(fileURLWithPath: arguments[2])
        let output = file.appendingPathExtension("sig")
        do {
            let checksums = try Data(contentsOf: file)
            let signature = try signing ? signingKey().signature(for: checksums) : Data(contentsOf: output)
            guard UpdateSignature.isValid(signature, for: checksums) else {
                fail("Invalid WakeBar update signature.")
            }
            if signing { try signature.write(to: output, options: .atomic) }
        } catch {
            fail(error.localizedDescription)
        }
    }
}
