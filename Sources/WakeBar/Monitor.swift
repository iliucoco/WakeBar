import Foundation
import ServiceManagement

@MainActor
final class Monitor: ObservableObject {
    private let system = PowerSystem()
    private var polling: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private var reading = false

    @Published private(set) var live: Snapshot?
    @Published private(set) var saving = false
    @Published private(set) var readError: String?
    @Published private(set) var temporary = TemporaryWake()
    @Published private(set) var powerStatus = PowerClient.service.status
    @Published private(set) var loginStatus = SMAppService.mainApp.status
    @Published var message: String?
    @Published var language = Language.selected {
        didSet {
            Language.selected = language
            message = nil
            Task { await refresh() }
        }
    }

    var canEdit: Bool { live != nil && readError == nil && !saving }
    var powerEnabled: Bool { PowerClient.hasSigningTeam && powerStatus == .enabled }

    func prepareService() {
        guard PowerClient.hasSigningTeam else { return }
        let service = PowerClient.service
        if service.status == .notRegistered || service.status == .notFound {
            message = nil
            do {
                try service.register()
            } catch {
                if service.status != .requiresApproval && service.status != .enabled {
                    message = "\(error.localizedDescription) (\((error as NSError).code))"
                }
            }
        }
        updateServices()
    }

    func updateServices() {
        powerStatus = PowerClient.service.status
        loginStatus = SMAppService.mainApp.status
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        message = nil
        defer { updateServices() }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            message = error.localizedDescription
        }
    }

    func powerSourceChanged() {
        Task {
            do {
                let snapshot = try await system.read()
                if !saving { update(snapshot) }
            } catch { readError = error.localizedDescription }
        }
    }

    func watch() {
        polling?.cancel()
        polling = Task {
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    func pause() {
        polling?.cancel()
        polling = nil
    }

    func refresh() async {
        guard !reading, !saving else { return }
        updateServices()
        reading = true
        defer { reading = false }
        do {
            let snapshot = try await system.read()
            if !saving { update(snapshot) }
        } catch {
            readError = error.localizedDescription
        }
    }

    private func update(_ snapshot: Snapshot) {
        readError = nil
        live = snapshot
    }

    func edit(_ key: Setting, _ value: Int) {
        apply([key: value])
    }

    func apply(_ targets: Values) {
        guard canEdit, let live else { return }
        saving = true
        message = nil
        let change = SettingsChange(targets: targets, original: live.values)
        Task {
            defer { saving = false }
            do {
                update(try await system.apply(change))
            } catch {
                message = error.localizedDescription
                updateServices()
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
