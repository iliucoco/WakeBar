import SwiftUI

enum CurtainMode {
    case clock, blackout
}

struct CurtainOptions: View {
    let hasAccess: Bool
    let start: (CurtainMode) throws -> Void
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(tr("Agent screen lock", "Agent 伪锁屏", "エージェント用の簡易ロック"), systemImage: "lock.display")
                .font(.headline)
            Text(
                tr(
                    "The Mac stays awake. Click or press a key to return with Touch ID or your Mac password.",
                    "保持 Mac 唤醒. 点击鼠标或按键, 使用 Touch ID 或 Mac 登录密码返回桌面.",
                    "Mac をスリープさせません. クリックまたはキーを押し, Touch ID または Mac のパスワードで戻ります."))
            if !hasAccess { CurtainAccessGuide().grouped() }
            VStack(spacing: 0) {
                option(
                    .clock, icon: "clock", title: tr("Show lock screen", "显示锁屏页", "ロック画面を表示"),
                    detail: tr(
                        "For agents that work with individual windows, such as Codex.",
                        "适合 Codex 等按窗口操作的 agent. 整屏截图会看到锁屏页.",
                        "Codex などウインドウ単位の操作向け. 画面全体のキャプチャにはロック画面が映ります."))
                Divider()
                option(
                    .blackout, icon: "display", title: tr("Black out displays", "黑屏模式", "画面を暗転"),
                    detail: tr(
                        "For full-screen capture, such as Skydive. Check your displays before leaving.",
                        "适合 Skydive 等整屏操作. 临时调整显示器色彩输出, 离开前请确认所有屏幕已变黑.",
                        "Skydive など画面全体の操作向け. 色出力を一時変更します. 離れる前に全画面の暗転を確認してください."))
            }
            .grouped()
            .disabled(!hasAccess)
            Label(
                tr(
                    "Your Mac stays unlocked. Software can still control the desktop. Quitting WakeBar removes the cover.",
                    "系统仍处于解锁状态. 软件仍可操作桌面, 退出 WakeBar 即解除遮挡.",
                    "Mac 自体はロックされません. ソフトウェアの操作は可能で, WakeBar を終了すると解除されます."),
                systemImage: "exclamationmark.triangle"
            )
            .foregroundStyle(.secondary)
            .font(.callout)
            if hasAccess, let error { Text(error).font(.callout).foregroundStyle(.red) }
        }
        .onChange(of: hasAccess) { error = nil }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func option(_ mode: CurtainMode, icon: String, title: String, detail: String) -> some View {
        Button {
            error = nil
            do { try start(mode) } catch { self.error = error.localizedDescription }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.title2).foregroundStyle(Color.accentColor).frame(width: 26)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).fontWeight(.medium)
                    Text(detail).font(.callout).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
            }
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct CurtainAccessGuide: View {
    @State private var openFailed = false

    private var section: String {
        if #available(macOS 27.3, *) {
            return Language.system.text(
                "System & App Protection Override", "系统与App保护覆盖", "システムとアプリの保護の上書き")
        }
        if #available(macOS 27, *) {
            return Language.system.text("Device Control and Data Access", "设备控制和数据访问", "デバイスの制御とデータへのアクセス")
        }
        return Language.system.text("Accessibility", "辅助功能", "アクセシビリティ")
    }

    private var instruction: String {
        if #available(macOS 27.3, *) {
            let control = Language.system.text(
                "Control Your Entire Mac and All Apps", "控制整台Mac和所有App", "このMac全体とすべてのアプリを制御")
            return tr(
                "Enable \"\(control)\" for WakeBar.", "为 WakeBar 开启 \"\(control)\".", "WakeBar の「\(control)」を許可します.")
        }
        return tr("Turn on the switch next to WakeBar.", "打开 WakeBar 右侧的开关.", "WakeBar のスイッチをオンにします.")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "lock.shield").foregroundStyle(Color.accentColor)
                Text(tr("Input permissions", "设置键鼠权限", "入力の権限設定")).font(.headline)
                Spacer()
                Button(tr("Open Settings", "打开系统设置", "設定を開く")) {
                    guard
                        let url = URL(
                            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"),
                        NSWorkspace.shared.open(url)
                    else {
                        openFailed = true
                        return
                    }
                    openFailed = false
                }
                .buttonStyle(.borderedProminent)
            }
            Text(Language.system.text("Privacy & Security", "隐私与安全", "プライバシーとセキュリティ") + " > " + section)
                .foregroundStyle(.secondary)
            step(
                1,
                tr(
                    "Select WakeBar. If missing, click + and add WakeBar.app from Applications.",
                    "选择 WakeBar. 若列表中没有, 点 + 从应用程序中添加 WakeBar.app.",
                    "WakeBar がなければ, + をクリックしてアプリケーションから WakeBar.app を追加します."))
            step(2, instruction)
            step(
                3,
                tr(
                    "Reopen this panel to check access and choose a mode.",
                    "重新打开面板, 权限通过后即可选择模式.",
                    "パネルを開き直し, 権限が確認されたらモードを選択します."))
            if openFailed {
                Text(tr("Open the settings above manually.", "请按上方路径手动打开系统设置.", "上記の設定を手動で開いてください."))
                    .foregroundStyle(.red)
            }
        }
        .font(.callout)
        .padding(.vertical, 12)
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "\(number).circle.fill").foregroundStyle(Color.accentColor)
            Text(text)
        }
    }
}

struct CurtainView: View {
    let message: String?

    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.height, geometry.size.width)
            ZStack {
                Horizon()
                LinearGradient(
                    colors: [.black.opacity(0.42), .black.opacity(0.08), .black.opacity(0.59)],
                    startPoint: .top, endPoint: .bottom)
                VStack(spacing: 0) {
                    TimelineView(.everyMinute) { tick in
                        VStack(spacing: 0) {
                            Text(tick.date, format: .dateTime.month(.wide).day().weekday(.wide))
                                .font(.system(size: max(16, size * 0.026), weight: .medium))
                            Text(tick.date, format: .dateTime.hour().minute())
                                .font(.system(size: size * 0.13, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                        }
                    }
                    .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                    Spacer()
                    Image(systemName: "lock.fill").font(.system(size: 24))
                        .frame(width: 60, height: 60)
                        .background(.white.opacity(0.14), in: Circle())
                    Text(verbatim: "WakeBar").font(.title2.weight(.semibold)).padding(.vertical, 12)
                    Text(
                        message
                            ?? tr(
                                "Click or press a key to authenticate", "点击鼠标或按任意键验证身份", "クリックまたはキーを押して認証")
                    )
                    .font(.body.weight(.medium))
                    .foregroundStyle(.white.opacity(0.84))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 500)
                }
                .padding(.vertical, geometry.size.height * 0.105)
                .foregroundStyle(.white)
            }
        }
        .ignoresSafeArea()
    }
}

@MainActor
final class CurtainWindow: NSWindow {
    var onUnlock: (() -> Void)?
    override var canBecomeKey: Bool { !ignoresMouseEvents }
    override func mouseDown(with event: NSEvent) { onUnlock?() }
    override func keyDown(with event: NSEvent) { onUnlock?() }

    init(frame: NSRect, message: String?, interactive: Bool) {
        super.init(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = true
        backgroundColor = .black
        hasShadow = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        // 留出上方层级给系统身份验证窗口.
        level = .init(rawValue: NSWindow.Level.screenSaver.rawValue - 1)
        ignoresMouseEvents = !interactive
        contentView = NSHostingView(rootView: CurtainView(message: message))
        setFrame(frame, display: false)
    }
}
