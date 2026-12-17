import Foundation

enum Supply: String, CaseIterable {
    case battery = "Battery Power"
    case adapter = "AC Power"

    var flag: String { self == .battery ? "-b" : "-c" }
    var label: String { self == .battery ? "电池" : "接电" }
}

enum Setting: Hashable {
    case display(Supply)
    case sleep(Supply)
    case saver
    case disableSleep

    var options: [Int] {
        switch self {
        case .disableSleep: [0, 1]
        case .saver: [0, 1, 2, 5, 10, 15, 20, 30, 45, 60, 120].map { $0 * 60 }
        default: [0, 1, 2, 3, 5, 10, 15, 20, 30, 45, 60, 90, 120, 180, 240, 480]
        }
    }

    func label(_ value: Int?) -> String {
        guard let value else { return self == .saver ? "未设置" : "未知" }
        if self == .disableSleep { return value == 1 ? "已开启" : "已关闭" }
        if value == 0 { return self == .saver ? "关闭" : "永不" }
        if self == .saver && value % 60 != 0 { return "\(value) 秒" }
        let minutes = self == .saver ? value / 60 : value
        return minutes % 60 == 0 ? "\(minutes / 60) 小时" : "\(minutes) 分钟"
    }
}

typealias Values = [Setting: Int]

enum Preset: String, CaseIterable {
    case balanced = "接电常亮, 电池节能"
    case open = "开盖常亮"
    case always = "持续运行, 全局禁眠"

    var values: Values {
        [
            .display(.battery): self == .balanced ? 5 : 0,
            .sleep(.battery): self == .balanced ? 15 : 0,
            .display(.adapter): 0, .sleep(.adapter): 0,
            .saver: 0, .disableSleep: self == .always ? 1 : 0,
        ]
    }
}

struct PowerError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct Draft {
    struct Change {
        let original: Int?
        let target: Int
    }

    private(set) var changes: [Setting: Change] = [:]
    var isEmpty: Bool { changes.isEmpty }

    mutating func set(_ key: Setting, to value: Int, current: Values) {
        if current[key] == value {
            changes[key] = nil
        } else {
            changes[key] = Change(original: current[key], target: value)
        }
    }

    mutating func reconcile(with current: Values) {
        changes = changes.filter { current[$0.key] != $0.value.target }
    }

    func conflicts(with current: Values) -> Bool {
        changes.contains { key, change in
            current[key] != change.original && current[key] != change.target
        }
    }

    func commands(against current: Values) throws -> [String] {
        guard !conflicts(with: current) else {
            throw PowerError("系统设置已变化, 请撤销后重新选择.")
        }
        for (key, change) in changes {
            guard key.options.contains(change.target), current[key] != nil || key == .saver else {
                throw PowerError("设置不可用, 请刷新后重试.")
            }
        }

        var commands: [String] = []
        for source in Supply.allCases {
            var fields: [String] = []
            for (key, name) in [(Setting.display(source), "displaysleep"), (.sleep(source), "sleep")] {
                if let value = changes[key]?.target, current[key] != value {
                    fields.append("\(name) \(value)")
                }
            }
            if !fields.isEmpty {
                commands.append("/usr/bin/pmset \(source.flag) " + fields.joined(separator: " "))
            }
        }
        if let value = changes[.disableSleep]?.target, current[.disableSleep] != value {
            commands.append("/usr/bin/pmset -a disablesleep \(value)")
        }
        return commands
    }
}

struct Blocker: Equatable, Identifiable {
    let pid: Int
    let name: String
    var kinds: [String]
    var id: Int { pid }

    static func parse(_ output: String) -> [Blocker] {
        let types = [
            "PreventUserIdleDisplaySleep": "自动息屏",
            "PreventUserIdleSystemSleep": "空闲睡眠",
            "PreventSystemSleep": "系统睡眠",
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
    let values: Values
    let source: Supply?
    let percent: Int?
    let blockers: [Blocker]?
    let date = Date()

    init(custom: String, live: String, battery: String, saverSeconds: Int?, assertions: String?) throws {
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
        guard !parsed.isEmpty else { throw PowerError("无法读取电源方案, 请刷新后重试.") }
        for line in live.split(separator: "\n") {
            let fields = line.split(whereSeparator: \.isWhitespace)
            if fields.count >= 2, fields[0] == "SleepDisabled", let flag = Int(fields[1]), (0...1).contains(flag) {
                parsed[.disableSleep] = flag
            }
        }
        parsed[.saver] = saverSeconds
        values = parsed
        source = Supply.allCases.first { battery.contains("'\($0.rawValue)'") }
        percent = battery.split(whereSeparator: \.isWhitespace)
            .first(where: { $0.hasSuffix("%;") }).flatMap { Int($0.dropLast(2)) }
        blockers = assertions.map(Blocker.parse)
    }
}
