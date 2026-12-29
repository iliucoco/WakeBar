import ServiceManagement
import SwiftUI

struct PowerServiceGuide: View {
    @ObservedObject var monitor: Monitor
    let close: () -> Void
    @State private var checking = false
    @State private var settingsFailed = false

    private var status: PowerInstallation.Status { monitor.installation }
    private var shouldRetry: Bool {
        monitor.serviceGuideVisible && PowerInstallation.inApplications && status.waitingForApproval
            && !monitor.saving && monitor.serviceMessage == nil
    }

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
                "Install with administrator approval to change power settings without repeated prompts. You can also approve each change. The service does not need control of your Mac or apps.",
                "管理员安装后, 修改电源设置无需反复验证. 也可以跳过安装, 每次修改时单独授权. 电源服务无需控制整台 Mac 和所有 App.",
                "管理者の承認でインストールすると, 電源設定の変更時に毎回認証する必要がなくなります. 後で設定することもできます. Mac 全体の制御権限は不要です.")
        case .ready:
            return tr(
                "WakeBar connected to the service. You can now change power settings without approving each change.",
                "已连接后台电源服务. 现在可以直接修改电源设置, 无需逐次授权.",
                "電源サービスに接続しました. 電源設定を毎回の認証なしで変更できます.")
        case .needsApproval:
            return tr(
                "In Login Items, allow background activity for WakeBar or the service below.",
                "打开登录项, 在后台活动中允许 WakeBar 或下方服务运行.",
                "ログイン項目で WakeBar または下記のサービスのバックグラウンド実行を許可してください.")
        case .checkSecurity:
            return tr(
                "If macOS could not verify the service below, go back to the main Privacy & Security page in System Settings. Under Security, choose Open Anyway only for this service and only if you trust the download. Follow the macOS prompts.",
                "如果 macOS 提示无法验证下方服务, 请回到系统设置 > 隐私与安全的主页面, 向下找到安全性. 确认来源可信后, 只点该服务旁的 \"仍要打开\", 再按系统提示确认.",
                "下記のサービスを確認できないと表示された場合は, システム設定 > プライバシーとセキュリティのトップに戻ります. セキュリティで入手元を信頼できる場合のみ, このサービスの「このまま開く」を選び, 確認してください."
            )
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

    private var loginItemsButton: some View {
        Button(tr("Login Items", "打开登录项", "ログイン項目")) {
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    private var approvalGuide: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(PowerInstallation.label).font(.callout.monospaced()).textSelection(.enabled)
            if status == .checkSecurity {
                Label(
                    tr(
                        "Stop if macOS reports malware or damage. You do not need to grant control of your Mac.",
                        "若系统提示恶意软件或文件已损坏, 请停止安装. 无需授权控制整台 Mac.",
                        "マルウェアや破損の警告が出たら中止してください. Mac 全体の制御権限は不要です."),
                    systemImage: "exclamationmark.triangle"
                )
                .font(.callout)
            }
            HStack {
                if status == .checkSecurity {
                    Button(tr("Privacy & Security", "打开隐私与安全", "プライバシーとセキュリティ")) {
                        let url = URL(
                            string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Security")
                        settingsFailed = url.map { !NSWorkspace.shared.open($0) } ?? true
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    loginItemsButton.buttonStyle(.borderedProminent)
                }
                Button(tr("Check again", "重新检查", "再確認")) { monitor.refresh(.service) }
                    .disabled(monitor.checkingService)
            }
            .disabled(monitor.saving)
            if settingsFailed && status == .checkSecurity {
                Text(tr("Open Settings manually using the steps above.", "请按上方路径手动打开系统设置.", "上記の手順で設定を開いてください."))
                    .foregroundStyle(.red)
            }
            if shouldRetry {
                Text(
                    checking
                        ? tr(
                            "Checking automatically. Keep this window open.", "正在自动检查, 授权后会重连. 请保持窗口打开.",
                            "自動確認中です. この画面を開いたままにしてください.")
                        : tr(
                            "Automatic checks paused. Choose Check again after approval.", "自动检查已暂停, 授权后请点重新检查.",
                            "自動確認は停止しました. 承認後に再確認してください.")
                ).font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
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
                if monitor.saving || monitor.checkingService || checking { ProgressView().controlSize(.small) }
            }
            Text(explanation).lineSpacing(3)
            if PowerInstallation.inApplications && status.waitingForApproval {
                approvalGuide
            } else if PowerInstallation.inApplications {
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
                    .disabled(monitor.checkingService)
                }
                Spacer()
                Button(status == .missing ? tr("Not now", "稍后", "後で") : tr("Done", "完成", "完了"), action: close)
                    .keyboardShortcut(.cancelAction)
                if PowerInstallation.inApplications {
                    if status == .unavailable { loginItemsButton }
                    if status != .ready && !status.waitingForApproval {
                        Button(
                            status == .missing
                                ? tr("Install service…", "安装服务...", "インストール...")
                                : tr("Reinstall…", "重新安装...", "再インストール...")
                        ) {
                            monitor.configureService(remove: false)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(monitor.checkingService)
                    }
                }
            }
            .disabled(monitor.saving)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 450)
        .task(id: shouldRetry) {
            guard shouldRetry else { return }
            checking = true
            defer { checking = false }
            for _ in 0..<24 {
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                guard !Task.isCancelled, shouldRetry else { return }
                monitor.refresh(.service)
            }
        }
    }
}
