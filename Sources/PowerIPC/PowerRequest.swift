import Foundation
import Security

@objc(WakeBarPowerWriting)
package protocol PowerWriting {
    func write(_ data: Data, reply: @escaping (Bool) -> Void)
}

package struct PowerRequest: Codable, Equatable, Sendable {
    package static let app = "local.coco.WakeBar"
    package static let service = app + ".PowerService"
    package static let installedService = service + ".Installed"
    package static let minutes = [0, 1, 2, 3, 5, 10, 15, 20, 30, 45, 60, 90, 120, 180, 240, 480]

    package var batteryDisplay: Int?
    package var batterySleep: Int?
    package var adapterDisplay: Int?
    package var adapterSleep: Int?
    package var disableSleep: Bool?

    package init() {}

    private static func ownSignature() throws -> [String: Any] {
        var code: SecCode?
        var binary: SecStaticCode?
        var info: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
            SecCodeCopyStaticCode(code, [], &binary) == errSecSuccess, let binary,
            SecCodeCopySigningInformation(binary, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
                == errSecSuccess,
            let signature = info as? [String: Any]
        else { throw CocoaError(.executableNotLoadable) }
        return signature
    }

    package static func requirement(for identifier: String) throws -> String {
        guard let team = try ownSignature()[kSecCodeInfoTeamIdentifier as String] as? String,
            team.range(of: #"^[A-Z0-9]{10}$"#, options: .regularExpression) != nil
        else { throw CocoaError(.executableNotLoadable) }
        return "anchor apple generic and identifier \"\(identifier)\" and certificate leaf[subject.OU] = \"\(team)\""
    }

    package static func currentHash() throws -> String {
        guard let hash = try ownSignature()[kSecCodeInfoUnique as String] as? Data, hash.count == 20
        else { throw CocoaError(.executableNotLoadable) }
        return hash.map { String(format: "%02x", $0) }.joined()
    }

    package static func pinnedRequirement(for identifier: String, hash: String) throws -> String {
        guard identifier == app || identifier == service, hash.wholeMatch(of: /[0-9a-f]{40}/) != nil
        else { throw CocoaError(.executableNotLoadable) }
        return "identifier \"\(identifier)\" and cdhash H\"\(hash)\""
    }

    package func arguments() throws -> [[String]] {
        var result = [[String]]()
        for (flag, display, sleep) in [("-b", batteryDisplay, batterySleep), ("-c", adapterDisplay, adapterSleep)] {
            var args = [flag]
            for (name, value) in [("displaysleep", display), ("sleep", sleep)] {
                guard let value else { continue }
                guard Self.minutes.contains(value) else { throw CocoaError(.coderInvalidValue) }
                args += [name, String(value)]
            }
            if args.count > 1 { result.append(args) }
        }
        if let disableSleep { result.append(["-a", "disablesleep", disableSleep ? "1" : "0"]) }
        return result
    }
}
