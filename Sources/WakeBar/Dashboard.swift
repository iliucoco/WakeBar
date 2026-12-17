import SwiftUI

struct Dashboard: View {
    @ObservedObject var monitor: Monitor
    @State private var showBlockers = false
    @State private var confirmDisable = false

    private var headline: String {
        if monitor.readError != nil { return "读取失败" }
        if monitor.temporary.active { return "临时常亮中" }
        guard let live = monitor.live else { return "正在读取" }
        guard let source = live.source, let value = live.values[.display(source)] else { return "供电状态未知" }
        return value == 0 ? "已设为常亮" : "空闲 \(Setting.display(source).label(value)) 息屏"
    }

    var body: some View {
        VStack(spacing: 12) {
            header
            if showBlockers {
                blockers
            } else {
                banner
                settings
                actions
                status
            }
        }
        .padding(16)
        .frame(width: 384)
        .fixedSize(horizontal: false, vertical: true)
        .alert("开启全局禁眠?", isPresented: $confirmDisable) {
            Button("取消", role: .cancel) {}
            Button("开启并应用", role: .destructive) { monitor.save() }
        } message: {
            Text("此设置在退出醒屏后依然有效. 合盖后 Mac 可能继续运行、耗电或发热. 放入包中前请关闭全局禁眠.")
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            if showBlockers {
                Button {
                    showBlockers = false
                } label: {
                    Label("返回", systemImage: "chevron.left")
                }
            } else {
                HStack(spacing: 7) {
                    Image(systemName: "sun.max.fill").foregroundStyle(.orange)
                    Text("醒屏")
                }
                .font(.system(size: 16, weight: .semibold))
            }
            Spacer()
            if let date = monitor.live?.date {
                Text(date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute().second()))
                    .monospacedDigit()
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button {
                Task { await monitor.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise").frame(width: 20, height: 20)
            }
            .help("立即刷新, 面板打开时每 3 秒自动刷新")
            .focusEffectDisabled()
            .accessibilityLabel("刷新")
            Divider().frame(height: 14)
            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power").frame(width: 20, height: 20)
            }
            .help("退出醒屏, 结束临时常亮")
            .accessibilityLabel("退出醒屏")
        }
        .buttonStyle(.plain)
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
                    Text(source == .battery ? "电池供电" : "已接电源")
                    if let percent = monitor.live?.percent { Text("\(percent)%").monospacedDigit() }
                } else {
                    Text("当前电源方案")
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
                        Button(preset.rawValue) { monitor.select(preset) }
                    }
                } label: {
                    Label("快捷方案", systemImage: "slider.horizontal.3")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(Preset.open.values.keys.contains { $0 != .saver && monitor.live?.values[$0] == nil })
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
            row("自动息屏", icon: "display") {
                ForEach(Supply.allCases, id: \.self) { source in duration(.display(source)) }
            }
            Divider()
            row("空闲睡眠", icon: "moon.zzz") {
                ForEach(Supply.allCases, id: \.self) { source in duration(.sleep(source)) }
            }
            Divider()
            row("自动屏保", icon: "photo") { duration(.saver) }
                .help("电池和接电共用当前用户的本机屏保时间")
            Divider()
            row("全局禁眠", icon: "laptopcomputer") {
                if let flag = monitor.value(.disableSleep) {
                    if monitor.draft.changes[.disableSleep] != nil {
                        Text(flag == 1 ? "待开启" : "待关闭")
                            .font(.caption).foregroundStyle(Color.accentColor)
                            .padding(.trailing, 8)
                    }
                    Toggle(
                        "全局禁眠",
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
                    Text("未知").foregroundStyle(.secondary).padding(.trailing, 8)
                }
            }
            .help("系统全局 SleepDisabled, 同时影响接电和电池模式")
            if monitor.value(.disableSleep) == 1 || monitor.live?.values[.disableSleep] == 1 {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text("合盖后仍可能运行, 放入包中前请关闭全局禁眠.")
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
        let selected = monitor.value(key)
        let pending = monitor.draft.changes[key] != nil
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
        .background(pending ? Color.accentColor.opacity(0.22) : .primary.opacity(0.055), in: .rect(cornerRadius: 7))
        .overlay {
            if pending {
                RoundedRectangle(cornerRadius: 7).stroke(Color.accentColor, lineWidth: 1)
            }
        }
        .help(pending ? "当前为 \(key.label(monitor.live?.values[key])), 应用后生效" : "选择时间")
        .frame(width: 94)
        .disabled(selected == nil && key != .saver)
    }

    private var actions: some View {
        VStack(spacing: 0) {
            row("临时常亮", icon: "timer") {
                if monitor.temporary.active {
                    if let end = monitor.temporary.end {
                        Text(timerInterval: Date()...max(Date(), end), countsDown: true)
                            .monospacedDigit()
                            .foregroundStyle(Color.accentColor)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 84)
                    }
                    Button("结束") { monitor.stopTemporary() }
                        .padding(.leading, 10)
                } else {
                    Menu("选择时长") {
                        ForEach([15, 30, 60, 240, 480, 0], id: \.self) { minutes in
                            Button(minutes == 0 ? "直到手动结束" : Setting.display(.battery).label(minutes)) {
                                monitor.startTemporary(minutes: minutes)
                            }
                        }
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
            }
            .help("临时阻止自动息屏和空闲睡眠, 不修改屏保或合盖设置")
            Divider()
            Button {
                showBlockers = true
            } label: {
                row("阻止睡眠的进程", icon: "list.bullet.rectangle") {
                    Text(monitor.live?.blockers.map { "\($0.count)" } ?? "未知")
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption.bold()).foregroundStyle(.tertiary).padding(.leading, 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .grouped()
        .disabled(monitor.saving)
    }

    @ViewBuilder private var status: some View {
        if let error = monitor.readError {
            Text(error).font(.caption).foregroundStyle(.red)
        } else if monitor.conflict {
            Text("系统设置已变更, 请撤销后重新选择.").font(.caption).foregroundStyle(.orange)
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
        if !monitor.draft.isEmpty {
            HStack {
                Text(monitor.saving ? "正在应用..." : "\(monitor.draft.changes.count) 项待应用")
                    .font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("撤销") { monitor.discard() }
                Button("应用") {
                    if monitor.draft.changes[.disableSleep]?.target == 1 {
                        confirmDisable = true
                    } else {
                        monitor.save()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!monitor.canEdit || monitor.conflict)
            }
            .disabled(monitor.saving)
        }
    }

    private var blockers: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("阻止睡眠的进程").font(.headline)
            Text("以下进程正在请求 macOS 保持唤醒.").font(.callout).foregroundStyle(.secondary)
            if let list = monitor.live?.blockers, monitor.readError == nil {
                if list.isEmpty { Text("当前没有相关进程.") }
                ScrollView {
                    ForEach(list) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name).fontWeight(.medium).lineLimit(1)
                                Text("PID \(String(item.pid))").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(item.kinds.joined(separator: " / ")).font(.callout)
                        }
                        .padding(.vertical, 10)
                        .grouped()
                    }
                }
            } else {
                Text("暂时无法读取进程, 请刷新后重试.").foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 360, maxHeight: 360, alignment: .topLeading)
    }
}

extension View {
    fileprivate func grouped() -> some View {
        self.padding(.horizontal, 13)
            .background(.background.opacity(0.62), in: .rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).stroke(.primary.opacity(0.07), lineWidth: 1) }
    }
}
