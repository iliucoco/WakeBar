import Foundation
import IOKit.ps
import notify

enum StateChange {
    case settings, battery, assertions, service
}

@MainActor
final class LiveUpdates: NSObject {
    private let notifyChange: @MainActor (StateChange) -> Void
    private let failure: @MainActor () -> Void
    private var observations: [(UserDefaults, String)] = []
    private var batteryToken: Int32?
    private var stream: Process?
    private var reader: Task<Void, Never>?

    init(onChange: @escaping @MainActor (StateChange) -> Void, onFailure: @escaping @MainActor () -> Void) {
        notifyChange = onChange
        failure = onFailure
    }

    func start(saverDomain: String = "com.apple.screensaver") {
        observe(domain: saverDomain, keys: ["idleTime"])
        observe(domain: "com.apple.PowerManagement", keys: Supply.allCases.map(\.rawValue) + ["SystemPowerSettings"])

        var token: Int32 = 0
        if notify_register_dispatch(
            kIOPSNotifyAnyPowerSource, &token, .main,
            { [weak self] _ in
                self?.notifyChange(.battery)
            }) == NOTIFY_STATUS_OK
        {
            batteryToken = token
        } else {
            failure()
        }
        watchAssertions()
    }

    private func observe(domain: String, keys: [String]) {
        guard let preferences = UserDefaults(suiteName: domain) else { return failure() }
        for key in keys {
            preferences.addObserver(self, forKeyPath: key, options: [], context: nil)
            observations.append((preferences, key))
        }
    }

    nonisolated override func observeValue(
        forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?,
        context: UnsafeMutableRawPointer?
    ) {
        Task { @MainActor [weak self] in
            guard let self, !observations.isEmpty else { return }
            notifyChange(.settings)
        }
    }

    private func watchAssertions() {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["-g", "assertionslog"]
        process.environment = ["NSUnbufferedIO": "YES"]
        process.standardOutput = pipe
        do {
            try process.run()
        } catch {
            failure()
            return
        }
        stream = process
        // 日志只做触发信号, 进程列表始终从 IOKit 读取.
        reader = Task { [weak self] in
            do {
                for try await line in pipe.fileHandleForReading.bytes.lines {
                    guard !Task.isCancelled else { return }
                    if line.split(whereSeparator: \.isWhitespace).contains(where: { Blocker.types.contains(String($0)) }
                    ) {
                        self?.notifyChange(.assertions)
                    }
                }
            } catch {
                if process.isRunning { process.terminate() }
            }
            if !Task.isCancelled { self?.failure() }
        }
    }

    func stop() {
        for (preferences, key) in observations {
            preferences.removeObserver(self, forKeyPath: key)
        }
        observations.removeAll()
        if let batteryToken { notify_cancel(batteryToken) }
        batteryToken = nil
        reader?.cancel()
        reader = nil
        if let stream, stream.isRunning { stream.terminate() }
        stream = nil
    }
}
