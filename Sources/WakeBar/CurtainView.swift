import SwiftUI

enum CurtainMode {
    case clock, blackout
}

struct CurtainOptions: View {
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
            Label(
                tr(
                    "The session stays unlocked. Accessibility access filters common local input. Software can still control the desktop. Quitting WakeBar removes the cover.",
                    "系统仍处于解锁状态. 需辅助功能权限来拦截常见本机键鼠输入. 软件仍可操作桌面, 退出 WakeBar 即解除遮挡.",
                    "Mac 自体はロックされません. 通常のキーとマウスの制限にはアクセシビリティの許可が必要です. ソフトウェアの操作は可能で, WakeBar を終了すると解除されます."),
                systemImage: "exclamationmark.triangle"
            )
            .foregroundStyle(.secondary)
            .font(.callout)
            if let error { Text(error).font(.callout).foregroundStyle(.red) }
        }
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
