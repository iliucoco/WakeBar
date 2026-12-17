import SwiftUI

struct BlockerList: View {
    let items: [Blocker]?
    let language: Language

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(language.text("Processes blocking sleep", "阻止睡眠的进程", "スリープを妨げているプロセス"))
                .font(.headline)
            if let items {
                if items.isEmpty {
                    Text(language.text("No active requests.", "当前没有相关进程.", "該当するプロセスはありません."))
                } else {
                    let count = items.reduce(0) { $0 + $1.requests.count }
                    let processes = items.count == 1 ? "1 process" : "\(items.count) processes"
                    let requests = count == 1 ? "1 active request" : "\(count) active requests"
                    Text(
                        language.text(
                            "\(processes) · \(requests)",
                            "\(items.count) 个进程共发出 \(count) 项保持唤醒请求",
                            "\(items.count) 個のプロセスから \(count) 件のスリープ防止要求")
                    ).font(.callout).foregroundStyle(.secondary)
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(items) { item in
                                card(item)
                            }
                        }
                    }
                }
            } else {
                Text(
                    language.text(
                        "Could not load processes. Refresh to retry.", "暂时无法读取进程, 请刷新后重试.",
                        "プロセスを取得できません. もう一度更新してください.")
                ).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 360, maxHeight: 360, alignment: .topLeading)
    }

    private func card(_ item: Blocker) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(item.requests.indices, id: \.self) { index in
                let request = item.requests[index]
                if index > 0 { Divider().padding(.vertical, 3) }
                HStack(spacing: 7) {
                    if index == 0 {
                        Text(item.name).fontWeight(.semibold).lineLimit(1).help(item.name)
                        Text("PID \(String(item.pid))").font(.caption).foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                    }
                    Text(request.kind)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.11), in: Capsule())
                        .fixedSize()
                }
                if let reason = request.reason {
                    Text(localizedReason(reason, process: item.name))
                        .font(.callout).lineLimit(3).help(reason).textSelection(.enabled)
                }
                if let details = request.details {
                    Text(details).lineLimit(3).help(details).textSelection(.enabled)
                        .font(.caption).foregroundStyle(.secondary)
                }
                timing(request)
            }
        }
        .padding(.vertical, 10)
        .grouped()
    }

    @ViewBuilder private func timing(_ request: Blocker.Request) -> some View {
        if let start = request.started {
            HStack(spacing: 4) {
                Image(systemName: "clock")
                Text(language.text("Elapsed", "已持续", "経過"))
                Text(start, style: .timer).monospacedDigit()
                Spacer(minLength: 4)
                Text(language.text("Started", "开始于", "開始"))
                Text(
                    start.formatted(
                        date: Calendar.current.isDateInToday(start) ? .omitted : .abbreviated, time: .standard)
                )
                .fixedSize()
            }.font(.caption).foregroundStyle(.secondary)
        }
        if let seconds = request.timeout {
            let limit = Duration.seconds(seconds).formatted(.time(pattern: .hourMinuteSecond))
            Text(language.text("Timeout \(limit)", "超时设置 \(limit)", "タイムアウト \(limit)"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func localizedReason(_ reason: String, process: String) -> String {
        switch (process, reason) {
        case ("powerd", "Powerd - Prevent sleep while display is on"):
            language.text(
                "Keeping the Mac awake while the display is on", "屏幕亮着时, 系统会阻止空闲睡眠",
                "画面の点灯中は自動スリープを防止しています")
        case ("backupd", "Backup Job"):
            language.text("Backup in progress", "正在执行备份任务", "バックアップを実行中")
        default: reason
        }
    }
}
