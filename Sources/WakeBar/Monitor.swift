import Foundation
import PowerIPC
import ServiceManagement

@MainActor
final class Monitor: ObservableObject {
    private let system: PowerSystem
    private var updates: LiveUpdates?
    private var pending: Set<StateChange> = []
    private var timeout: Task<Void, Never>?
    private var reading = false
    private var sleepCheck: Task<Void, Never>?
    private var lastRestore: ContinuousClock.Instant?

    @Published private(set) var live: Snapshot?
    @Published private(set) var saving = false
    @Published private(set) var readError: String?
    @Published private(set) var temporary = TemporaryWake()
    @Published private(set) var powerStatus = PowerClient.service.status
    @Published private(set) var installation = PowerInstallation.Status.missing
    @Published private(set) var checkingService = false
    @Published var serviceGuideVisible = false
    @Published var serviceMessage: String?
    @Published private(set) var loginStatus = SMAppService.mainApp.status
    @Published var message: String?
    @Published var language = Language.selected {
        didSet {
            Language.selected = language
            message = nil
            refresh()
        }
    }

    var canEdit: Bool { live != nil && readError == nil && !saving }
    var offersInstallation: Bool { system.requiresAdministrator && Bundle.main.bundleIdentifier == PowerRequest.app }
    var requiresAdministrator: Bool { system.requiresAdministrator && installation != .ready }
    var powerEnabled: Bool { system.requiresAdministrator || powerStatus == .enabled }
    var maintainingSleepDisabled: Bool { sleepCheck != nil }

    init(system: PowerSystem = PowerSystem()) {
        self.system = system
    }

    func prepareService() {
        guard !system.requiresAdministrator, !saving,
            let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        else { return }
        if powerStatus == .notRegistered || powerStatus == .notFound { message = nil }
        saving = true
        Task {
            defer {
                updateServices()
                saving = false
                processChanges()
            }
            do {
                try await PowerClient.prepare(PowerClient.service, build: build)
            } catch {
                message = "\(error.localizedDescription) (\((error as NSError).code))"
            }
        }
    }

    func configureService(remove: Bool) {
        guard offersInstallation, !saving, !checkingService else { return }
        saving = true
        serviceMessage = nil
        Task {
            do {
                try await system.configureService(remove: remove)
            } catch {
                serviceMessage = error.localizedDescription
            }
            saving = false
            refresh()
        }
    }

    func updateServices() {
        powerStatus = PowerClient.service.status
        loginStatus = SMAppService.mainApp.status
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        message = nil
        let app = SMAppService.mainApp
        defer {
            updateServices()
            if enabled && loginStatus == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            }
        }
        do {
            if enabled {
                if app.status == .notRegistered || app.status == .notFound { try app.register() }
            } else {
                try app.unregister()
            }
        } catch {
            message = error.localizedDescription
        }
    }

    func watch() {
        guard updates == nil else { return }
        let observer = LiveUpdates { [weak self] change in
            self?.refresh(change)
        } onFailure: { [weak self] in
            self?.message = tr(
                "Some live updates are unavailable. Refresh manually or reopen the panel.",
                "部分状态无法自动更新, 请手动刷新或重新打开面板.",
                "一部の項目を自動更新できません. 手動で更新するか, パネルを開き直してください.")
        }
        updates = observer
        observer.start()
        refresh()
    }

    func pause() {
        updates?.stop()
        updates = nil
    }

    func refresh(_ change: StateChange = .settings) {
        pending.insert(change)
        processChanges()
    }

    private func processChanges() {
        guard !pending.isEmpty, !reading, !saving else { return }
        reading = true
        Task {
            var changes = pending
            pending.removeAll()
            defer {
                reading = false
                processChanges()
            }
            let refreshSettings = changes.contains(.settings)
            if refreshSettings { updateServices() }
            var connected = false
            if offersInstallation && (refreshSettings || changes.contains(.service)) {
                checkingService = true
                let status = await PowerInstallation.status()
                checkingService = false
                guard !saving else { return }
                connected = status == .ready && installation != .ready
                installation = status
                if status != .ready { maintainSleepDisabled(false) }
                if connected { changes.insert(.settings) }
            }
            changes.remove(.service)
            guard !changes.isEmpty else { return }
            do {
                let snapshot = try await system.refresh(readError == nil ? live : nil, changes: changes)
                if !saving && snapshot.date != live?.date {
                    if live == nil || connected, snapshot.values[.disableSleep] == 1 {
                        maintainSleepDisabled(true)
                    }
                    update(snapshot)
                    if refreshSettings { restoreSleepIfNeeded(snapshot) }
                }
            } catch {
                readError = error.localizedDescription
            }
        }
    }

    private func update(_ snapshot: Snapshot) {
        readError = nil
        live = snapshot
    }

    private func maintainSleepDisabled(_ enabled: Bool) {
        sleepCheck?.cancel()
        sleepCheck = nil
        lastRestore = nil
        guard enabled, !requiresAdministrator else { return }
        // 定期检查内核, 漏掉偏好通知时也能发现禁眠被关闭.
        sleepCheck = Task { [weak self, system] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
                guard let self else { return }
                if system.sleepDisabled() == false { refresh() }
            }
        }
    }

    private func restoreSleepIfNeeded(_ snapshot: Snapshot) {
        guard maintainingSleepDisabled, let flag = snapshot.values[.disableSleep],
            flag == 0 || snapshot.sleepMismatch
        else { return }
        let now = ContinuousClock.now
        if let lastRestore, now - lastRestore < .seconds(30) {
            maintainSleepDisabled(false)
            message = tr(
                "Another app keeps changing system sleep. Automatic recovery stopped.",
                "全局禁眠被反复修改, 已停止自动恢复. 请检查其他应用的防睡眠设置.",
                "スリープ設定が繰り返し変更されたため, 自動復元を停止しました.")
            return
        }
        lastRestore = now
        apply([.disableSleep: 1], restoring: true)
    }

    func edit(_ key: Setting, _ value: Int) {
        apply([key: value])
    }

    func apply(_ targets: Values, restoring: Bool = false) {
        guard canEdit, let live, !restoring || !requiresAdministrator else { return }
        if targets[.disableSleep] == 0 { maintainSleepDisabled(false) }
        saving = true
        message = nil
        let change = SettingsChange(targets: targets, original: live.values)
        Task {
            defer {
                saving = false
                processChanges()
            }
            do {
                update(try await system.apply(change, installed: installation == .ready))
                if !restoring && targets[.disableSleep] == 1 { maintainSleepDisabled(true) }
            } catch {
                if restoring { maintainSleepDisabled(false) }
                message = error.localizedDescription
                updateServices()
                if offersInstallation { refresh() }
                do {
                    update(try await system.read())
                } catch {
                    readError = error.localizedDescription
                }
            }
        }
    }

    func startTemporary(minutes: Int) {
        do {
            try temporary.start(seconds: minutes * 60)
            message = nil
            if minutes > 0 {
                timeout = Task {
                    do { try await Task.sleep(for: .seconds(minutes * 60)) } catch { return }
                    stopTemporary()
                }
            }
        } catch {
            message = error.localizedDescription
        }
    }

    func stopTemporary() {
        do {
            try temporary.stop()
            timeout?.cancel()
            timeout = nil
            message = nil
        } catch {
            message = error.localizedDescription
        }
    }
}
