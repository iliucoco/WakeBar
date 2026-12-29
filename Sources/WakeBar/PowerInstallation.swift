import CryptoKit
import Foundation
import PowerIPC
import ServiceManagement

enum PowerInstallation {
    enum Status: Equatable {
        case missing, ready, needsApproval, checkSecurity, needsUpdate, unavailable

        var waitingForApproval: Bool { self == .needsApproval || self == .checkSecurity }

        var label: String {
            switch self {
            case .missing: tr("Not installed", "未安装", "未インストール")
            case .ready: tr("Enabled", "已启用", "有効")
            case .needsApproval: tr("Approval required", "待批准", "承認待ち")
            case .checkSecurity: tr("Check Privacy & Security", "请检查安全提示", "セキュリティを確認")
            case .needsUpdate: tr("Update required", "待更新", "更新が必要")
            case .unavailable: tr("Unavailable", "不可用", "利用不可")
            }
        }
    }

    static let appPath = "/Applications/WakeBar.app"
    static let label = PowerRequest.installedService
    static let executable = "/Library/PrivilegedHelperTools/" + label
    static let plist = "/Library/LaunchDaemons/" + label + ".plist"
    static var inApplications: Bool { Bundle.main.bundlePath == appPath }

    static func status() async -> Status {
        let file = URL(fileURLWithPath: plist)
        guard FileManager.default.fileExists(atPath: plist) else {
            return FileManager.default.fileExists(atPath: executable) ? .unavailable : .missing
        }
        guard let hash = try? PowerRequest.currentHash(), let data = try? Data(contentsOf: file),
            let job = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
            job["ProgramArguments"] as? [String] == [executable, "--installed", hash]
        else { return .needsUpdate }
        if SMAppService.statusForLegacyPlist(at: file) == .requiresApproval { return .needsApproval }
        do {
            let reply = try await PowerClient.probeInstalled()
            return connectionStatus(
                reply: reply, helper: URL(fileURLWithPath: executable),
                digest: Bundle.main.infoDictionary?["PowerServiceSHA256"] as? String)
        } catch {
            return .unavailable
        }
    }

    static func connectionStatus(reply: Bool?, helper: URL, digest: String?) -> Status {
        if let reply { return reply ? .ready : .unavailable }
        // 授权后隔离属性仍可能保留. 只有无回复且服务与此构建一致时才提示检查系统安全警告.
        guard let digest, let values = try? helper.resourceValues(forKeys: [.quarantinePropertiesKey]),
            values.quarantineProperties != nil, let data = try? Data(contentsOf: helper),
            SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == digest
        else { return .unavailable }
        return .checkSecurity
    }

    private static let stop = """
        if /bin/launchctl print system/\(label) >/dev/null 2>&1; then
            /bin/launchctl bootout system/\(label)
        fi
        """

    static let uninstall = """
        set -eu
        \(stop)
        /bin/rm -f '\(plist)' '\(executable)'
        """

    static func jobData(hash: String) throws -> Data {
        _ = try PowerRequest.pinnedRequirement(for: PowerRequest.app, hash: hash)
        let job: [String: Any] = [
            "Label": label,
            "ProgramArguments": [executable, "--installed", hash],
            "MachServices": [label: true],
            "AssociatedBundleIdentifiers": [PowerRequest.app],
        ]
        return try PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0)
    }

    static func install(hash: String, digest: String) throws -> String {
        guard digest.wholeMatch(of: /[0-9a-f]{64}/) != nil else { throw CocoaError(.executableNotLoadable) }
        let data = try jobData(hash: hash)
        // 先复制到管理员独占的临时目录, 比对构建时封入应用的摘要后再替换旧服务.
        return """
            set -eu
            umask 077
            /bin/mkdir -p -m 755 /Library/PrivilegedHelperTools
            tmp=$(/usr/bin/mktemp -d /Library/PrivilegedHelperTools/.WakeBar.XXXXXXXX)
            trap '/bin/rm -f "$tmp/helper" "$tmp/job"; /bin/rmdir "$tmp"' EXIT
            /usr/bin/install -o root -g wheel -m 755 '\(appPath)/Contents/MacOS/PowerService' "$tmp/helper"
            actual=$(/usr/bin/shasum -a 256 "$tmp/helper")
            [ "${actual%% *}" = '\(digest)' ]
            /usr/bin/codesign --verify --strict "$tmp/helper"
            /usr/bin/printf '%s' '\(data.base64EncodedString())' | /usr/bin/base64 -D > "$tmp/job"
            /usr/bin/plutil -lint "$tmp/job"
            /usr/sbin/chown root:wheel "$tmp/job"
            /bin/chmod 644 "$tmp/job"
            \(stop)
            /bin/mv -f "$tmp/helper" '\(executable)'
            /bin/mv -f "$tmp/job" '\(plist)'
            /bin/launchctl bootstrap system '\(plist)'
            """
    }
}
