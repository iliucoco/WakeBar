import Foundation
import PowerIPC
import ServiceManagement
import os

@MainActor
protocol PowerServiceRegistration {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() async throws
}

extension SMAppService: PowerServiceRegistration {}

enum PowerClient {
    private static let buildKey = "registeredPowerServiceBuild"
    static let hasSigningTeam = (try? PowerRequest.requirement(for: PowerRequest.service)) != nil

    static var service: SMAppService {
        SMAppService.daemon(plistName: PowerRequest.service + ".plist")
    }

    @MainActor
    static func prepare(_ service: PowerServiceRegistration, build: String, defaults: UserDefaults = .standard)
        async throws
    {
        let initialStatus = service.status
        switch initialStatus {
        case .enabled:
            guard defaults.string(forKey: buildKey) != build else { return }
            // 升级后旧进程可能仍在运行, 等它退出再注册, 避免 XPC 拒收旧签名的回复.
            try await service.unregister()
        case .notRegistered, .notFound:
            break
        case .requiresApproval:
            return
        @unknown default:
            return
        }
        let retries = initialStatus == .enabled ? 3 : 0
        for attempt in 0...retries {
            do {
                try service.register()
            } catch {
                // 旧进程退出后, 系统的后台项目状态可能尚未同步. 只重试仍未注册的升级.
                if attempt < retries, service.status == .notRegistered {
                    try await Task.sleep(for: .milliseconds(300 * (attempt + 1)))
                    if service.status == .notRegistered { continue }
                }
                guard service.status == .requiresApproval || service.status == .enabled else { throw error }
            }
            defaults.set(build, forKey: buildKey)
            return
        }
    }

    static func send(_ request: PowerRequest) throws {
        guard service.status == .enabled else {
            throw PowerError(
                tr(
                    "Allow WakeBar in Login Items first.", "请先在登录项中允许 WakeBar 后台运行.",
                    "ログイン項目で WakeBar のバックグラウンド実行を許可してください."))
        }
        try send(
            request, service: PowerRequest.service, requirement: PowerRequest.requirement(for: PowerRequest.service))
    }

    private static func installedRequirement() throws -> String {
        let requirements = try ["arm64", "x86_64"].map { arch in
            let hash = Bundle.main.infoDictionary?["PowerServiceHash_" + arch] as? String ?? ""
            return try PowerRequest.pinnedRequirement(for: PowerRequest.service, hash: hash)
        }
        return requirements.joined(separator: " or ")
    }

    private static func connect(_ service: String, requirement: String) -> NSXPCConnection {
        let connection = NSXPCConnection(machServiceName: service, options: .privileged)
        connection.setCodeSigningRequirement(requirement)
        connection.remoteObjectInterface = NSXPCInterface(with: PowerWriting.self)
        connection.resume()
        return connection
    }

    static func probeInstalled() async throws -> Bool? {
        try await probe(connect(PowerRequest.installedService, requirement: installedRequirement()))
    }

    // 安全提示可能长期等待用户确认. 只有不执行 pmset 的空请求可以超时后重试.
    static func probe(_ connection: NSXPCConnection, timeout: Duration = .seconds(3)) async throws -> Bool? {
        defer { connection.invalidate() }
        let (replies, reply) = AsyncStream<Bool>.makeStream()
        guard let proxy = connection.remoteObjectProxyWithErrorHandler({ _ in reply.finish() }) as? PowerWriting
        else { return nil }
        try proxy.write(JSONEncoder().encode(PowerRequest())) { success in
            reply.yield(success)
            reply.finish()
        }
        let timer = Task {
            do { try await Task.sleep(for: timeout) } catch { return }
            reply.finish()
        }
        defer { timer.cancel() }
        var iterator = replies.makeAsyncIterator()
        return await iterator.next()
    }

    static func sendInstalled(_ request: PowerRequest) throws {
        try send(request, service: PowerRequest.installedService, requirement: installedRequirement())
    }

    private static func send(_ request: PowerRequest, service: String, requirement: String) throws {
        let connection = connect(service, requirement: requirement)
        defer { connection.invalidate() }

        // 由 PowerSystem 在主线程之外串行写入, 等到服务回复后再读回.
        let result = OSAllocatedUnfairLock<Bool?>(initialState: nil)
        let proxy = connection.synchronousRemoteObjectProxyWithErrorHandler { _ in } as? PowerWriting
        try proxy?.write(JSONEncoder().encode(request)) { success in
            result.withLock { $0 = success }
        }
        guard let success = result.withLock({ $0 }) else {
            // 服务可能已执行请求, 不重复发送. 下次启动时重新注册.
            if service == PowerRequest.installedService {
                throw PowerError(
                    tr(
                        "Power service unavailable. Check its status before retrying.",
                        "电源服务未响应, 请先检查服务状态和当前设置.", "電源サービスが応答しません. 状態と設定を確認してください."))
            }
            UserDefaults.standard.removeObject(forKey: buildKey)
            throw PowerError(
                tr(
                    "No reply from the power service. Restart WakeBar to reconnect.",
                    "未收到电源服务回复, 请重启 WakeBar 以重新连接.",
                    "電源サービスから応答がありません. WakeBar を再起動して再接続してください."))
        }
        guard success else {
            throw PowerError(
                tr(
                    "Power change failed. Use an administrator account.", "电源设置写入失败, 请使用当前登录的管理员账户.",
                    "電源設定を変更できません. 管理者アカウントでログインしてください."))
        }
    }
}
