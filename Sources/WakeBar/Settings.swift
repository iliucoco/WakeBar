import Foundation
import PowerIPC

enum Supply: String, CaseIterable, Codable {
    case battery = "Battery Power"
    case adapter = "AC Power"

    var label: String { self == .battery ? tr("Battery", "电池") : tr("Power", "接电") }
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
        guard let value else { return isSaver ? tr("Not set", "未设置") : tr("Unknown", "未知") }
        if value == 0 { return isSaver ? tr("Off", "关闭") : tr("Never", "永不") }
        if isSaver && value % 60 != 0 { return tr("\(value) sec", "\(value) 秒") }
        let minutes = isSaver ? value / 60 : value
        return minutes % 60 == 0
            ? tr("\(minutes / 60) hr", "\(minutes / 60) 小时")
            : tr("\(minutes) min", "\(minutes) 分钟")
    }
}

typealias Values = [Setting: Int]

enum Preset: CaseIterable {
    case balanced, open, always

    var label: String {
        switch self {
        case .balanced: tr("Stay awake on power, save battery", "接电常亮, 电池节能")
        case .open: tr("Stay awake with lid open", "开盖常亮")
        case .always: tr("Always on, disable system sleep", "持续运行, 全局禁眠")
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
                throw PowerError(tr("Setting unavailable. Refresh and try again.", "设置不可用, 请刷新后重试."))
            }
            if current[key] == value { continue }
            guard current[key] == original[key] else {
                throw PowerError(tr("Settings changed elsewhere. Please try again.", "设置已在别处修改, 请重新选择."))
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
    let pid: Int
    let name: String
    var kinds: [String]
    var id: Int { pid }

    static func parse(_ output: String) -> [Blocker] {
        let types = [
            "PreventUserIdleDisplaySleep": tr("Display sleep", "自动息屏"),
            "PreventUserIdleSystemSleep": tr("Idle sleep", "空闲睡眠"),
            "PreventSystemSleep": tr("System sleep", "系统睡眠"),
        ]
        var result: [Blocker] = []
        for line in output.components(separatedBy: .newlines) {
            let parts = line.trimmingCharacters(in: .whitespaces).components(separatedBy: "): [")
            guard parts.count >= 2, parts[0].hasPrefix("pid "),
                let start = parts[0].firstIndex(of: "("),
                let pid = Int(parts[0][parts[0].index(parts[0].startIndex, offsetBy: 4)..<start])
            else { continue }
            let fields = parts[1].split(whereSeparator: \.isWhitespace)
            guard fields.count >= 3, let kind = types[String(fields[2])] else { continue }
            if let index = result.firstIndex(where: { $0.pid == pid }) {
                if !result[index].kinds.contains(kind) { result[index].kinds.append(kind) }
            } else {
                let name = String(parts[0][parts[0].index(after: start)...])
                result.append(Blocker(pid: pid, name: name, kinds: [kind]))
            }
        }
        return result
    }
}

struct Snapshot {
    var values: Values
    let source: Supply?
    let percent: Int?
    let blockers: [Blocker]?
    let date = Date()

    init(custom: String, live: String, battery: String, assertions: String?) throws {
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
            throw PowerError(tr("Could not read power settings. Refresh to retry.", "无法读取电源方案, 请刷新后重试."))
        }
        for line in live.split(separator: "\n") {
            let fields = line.split(whereSeparator: \.isWhitespace)
            if fields.count >= 2, fields[0] == "SleepDisabled", let flag = Int(fields[1]), (0...1).contains(flag) {
                parsed[.disableSleep] = flag
            }
        }
        values = parsed
        source = Supply.allCases.first { battery.contains("'\($0.rawValue)'") }
        percent = battery.split(whereSeparator: \.isWhitespace)
            .first(where: { $0.hasSuffix("%;") }).flatMap { Int($0.dropLast(2)) }
        blockers = assertions.map(Blocker.parse)
    }
}
