import Foundation
import IOKit.ps
import IOKit.pwr_mgt
import PowerIPC

enum Supply: String, CaseIterable, Codable {
    case battery = "Battery Power"
    case adapter = "AC Power"

    var label: String { self == .battery ? tr("Battery", "电池", "バッテリー") : tr("Power", "接电", "電源接続時") }
}

enum Setting: Hashable {
    case display(Supply)
    case sleep(Supply)
    case saver(Supply)
    case disableSleep

    var isSaver: Bool {
        if case .saver = self { return true }
        return false
    }

    var options: [Int] {
        switch self {
        case .disableSleep: [0, 1]
        case .saver: [0, 1, 2, 5, 10, 15, 20, 30, 45, 60, 120].map { $0 * 60 }
        default: PowerRequest.minutes
        }
    }

    func label(_ value: Int?) -> String {
        guard let value else { return isSaver ? tr("Not set", "未设置", "未設定") : tr("Unknown", "未知", "不明") }
        if value == 0 { return isSaver ? tr("Off", "关闭", "オフ") : tr("Never", "永不", "しない") }
        if isSaver && value % 60 != 0 { return tr("\(value) sec", "\(value) 秒", "\(value)秒") }
        let minutes = isSaver ? value / 60 : value
        return minutes % 60 == 0
            ? tr("\(minutes / 60) hr", "\(minutes / 60) 小时", "\(minutes / 60)時間")
            : tr("\(minutes) min", "\(minutes) 分钟", "\(minutes)分")
    }
}

typealias Values = [Setting: Int]

enum Preset: CaseIterable {
    case balanced, open, always

    var label: String {
        switch self {
        case .balanced: tr("Stay awake on power, save battery", "接电常亮, 电池节能", "電源接続時は常時オン, バッテリーでは省電力")
        case .open: tr("Stay awake with lid open", "开盖常亮", "蓋を開けている間は常時オン")
        case .always: tr("Always on, disable system sleep", "持续运行, 全局禁眠", "常時オン, スリープを無効にする")
        }
    }

    var values: Values {
        [
            .display(.battery): self == .balanced ? 5 : 0,
            .sleep(.battery): self == .balanced ? 15 : 0,
            .display(.adapter): 0, .sleep(.adapter): 0,
            .saver(.battery): 0, .saver(.adapter): 0, .disableSleep: self == .always ? 1 : 0,
        ]
    }
}

struct PowerError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct SettingsChange {
    let targets: Values
    let original: Values

    func request(against current: Values) throws -> PowerRequest {
        var request = PowerRequest()
        for (key, value) in targets {
            guard key.options.contains(value), current[key] != nil || key.isSaver else {
                throw PowerError(
                    tr("Setting unavailable. Refresh and try again.", "设置不可用, 请刷新后重试.", "設定を利用できません. 更新してからやり直してください."))
            }
            if current[key] == value { continue }
            guard current[key] == original[key] else {
                throw PowerError(
                    tr(
                        "Settings changed elsewhere. Please try again.", "设置已在别处修改, 请重新选择.",
                        "ほかのアプリで設定が変更されました. もう一度選択してください."))
            }
            switch key {
            case .display(.battery): request.batteryDisplay = value
            case .display(.adapter): request.adapterDisplay = value
            case .sleep(.battery): request.batterySleep = value
            case .sleep(.adapter): request.adapterSleep = value
            case .disableSleep: request.disableSleep = value == 1
            case .saver: break
            }
        }
        return request
    }
}

struct Blocker: Equatable, Identifiable {
    struct Request: Equatable {
        let kind: String
        let reason: String?
        let details: String?
        let started: Date?
        let timeout: TimeInterval?

        init(kind: String, assertion: [String: Any]) {
            func text(_ key: String) -> String? {
                guard let value = assertion[key] as? String else { return nil }
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : trimmed
            }

            self.kind = kind
            let name = text(kIOPMAssertionNameKey)
            let description = text(kIOPMAssertionHumanReadableReasonKey)
            let detail = text(kIOPMAssertionDetailsKey)
            let reason = description ?? name ?? detail
            self.reason = reason
            details = detail != reason ? detail : nil
            // IOKit does not include the start date for every assertion.
            started = assertion["AssertStartWhen"] as? Date
            let seconds = (assertion[kIOPMAssertionTimeoutKey] as? NSNumber)?.doubleValue
            timeout = seconds.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        }
    }

