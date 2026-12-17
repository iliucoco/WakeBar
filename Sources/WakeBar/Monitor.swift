import Foundation

@MainActor
final class Monitor: ObservableObject {
    private let system = PowerSystem()
    private var polling: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private var reading = false

    @Published private(set) var live: Snapshot?
    @Published private(set) var draft = Draft()
    @Published private(set) var saving = false
    @Published private(set) var readError: String?
    @Published private(set) var temporary = TemporaryWake()
    @Published var message: String?

    var canEdit: Bool { live != nil && readError == nil && !saving }
    var conflict: Bool { live.map { draft.conflicts(with: $0.values) } ?? false }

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
        draft.reconcile(with: snapshot.values)
    }

    func value(_ key: Setting) -> Int? {
        draft.changes[key]?.target ?? live?.values[key]
    }

    func edit(_ key: Setting, _ value: Int) {
        guard canEdit, let live else { return }
        message = nil
        draft.set(key, to: value, current: live.values)
    }

    func select(_ preset: Preset) {
        discard()
        for (key, value) in preset.values { edit(key, value) }
        if draft.isEmpty { message = "已在使用此方案." }
    }

    func discard() {
        draft = Draft()
        message = nil
    }

    func save() {
        guard canEdit, !draft.isEmpty, !conflict else { return }
        saving = true
        message = nil
        Task {
            do {
                let verified = try await system.apply(draft)
                update(verified)
                message = "已应用并核对系统设置."
            } catch {
                message = error.localizedDescription
                do {
                    update(try await system.read())
                } catch {
                    readError = error.localizedDescription
                }
            }
            saving = false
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
