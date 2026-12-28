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
        let connection = NSXPCConnection(machServiceName: PowerRequest.service, options: .privileged)
        connection.setCodeSigningRequirement(try PowerRequest.requirement(for: PowerRequest.service))
        connection.remoteObjectInterface = NSXPCInterface(with: PowerWriting.self)
        connection.resume()
        defer { connection.invalidate() }

        // 由 PowerSystem 在主线程之外串行写入, 等到服务回复后再读回.
        let result = OSAllocatedUnfairLock<Bool?>(initialState: nil)
        let proxy = connection.synchronousRemoteObjectProxyWithErrorHandler { _ in } as? PowerWriting
        try proxy?.write(JSONEncoder().encode(request)) { success in
            result.withLock { $0 = success }
        }
        guard let success = result.withLock({ $0 }) else {
            // 服务可能已执行请求, 不重复发送. 下次启动时重新注册.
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
