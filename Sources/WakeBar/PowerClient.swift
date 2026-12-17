import Foundation
import PowerIPC
import ServiceManagement
import os

enum PowerClient {
    static let hasSigningTeam = (try? PowerRequest.requirement(for: PowerRequest.service)) != nil

    static var service: SMAppService {
        SMAppService.daemon(plistName: PowerRequest.service + ".plist")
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
            throw PowerError(
                tr(
                    "Cannot connect to the power service. Check Login Items.", "无法连接电源服务, 请检查登录项.",
                    "電源サービスに接続できません. ログイン項目を確認してください."))
        }
        guard success else {
            throw PowerError(
                tr(
                    "Power change failed. Use an administrator account.", "电源设置写入失败, 请使用当前登录的管理员账户.",
                    "電源設定を変更できません. 管理者アカウントでログインしてください."))
        }
    }
}
