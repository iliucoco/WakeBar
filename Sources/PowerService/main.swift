import Foundation
import PowerIPC
import SystemConfiguration

private final class PowerService: NSObject, NSXPCListenerDelegate, PowerWriting {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: PowerWriting.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }

    private func isConsoleAdmin() -> Bool {
        var uid: uid_t = 0
        var gid: gid_t = 0
        guard let name = SCDynamicStoreCopyConsoleUser(nil, &uid, &gid) as String?,
            uid != 0, uid == NSXPCConnection.current()?.effectiveUserIdentifier,
            let admin = getgrnam("admin")?.pointee.gr_gid
        else { return false }
        var groups = [Int32](repeating: 0, count: 128)
        var count = Int32(groups.count)
        guard getgrouplist(name, Int32(bitPattern: gid), &groups, &count) >= 0 else { return false }
        return groups.prefix(Int(count)).contains(Int32(bitPattern: admin))
    }

    func write(_ data: Data, reply: @escaping (Bool) -> Void) {
        guard isConsoleAdmin(), data.count <= 512,
            let request = try? JSONDecoder().decode(PowerRequest.self, from: data),
            let commands = try? request.arguments()
        else { return reply(false) }
        for args in commands {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
            process.arguments = args
            do {
                try process.run()
                process.waitUntilExit()
                guard process.terminationStatus == 0 else { return reply(false) }
            } catch {
                return reply(false)
            }
        }
        reply(true)
    }
}

let arguments = CommandLine.arguments
let listener: NSXPCListener
if arguments.count == 3, arguments[1] == "--installed" {
    let requirement = try PowerRequest.pinnedRequirement(for: PowerRequest.app, hash: arguments[2])
    listener = NSXPCListener(machServiceName: PowerRequest.installedService)
    listener.setConnectionCodeSigningRequirement(requirement)
} else {
    listener = NSXPCListener(machServiceName: PowerRequest.service)
    listener.setConnectionCodeSigningRequirement(try PowerRequest.requirement(for: PowerRequest.app))
}
private let service = PowerService()
listener.delegate = service
listener.resume()
dispatchMain()
