import SwiftUI

@MainActor
final class AppUpdater: ObservableObject {
    enum State {
        case idle, checking, unavailable
        case checked(AppRelease)
        case downloading
        case saved(URL, UpdateSource)
    }

    let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    @Published private(set) var state: State = .idle
    @Published private(set) var downloadError: String?
    @Published var preferred =
        UserDefaults.standard.string(forKey: "updateSource").flatMap(UpdateSource.init)
        ?? UpdateSource.regionalDefault
    {
        didSet {
            UserDefaults.standard.set(preferred.rawValue, forKey: "updateSource")
            check()
        }
    }
    private var downloadTask: Task<Void, Never>?
    private let client = UpdateClient()

    var busy: Bool {
        switch state {
        case .checking, .downloading: true
        default: false
        }
    }

    func check() {
        guard !busy, let installed else { return }
        downloadError = nil
        state = .checking
        Task {
            do {
                state = .checked(try await client.check(installed: installed, preferred: preferred))
            } catch {
                state = .unavailable
            }
        }
    }

    func download() {
        guard case .checked(let release) = state, release.isNewer else { return }
        downloadError = nil
        state = .downloading
        downloadTask = Task {
            defer { downloadTask = nil }
            do {
                let (file, source) = try await client.download(release, preferred: preferred, to: .downloadsDirectory)
                state = .saved(file, source)
                NSWorkspace.shared.activateFileViewerSelecting([file])
                return
            } catch is CancellationError {
            } catch UpdateError.checksum {
                downloadError = tr(
                    "SHA-256 mismatch. The file was discarded.", "SHA-256 校验失败, 已丢弃文件.",
                    "SHA-256 が一致しないためファイルを破棄しました.")
            } catch CocoaError.fileWriteFileExists {
                downloadError = tr(
                    "Move the existing ZIP out of Downloads and retry.", "下载文件夹中已有同名 ZIP, 请移走后重试.",
                    "ダウンロード内の同名 ZIP を移動してから再試行してください.")
            } catch {
                downloadError = error.localizedDescription
            }
            state = .checked(release)
        }
    }

    func cancelDownload() { downloadTask?.cancel() }
}

struct UpdatePanel: View {
    @ObservedObject var updater: AppUpdater
    let language: Language
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable().frame(width: 40, height: 40).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(language.text("Software Update", "软件更新", "ソフトウェア更新")).font(.headline)
                    if let version = updater.installed {
                        Text("WakeBar \(version)").foregroundStyle(.secondary)
                    } else {
                        Text(tr("Unknown app version", "无法读取应用版本", "バージョンを取得できません"))
                    }
                }
                Spacer()
                Button(tr("Check again", "重新检查", "再確認")) { updater.check() }
                    .disabled(updater.busy || updater.installed == nil)
            }
            Picker(tr("Prefer", "优先来源", "優先する配信元"), selection: $updater.preferred) {
                ForEach(UpdateSource.allCases, id: \.self) { source in
                    Text(source.rawValue).tag(source)
                }
            }
            .pickerStyle(.segmented)
            .disabled(updater.busy)
            Divider()
            switch updater.state {
            case .idle, .unavailable:
                Text(tr("Unable to check for updates.", "无法检查更新, 请稍后重试.", "更新を確認できません."))
                Link(tr("Open GitHub Releases", "打开 GitHub 发布页", "GitHub リリースを開く"), destination: AppRelease.releases)
            case .checking:
                ProgressView(tr("Checking for updates…", "正在检查更新...", "更新を確認中..."))
                    .controlSize(.small)
            case .checked(let release):
                result(release)
            case .downloading:
                HStack {
                    ProgressView(tr("Downloading and verifying…", "正在下载并校验...", "ダウンロードして検証中..."))
                        .controlSize(.small)
                    Spacer()
                    Button(tr("Cancel", "取消", "キャンセル")) { updater.cancelDownload() }
                }
            case .saved(let file, let source):
                Label("\(source.rawValue) · SHA-256", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                Text(installInstructions)
                Button(tr("Show in Finder", "在访达中显示", "Finder で表示")) {
                    NSWorkspace.shared.activateFileViewerSelecting([file])
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var installInstructions: String {
        tr(
            "Quit WakeBar, unzip the download and replace WakeBar in Applications.",
            "下载完成后, 退出 WakeBar, 解压 ZIP 并替换应用程序文件夹中的旧版.",
            "WakeBar を終了し, ZIP を展開してアプリケーション内の WakeBar を置き換えてください.")
    }

    @ViewBuilder private func result(_ release: AppRelease) -> some View {
        let version = release.version
        if release.source == .cdn {
            Text(
                tr(
                    "GitHub unavailable. The CDN may be out of date.", "暂时无法连接 GitHub, CDN 缓存可能有延迟.",
                    "GitHub に接続できません. CDN の情報は古い場合があります.")
            ).font(.callout).foregroundStyle(.secondary)
        }
        HStack {
            if release.isNewer {
                Text(tr("WakeBar \(version) available", "发现新版本 \(version)", "WakeBar \(version) が利用可能です"))
                    .font(.headline)
            } else if release.source == .cdn {
                Text("jsDelivr CDN · \(version)")
            } else {
                Text(tr("WakeBar is up to date.", "已是最新版本.", "最新バージョンです."))
            }
            Spacer()
            Link(tr("Release notes", "更新日志", "リリースノート"), destination: release.notes)
        }
        if release.isNewer {
            Text(installInstructions).font(.callout).foregroundStyle(.secondary)
            if let error = updater.downloadError { Text(error).font(.callout).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button(tr("Later", "稍后再说", "後で"), action: dismiss)
                Button(tr("Download update", "下载更新", "更新をダウンロード")) { updater.download() }
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}
