import CryptoKit
import Foundation
import PowerIPC
import Security
import Testing
import os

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

@Test func securityGuideRequiresNoReplyAndMatchingQuarantinedHelper() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let data = Data("WakeBar test".utf8)
    try data.write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    let expected = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    #expect(PowerInstallation.connectionStatus(reply: nil, helper: file, digest: expected) == .unavailable)

    var marked = file
    var values = URLResourceValues()
    values.quarantineProperties = ["LSQuarantineType": "LSQuarantineTypeWebDownload"]
    try marked.setResourceValues(values)
    let helper = URL(fileURLWithPath: file.path)
    #expect(PowerInstallation.connectionStatus(reply: nil, helper: helper, digest: expected) == .checkSecurity)
    #expect(PowerInstallation.connectionStatus(reply: nil, helper: helper, digest: digest) == .unavailable)
    #expect(PowerInstallation.connectionStatus(reply: false, helper: helper, digest: expected) == .unavailable)
    #expect(PowerInstallation.connectionStatus(reply: true, helper: helper, digest: expected) == .ready)
}

@Test func onlyApprovalStatesRetry() {
    typealias Status = PowerInstallation.Status
    #expect(Status.needsApproval.waitingForApproval)
    #expect(Status.checkSecurity.waitingForApproval)
    for state in [Status.missing, .needsUpdate, .ready, .unavailable] {
        #expect(!state.waitingForApproval)
    }
}

private final class ProbeService: NSObject, NSXPCListenerDelegate, PowerWriting {
    let requests = OSAllocatedUnfairLock(initialState: [PowerRequest]())
    let result: Bool?

    init(result: Bool?) { self.result = result }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: PowerWriting.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }

    func write(_ data: Data, reply: @escaping (Bool) -> Void) {
        if let request = try? JSONDecoder().decode(PowerRequest.self, from: data) {
            requests.withLock { $0.append(request) }
        }
        if let result { reply(result) }
    }
}

@Test(arguments: [true, false, nil] as [Bool?])
func probeHasBoundedWaitAndNeverWritesPowerSettings(result: Bool?) async throws {
    let service = ProbeService(result: result)
    let listener = NSXPCListener.anonymous()
    listener.delegate = service
    listener.resume()
    defer { listener.invalidate() }
    let connection = NSXPCConnection(listenerEndpoint: listener.endpoint)
    connection.remoteObjectInterface = NSXPCInterface(with: PowerWriting.self)
    connection.resume()
    let reply = try await PowerClient.probe(connection, timeout: .seconds(1))
    #expect(reply == result)
    #expect(service.requests.withLock { $0 } == [PowerRequest()])
}
