import Foundation
import PowerIPC
import Security
import Testing

@testable import WakeBar

private let hash = String(repeating: "ab", count: 20)
private let digest = String(repeating: "cd", count: 32)

@Test func installedServicePinsBothPeers() throws {
    let current = try PowerRequest.currentHash()
    for id in [PowerRequest.app, PowerRequest.service] {
        let text = try PowerRequest.pinnedRequirement(for: id, hash: current)
        #expect(text == "identifier \"\(id)\" and cdhash H\"\(current)\"")
        var requirement: SecRequirement?
        #expect(SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess)
    }
    #expect(throws: CocoaError.self) { try PowerRequest.pinnedRequirement(for: "other", hash: hash) }
    #expect(try PowerRequest().arguments().isEmpty)
}

@Test(arguments: ["", "1234", String(repeating: "g", count: 40), hash + "\n", hash + "'"])
func rejectsMalformedInstallerInput(value: String) throws {
    #expect(throws: CocoaError.self) { try PowerInstallation.install(hash: value, digest: digest) }
    #expect(throws: CocoaError.self) { try PowerInstallation.install(hash: hash, digest: value) }
}

@Test func installedJobUsesOnlyTheProtectedCopy() throws {
    let data = try PowerInstallation.jobData(hash: hash)
    let job = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    let label = PowerRequest.installedService
    #expect(label != PowerRequest.service)
    #expect(job["Label"] as? String == label)
    #expect(job["MachServices"] as? [String: Bool] == [label: true])
    #expect(job["ProgramArguments"] as? [String] == ["/Library/PrivilegedHelperTools/" + label, "--installed", hash])
    #expect(job["RunAtLoad"] == nil)
    #expect(job["KeepAlive"] == nil)
    let script = try PowerInstallation.install(hash: hash, digest: digest)
    #expect(script.contains(digest))
    for command in [script, PowerInstallation.uninstall] {
        _ = try PowerSystem.execute("/bin/sh", ["-n", "-c", command])
    }
}

@Test func serviceRemovalCanBeCancelled() async throws {
    let system = PowerSystem(
        run: { path, args in
            #expect(path == "/usr/bin/osascript")
            #expect(args[2] == PowerInstallation.uninstall)
            return "-128"
        }, serviceWrite: nil)
    await #expect(throws: PowerError.self) { try await system.configureService(remove: true) }
}