    let pid: Int
    let name: String
    let requests: [Request]
    var id: Int { pid }

    static let types = [
        kIOPMAssertPreventUserIdleDisplaySleep as String,
        kIOPMAssertPreventUserIdleSystemSleep as String,
        kIOPMAssertionTypePreventSystemSleep as String,
    ]

    static func current() -> [Blocker]? {
        var result: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&result) == kIOReturnSuccess,
            let entries = result?.takeRetainedValue() as? [NSNumber: [[String: Any]]]
        else { return nil }
        return parse(entries)
    }

    static func parse(_ entries: [NSNumber: [[String: Any]]]) -> [Blocker] {
        let labels = [
            tr("Display sleep", "自动息屏", "画面をオフ"),
            tr("Idle sleep", "空闲睡眠", "自動スリープ"),
            tr("System sleep", "系统睡眠", "システムスリープ"),
        ]
        return entries.compactMap { pid, assertions in
            let requests = zip(types, labels).flatMap { type, label in
                assertions.compactMap { assertion -> Request? in
                    guard assertion[kIOPMAssertionLevelKey as String] as? Int != 0,
                        assertion[kIOPMAssertionTypeKey as String] as? String == type
                    else { return nil }
                    return Request(kind: label, assertion: assertion)
                }
            }
            guard !requests.isEmpty else { return nil }
            let name = assertions.first?["Process Name"] as? String ?? "PID \(pid)"
            return Blocker(pid: pid.intValue, name: name, requests: requests)
        }.sorted { $0.pid < $1.pid }
    }
}

struct PowerSource: Equatable {
    let source: Supply?
    let percent: Int?

    static func current() -> PowerSource {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
            return PowerSource(source: nil, percent: nil)
        }
        let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue()
        let source = type.flatMap { Supply(rawValue: $0 as String) }
        let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] ?? []
        for item in sources {
            guard let details = IOPSGetPowerSourceDescription(info, item)?.takeUnretainedValue() as? [String: Any],
                details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                let level = details[kIOPSCurrentCapacityKey] as? Int,
                let max = details[kIOPSMaxCapacityKey] as? Int, max > 0
            else { continue }
            return PowerSource(source: source, percent: level * 100 / max)
        }
        return PowerSource(source: source, percent: nil)
    }
}

struct Snapshot {
    var values: Values
    var power: PowerSource
    var blockers: [Blocker]?
    var kernelSleepDisabled: Bool?
    var date = Date()
    var source: Supply? { power.source }
    var percent: Int? { power.percent }

    var sleepMismatch: Bool {
        guard let flag = values[.disableSleep], let kernelSleepDisabled else { return false }
        return (flag == 1) != kernelSleepDisabled
    }

    init(custom: String, live: String, power: PowerSource, blockers: [Blocker]?) throws {
        var parsed: Values = [:]
        var section: Supply?
        for line in custom.components(separatedBy: .newlines) {
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.hasSuffix(":") {
                section = Supply(rawValue: String(text.dropLast()))
                continue
            }
            let fields = text.split(whereSeparator: \.isWhitespace)
            guard let section, fields.count >= 2, let number = Int(fields[1]), number >= 0 else { continue }
            if fields[0] == "displaysleep" { parsed[.display(section)] = number }
            if fields[0] == "sleep" { parsed[.sleep(section)] = number }
        }
        guard !parsed.isEmpty else {
            throw PowerError(
                tr(
                    "Could not read power settings. Refresh to retry.", "无法读取电源方案, 请刷新后重试.",
                    "電源設定を読み込めません. もう一度更新してください."))
        }
        for line in live.split(separator: "\n") {
            let fields = line.split(whereSeparator: \.isWhitespace)
            if fields.count >= 2, fields[0] == "SleepDisabled", let flag = Int(fields[1]), (0...1).contains(flag) {
                parsed[.disableSleep] = flag
            }
        }
        values = parsed
        self.power = power
        self.blockers = blockers
    }
}
