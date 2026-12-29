import ServiceManagement
import SwiftUI

struct PowerServiceGuide: View {
    @ObservedObject var monitor: Monitor
    let close: () -> Void

    private var status: PowerInstallation.Status { monitor.installation }

    private var explanation: String {
        if !PowerInstallation.inApplications {
            return tr(
                "Drag WakeBar to Applications, quit this copy and open WakeBar from Applications to install the service.",
                "请将 WakeBar 拖到应用程序文件夹, 退出当前副本, 再从应用程序打开 WakeBar 安装服务.",
                "WakeBar をアプリケーションに移動し, このコピーを終了してからアプリケーション内の WakeBar を開いてください.")
        }
        switch status {
        case .missing:
            return tr(
                "Approve installation in macOS to change display and sleep settings without repeated prompts. You can also skip this and approve each change.",
                "使用管理员权限安装后, 修改自动息屏, 空闲睡眠和全局禁眠时无需反复验证. 也可以跳过安装, 每次修改时单独授权.",
                "管理者の承認でインストールすると, 画面の消灯やスリープ設定の変更時に毎回認証する必要がなくなります. 後で設定することもできます.")
        case .ready:
            return tr(
                "WakeBar connected to the service. You can now change power settings without approving each change.",
                "已连接后台电源服务. 现在可以直接修改电源设置, 无需逐次授权.",
                "電源サービスに接続しました. 電源設定を毎回の認証なしで変更できます.")
        case .needsApproval:
            return tr(
                "Allow WakeBar in Login Items under background activity, then return to this window.",
                "请打开登录项, 在后台活动中允许 WakeBar, 然后回到此窗口.",
                "ログイン項目で WakeBar のバックグラウンド実行を許可し, この画面に戻ってください.")
        case .needsUpdate:
            return tr(
                "The service was authorized for another build. Approve the update to use it with this version.",
                "后台服务绑定的是其他版本. 请用管理员权限更新服务, 允许当前版本连接.",
                "電源サービスが別のバージョンに紐付けられています. 管理者の承認で更新してください.")
        case .unavailable:
            return tr(
                "No connection. Check that you are signed in as an administrator and background activity is allowed, or reinstall the service.",
                "未能连接服务. 请确认当前登录账户是管理员, 并已允许后台活动. 也可以重新安装服务.",
                "接続できません. 管理者でログインし, バックグラウンド実行を許可するか, 再インストールしてください.")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("Background power service", "后台电源服务", "バックグラウンド電源サービス"))
                        .font(.title2.bold())
                    Text(status.label).foregroundStyle(.secondary)
                }
                Spacer()
                if monitor.saving { ProgressView().controlSize(.small) }
            }
            Text(explanation).lineSpacing(3)
            if PowerInstallation.inApplications {
                Text(
                    tr(
                        "macOS starts the service on demand as root. Only this build and the active administrator can use it. WakeBar restores disabled sleep while running. Updates may need approval. Remove the service here before deleting WakeBar.",
                        "macOS 按需以 root 权限运行服务, 仅允许当前登录的管理员通过此版本修改电源设置. WakeBar 运行时会维护已开启的全局禁眠. 升级可能需要重新授权, 删除应用前请在此卸载服务.",
                        "サービスは必要時に root 権限で起動し, ログイン中の管理者とこのバージョンのみが利用できます. 起動中はスリープの無効化を維持します. 更新時には再承認が必要な場合があります. アプリの削除前にここでサービスを削除してください."
                    )
                )
                .font(.callout).foregroundStyle(.secondary).lineSpacing(2)
            }
            if let error = monitor.serviceMessage {
                Text(error).foregroundStyle(.red).textSelection(.enabled)
            }
            Divider()
            HStack {
                if status != .missing {
                    Button(tr("Uninstall", "卸载服务", "削除"), role: .destructive) {
                        monitor.configureService(remove: true)
                    }
                }
                Spacer()
                Button(status == .missing ? tr("Not now", "稍后", "後で") : tr("Done", "完成", "完了"), action: close)
                    .keyboardShortcut(.cancelAction)
                if PowerInstallation.inApplications {
                    if status == .needsApproval || status == .unavailable {
                        Button(tr("Login Items", "打开登录项", "ログイン項目")) {
                            SMAppService.openSystemSettingsLoginItems()
                        }
                    }
                    if status != .ready && status != .needsApproval {
                        Button(
                            status == .missing
                                ? tr("Install service…", "安装服务...", "インストール...")
                                : tr("Reinstall…", "重新安装...", "再インストール...")
                        ) {
                            monitor.configureService(remove: false)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
            .disabled(monitor.saving)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 450)
    }
}
