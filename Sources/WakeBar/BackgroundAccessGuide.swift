import ServiceManagement
import SwiftUI

struct BackgroundAccessGuide: View {
    let language: Language

    // The names in System Settings follow macOS even when the panel language is overridden.
    private static let appName = FileManager.default.displayName(atPath: Bundle.main.bundlePath)
    private static let section: String = {
        if #available(macOS 27, *) {
            return Language.system.text("App Background Activity", "后台 App 活动", "アプリのバックグラウンドでのアクティビティ")
        }
        if #available(macOS 26, *) {
            return Language.system.text("App Background Activity", "App 后台活动", "アプリのバックグラウンドでのアクティビティ")
        }
        return Language.system.text("Allow in the Background", "允许在后台", "バックグラウンドでの実行を許可")
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 26, height: 26)
                    .accessibilityHidden(true)
                Text(language.text("Allow background activity", "允许后台运行", "バックグラウンド実行を許可"))
                    .font(.headline)
                Spacer(minLength: 4)
                Button(language.text("Open Login Items", "打开登录项", "ログイン項目を開く")) {
                    SMAppService.openSystemSettingsLoginItems()
                }
            }
            Text(
                language.text(
                    "Under \(Self.section), turn on the switch next to \(Self.appName).",
                    "在 \"\(Self.section)\" 中打开 \"\(Self.appName)\" 右侧的开关.",
                    "「\(Self.section)」で「\(Self.appName)」の右側のスイッチをオンにします."))
            Text(
                language.text(
                    "Reopen the panel to edit power settings. Launch at login is optional.",
                    "重新打开面板即可修改电源设置, 无需开启登录自启.",
                    "パネルを開き直すと電源設定を変更できます. ログイン時の起動は任意です.")
            )
            .foregroundStyle(.secondary)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 10)
        .padding(.horizontal, 13)
    }
}
