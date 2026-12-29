import ServiceManagement
import SwiftUI

struct Dashboard: View {
    private enum Page { case main, blockers, updates, curtain }

    @ObservedObject var monitor: Monitor
    let showServiceGuide: () -> Void
    let startCurtain: (CurtainMode) throws -> Void
    @StateObject private var updater = AppUpdater()
    @State private var page = Page.main
    @State private var curtainAccess = false

    private var headline: String {
        if monitor.readError != nil { return tr("Read failed", "读取失败", "読み込み失敗") }
        if monitor.temporary.active { return tr("Keeping awake", "临时常亮中", "スリープを一時停止中") }
        guard let live = monitor.live else { return tr("Loading", "正在读取", "読み込み中") }
        guard let source = live.source, let value = live.values[.display(source)] else {
            return tr("Unknown source", "供电状态未知", "電源の種類が不明です")
        }
        let time = Setting.display(source).label(value)
        return value == 0
            ? tr("Always on", "已设为常亮", "画面は常にオン") : tr("Display off in \(time)", "空闲 \(time) 息屏", "操作しないと\(time)後に消灯")
    }

    var body: some View {
        VStack(spacing: 12) {
            header
            switch page {
            case .blockers:
                BlockerList(items: monitor.readError == nil ? monitor.live?.blockers : nil, language: monitor.language)
            case .updates: UpdatePanel(updater: updater, language: monitor.language) { page = .main }
            case .curtain:
                CurtainOptions(hasAccess: curtainAccess) { mode in
                    do {
                        try startCurtain(mode)
                    } catch {
                        curtainAccess = CurtainInput.hasAccess()
                        throw error
                    }
                    page = .main
                }
                .onAppear { curtainAccess = CurtainInput.hasAccess() }
                .onReceive(NotificationCenter.default.publisher(for: NSPopover.willShowNotification)) { _ in
                    curtainAccess = CurtainInput.hasAccess()
                }
            case .main:
                banner
                settings
                actions
                status
            }
        }
        .padding(16)
        .frame(width: monitor.language.resolved() == .chinese ? 384 : 418)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var header: some View {
        HStack(spacing: 10) {
            if page != .main {
                Button {
                    page = .main
                } label: {
                    Label(tr("Back", "返回", "戻る"), systemImage: "chevron.left")
                }
            } else {
                HStack(spacing: 7) {
                    Image(systemName: "sun.max.fill").foregroundStyle(.orange)
                    Text(verbatim: "WakeBar")
                }
                .font(.system(size: 16, weight: .semibold))
            }
            Spacer()
            if page != .updates {
                Button {
                    if page == .curtain { curtainAccess = CurtainInput.hasAccess() }
                    monitor.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise").frame(width: 20, height: 20)
                }
                .help(tr("Refresh now. Changes update automatically.", "立即刷新, 状态变化时自动更新", "今すぐ更新. 状態が変わると自動で更新します."))
                .accessibilityLabel(tr("Refresh", "刷新", "更新"))
            }
            Menu {
                Picker(tr("Language", "语言", "言語"), selection: $monitor.language) {
                    ForEach(Language.allCases, id: \.self) { choice in
                        Text(choice.label).tag(choice)
                    }
                }.pickerStyle(.inline)
            } label: {
                Image(systemName: "globe").frame(width: 20, height: 20)
            }
            .menuIndicator(.hidden)
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel(tr("Language", "语言", "言語"))
            .help(tr("Language", "语言", "言語"))
            Divider().frame(height: 14)
            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power").frame(width: 20, height: 20)
            }
            .help(tr("Quit WakeBar and end the temporary session", "退出 WakeBar 并结束临时常亮", "一時停止を解除して WakeBar を終了"))
            .accessibilityLabel(tr("Quit WakeBar", "退出 WakeBar", "WakeBar を終了"))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(monitor.saving)
    }

    private var banner: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(headline)
                .font(.system(size: 21, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            HStack(spacing: 6) {
                if let source = monitor.live?.source {
                    Image(systemName: source == .battery ? batterySymbol : "powerplug.fill")
                    Text(
                        source == .battery ? tr("On battery", "电池供电", "バッテリー駆動") : tr("Power adapter", "已接电源", "電源に接続中")
                    )
                    if let percent = monitor.live?.percent { Text("\(percent)%").monospacedDigit() }
                } else {
                    Text(tr("Current power plan", "当前电源方案", "現在の電源設定"))
                }
            }
            .font(.system(size: 12, weight: .medium))
            .opacity(0.87)
        }
        .foregroundStyle(.white)
        .frame(width: 214, alignment: .leading)
        .padding(.leading, 17)
        .frame(maxWidth: .infinity, minHeight: 86, alignment: .leading)
        .background { Horizon() }
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var batterySymbol: String {
        let level = monitor.live?.percent ?? 0
        return "battery.\(min(100, (level + 12) / 25 * 25))percent"
    }

    private var settings: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Menu {
                    ForEach(Preset.allCases, id: \.self) { preset in
                        Button(preset.label) { monitor.apply(preset.values) }
                    }
                } label: {
                    Label(tr("Presets", "快捷方案", "プリセット"), systemImage: "slider.horizontal.3")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(
                    !monitor.powerEnabled
                        || Preset.open.values.keys.contains { !$0.isSaver && monitor.live?.values[$0] == nil })
                Spacer()
                ForEach(Supply.allCases, id: \.self) { source in
                    let active = monitor.live?.source == source
                    HStack(spacing: 5) {
                        if active { Circle().fill(.green).frame(width: 6, height: 6) }
                        Text(source.label)
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(active ? .primary : .secondary)
                    .frame(width: 94)
                }
            }
            .frame(height: 36)
            Divider()
            row(tr("Display sleep", "自动息屏", "画面をオフ"), icon: "display") {
                ForEach(Supply.allCases, id: \.self) { source in duration(.display(source)) }
            }
            Divider()
            row(tr("Idle sleep", "空闲睡眠", "自動スリープ"), icon: "moon.zzz") {
                ForEach(Supply.allCases, id: \.self) { source in duration(.sleep(source)) }
            }
            Divider()
            row(tr("Screen saver", "自动屏保", "スクリーンセーバ"), icon: "photo") {
                ForEach(Supply.allCases, id: \.self) { source in duration(.saver(source)) }
            }
            .help(
                tr(
                    "WakeBar switches delays when power changes.", "WakeBar 运行时自动切换两套屏保时间.",
                    "WakeBar の起動中は電源に応じて開始時間が切り替わります."))
            Divider()
            row(tr("Disable system sleep", "全局禁眠", "スリープを無効にする"), icon: "laptopcomputer") {
                if let flag = monitor.live?.values[.disableSleep] {
                    if monitor.live?.sleepMismatch == true {
                        Button(tr("Not applied. Retry", "未生效, 重试", "未反映, 再試行")) {
                            monitor.edit(.disableSleep, flag)
                        }
                        .foregroundStyle(.orange)
                        .controlSize(.small)
                        .padding(.trailing, 8)
                    }
                    Toggle(
                        tr("Disable system sleep", "全局禁眠", "スリープを無効にする"),
                        isOn: Binding(
                            get: { flag == 1 },
                            set: { monitor.edit(.disableSleep, $0 ? 1 : 0) }
                        )
                    )
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.small)
                    .padding(.trailing, 8)
                } else {
                    Text(tr("Unknown", "未知", "不明")).foregroundStyle(.secondary).padding(.trailing, 8)
                }
            }
            .disabled(!monitor.powerEnabled)
            .help(
                monitor.requiresAdministrator
                    ? tr(
                        "Changes require administrator approval. Automatic recovery is off.",
                        "修改需要管理员授权. 其他应用关闭全局禁眠后, WakeBar 不会自动恢复.",
                        "変更には管理者の承認が必要です. 自動復元は行いません.")
                    : tr(
                        "WakeBar restores this setting if another app turns it off. Turn it off here or quit to stop recovery.",
                        "若其他应用关闭全局禁眠, WakeBar 会自动恢复. 在这里关闭全局禁眠或退出 WakeBar 即停止恢复.",
                        "他のアプリがオフにすると自動復元します. ここでオフにするか, WakeBar を終了すると復元を停止します."))
            if monitor.live?.values[.disableSleep] == 1 || monitor.live?.kernelSleepDisabled == true {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(
                        tr(
                            "May stay awake with the lid closed. Turn off before packing.", "合盖后仍可能运行, 放入包中前请关闭全局禁眠.",
                            "蓋を閉じても動作する場合があります. 収納前にオフにしてください.")
                    )
                    .foregroundStyle(.secondary)
                }
                .font(.system(size: 11.5))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 11)
            }
        }
        .disabled(!monitor.canEdit)
        .grouped()
    }

    private func row<Content: View>(
        _ title: String, icon: String, @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 0) {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 19)
            Text(title).padding(.leading, 9)
            Spacer()
            content()
        }
        .frame(height: 40)
    }

    private func duration(_ key: Setting) -> some View {
        let selected = monitor.live?.values[key]
        return Menu {
            ForEach(key.options, id: \.self) { option in
                Button {
                    monitor.edit(key, option)
                } label: {
                    if selected == option {
                        Label(key.label(option), systemImage: "checkmark")
                    } else {
                        Text(key.label(option))
                    }
                }
            }
        } label: {
            Text(key.label(selected))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .frame(width: 86, height: 26)
        .background(.primary.opacity(0.055), in: .rect(cornerRadius: 7))
        .frame(width: 94)
        .disabled(key.isSaver ? monitor.live?.source == nil : selected == nil || !monitor.powerEnabled)
    }

    private var actions: some View {
        VStack(spacing: 0) {
            row(tr("Keep awake", "临时常亮", "画面をオンに保つ"), icon: "timer") {
                if monitor.temporary.active {
                    if let end = monitor.temporary.end {
                        Text(timerInterval: Date()...max(Date(), end), countsDown: true)
                            .monospacedDigit()
                            .foregroundStyle(Color.accentColor)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 84)
                    }
                    Button(tr("End", "结束", "終了")) { monitor.stopTemporary() }
                        .padding(.leading, 10)
                } else {
                    Menu(tr("Duration", "选择时长", "時間を選択")) {
                        ForEach([15, 30, 60, 240, 480, 0], id: \.self) { minutes in
                            Button(
                                minutes == 0
                                    ? tr("Until stopped", "直到手动结束", "手動で終了するまで")
                                    : Setting.display(.battery).label(minutes)
                            ) {
                                monitor.startTemporary(minutes: minutes)
                            }
                        }
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
            }
            .help(
                tr(
                    "Temporarily prevent display and idle sleep. Screen saver and lid settings stay unchanged.",
                    "临时阻止自动息屏和空闲睡眠, 不修改屏保或合盖设置", "画面の自動消灯とスリープを一時的に防ぎます. スクリーンセーバや蓋を閉じたときの設定は変わりません."))
            Divider()
            navigationRow(
                tr("Agent screen lock", "Agent 伪锁屏", "エージェント用の簡易ロック"),
                icon: "lock.display", detail: ""
            ) {
                page = .curtain
            }
            Divider()
            if monitor.offersInstallation {
                navigationRow(
                    tr("Power service", "后台电源服务", "電源サービス"),
                    icon: "bolt.shield", detail: monitor.installation.label, action: showServiceGuide)
                Divider()
            }
            row(tr("Launch at login", "登录时自动启动", "ログイン時に起動"), icon: "power") {
                Toggle(
                    tr("Launch at login", "登录时自动启动", "ログイン時に起動"),
                    isOn: Binding(
                        get: { monitor.loginStatus == .enabled },
                        set: { monitor.setLaunchAtLogin($0) }
                    )
                )
                .toggleStyle(.switch).labelsHidden().controlSize(.small).padding(.trailing, 8)
            }
            Divider()
            navigationRow(
                tr("Processes blocking sleep", "阻止睡眠的进程", "スリープを妨げているプロセス"),
                icon: "list.bullet.rectangle",
                detail: monitor.live?.blockers.map { "\($0.count)" } ?? tr("Unknown", "未知", "不明")
            ) {
                page = .blockers
            }
            Divider()
            navigationRow(
                tr("Check for updates", "检查更新", "アップデートを確認"),
                icon: "arrow.down.circle", detail: updater.installed ?? ""
            ) {
                page = .updates
                updater.check()
            }
        }
        .grouped()
        .disabled(monitor.saving)
    }

    private func navigationRow(_ title: String, icon: String, detail: String, action: @escaping () -> Void) -> some View
    {
        Button(action: action) {
            row(title, icon: icon) {
                Text(detail).foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.caption.bold()).foregroundStyle(.tertiary).padding(.leading, 8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var status: some View {
        if let error = monitor.readError {
            Text(error).font(.caption).foregroundStyle(.red)
        } else if let message = monitor.message {
            HStack {
                Text(message).font(.caption).textSelection(.enabled)
                Spacer()
                Button {
                    monitor.message = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
            }
            .foregroundStyle(.secondary)
        }
        if monitor.requiresAdministrator {
            Text(
                tr(
                    "macOS requests administrator approval for power changes. Sleep settings are not restored automatically.",
                    "修改电源设置时由 macOS 请求管理员授权. 全局禁眠不会自动恢复.",
                    "電源設定の変更時に macOS が管理者の承認を求めます. スリープ設定は自動復元されません.")
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        } else if !monitor.offersInstallation && monitor.powerStatus == .requiresApproval {
            BackgroundAccessGuide(language: monitor.language).grouped()
        } else if !monitor.powerEnabled {
            HStack(spacing: 6) {
                Image(systemName: "lock.fill").foregroundStyle(.secondary)
                Text(
                    tr(
                        "Register the power service to edit power settings.", "请先注册电源服务以修改电源设置.",
                        "電源設定を変更するには電源サービスを登録してください.")
                )
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(tr("Retry", "重新注册", "再登録")) { monitor.prepareService() }
            }
        }
    }

}

extension View {
    func grouped() -> some View {
        self.padding(.horizontal, 13)
            .background(.background.opacity(0.62), in: .rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).stroke(.primary.opacity(0.07), lineWidth: 1) }
    }
}
