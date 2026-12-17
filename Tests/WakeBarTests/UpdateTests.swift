import Foundation
import Testing
import os

@testable import WakeBar

private let package = Data("abc".utf8)
private let digest = "sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"

private func manifest(
    _ tag: String = "V0.1.10", draft: Bool = false, prerelease: Bool = false,
    suffix: String = "universal", host: String = "github.com", hash: String = digest
) -> Data {
    let version = tag.hasPrefix("v") || tag.hasPrefix("V") ? String(tag.dropFirst()) : tag
    let name = "WakeBar-\(version)-macOS-\(suffix).zip"
    return Data(
        """
        {"tag_name":"\(tag)","draft":\(draft),"prerelease":\(prerelease),"assets":[
          {"name":"SHA256SUMS","browser_download_url":"https://github.com/example/SHA256SUMS"},
          {"name":"\(name)","digest":"\(hash)",
           "browser_download_url":"https://\(host)/iliucoco/WakeBar/releases/download/\(tag)/\(name)"}
        ]}
        """.utf8)
}

@Test func compareNumericReleaseVersions() throws {
    for tag in ["V0.1.10", "v0.1.10", "0.1.10"] {
        let release = try AppRelease(data: manifest(tag), installed: "0.1.9", source: .github)
        #expect(release.isNewer)
        #expect(release.version == "0.1.10")
        #expect(release.notes.absoluteString == "https://github.com/iliucoco/WakeBar/releases/tag/\(tag)")
        #expect(
            release.original.absoluteString
                == "https://github.com/iliucoco/WakeBar/releases/download/\(tag)/WakeBar-0.1.10-macOS-universal.zip")
    }
    for installed in ["0.1.10", "0.2.0", "1.0.0"] {
        let release = try AppRelease(data: manifest(), installed: installed, source: .cdn)
        #expect(!release.isNewer)
    }
}

@Test func rejectUnofficialOrIncompleteUpdates() {
    for data in [
        manifest("V0.1.11-beta"), manifest("v1..2"), manifest("../1.2.3"), manifest("1.2.-3"),
        manifest(draft: true), manifest(prerelease: true), manifest(suffix: "universal-preview"),
        manifest(host: "example.com"), manifest(hash: "sha256:abc"),
    ] {
        #expect(throws: UpdateError.self) {
            try AppRelease(data: data, installed: "0.1.0", source: .github)
        }
    }
}

@Test func checkUsesLiveGitHubWithoutDownloading() async throws {
    let client = UpdateClient { request in
        #expect(request.cachePolicy == .reloadIgnoringLocalCacheData)
        switch request.url?.absoluteString {
        case "https://api.github.com/repos/iliucoco/WakeBar/releases/latest":
            return manifest()
        case "https://cdn.jsdelivr.net/gh/iliucoco/WakeBar@updates/latest.json":
            return manifest("V0.1.1")
        default:
            Issue.record("Checking must never request a ZIP")
            throw URLError(.badURL)
        }
    }
    for source in UpdateSource.allCases {
        let release = try await client.check(installed: "0.1.1", preferred: source)
        #expect(release.source == .github)
        #expect(release.version == "0.1.10")
    }
}

@Test func mirrorHandlesUnavailableGitHub() async throws {
    let client = UpdateClient { request in
        if request.url == UpdateSource.github.manifest { throw URLError(.timedOut) }
        #expect(request.url == UpdateSource.cdn.manifest)
        return manifest()
    }
    for source in UpdateSource.allCases {
        let release = try await client.check(installed: "0.1.9", preferred: source)
        #expect(release.source == .cdn)
        #expect(release.isNewer)
    }
    let offline = UpdateClient { _ in throw URLError(.notConnectedToInternet) }
    await #expect(throws: URLError.self) {
        try await offline.check(installed: "0.1.9", preferred: .cdn)
    }
}

private func temporaryDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    return directory
}

@Test(arguments: UpdateSource.allCases)
func downloadRetriesOtherSourceAndKeepsExistingFiles(preferred: UpdateSource) async throws {
    let release = try AppRelease(data: manifest(), installed: "0.1.1", source: .github)
    let directory = try temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let requests = OSAllocatedUnfairLock(initialState: [URL]())
    let client = UpdateClient { request in
        let url = try #require(request.url)
        requests.withLock { $0.append(url) }
        if url == preferred.package(release) {
            if preferred == .cdn { return Data("invalid".utf8) }
            throw URLError(.badServerResponse)
        }
        return package
    }
    let mirror = "https://cdn.jsdelivr.net/gh/iliucoco/WakeBar@updates/WakeBar-0.1.10-macOS-universal.zip"
    #expect(UpdateSource.cdn.package(release).absoluteString == mirror)
    let (file, source) = try await client.download(release, preferred: preferred, to: directory)
    #expect(source == preferred.alternate)
    #expect(requests.withLock { $0 } == [preferred.package(release), source.package(release)])
    #expect(try Data(contentsOf: file) == package)
    try Data("existing".utf8).write(to: file)
    await #expect(throws: CocoaError.self) {
        try await client.download(release, preferred: source, to: directory)
    }
    #expect(try String(contentsOf: file, encoding: .utf8) == "existing")
}

@Test func rejectDamagedDownloadsAndDowngrades() async throws {
    let directory = try temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let bad = UpdateClient { _ in Data("corrupt".utf8) }
    let release = try AppRelease(data: manifest(), installed: "0.1.1", source: .github)
    await #expect(throws: UpdateError.checksum) {
        try await bad.download(release, preferred: .cdn, to: directory)
    }
    let older = try AppRelease(data: manifest(), installed: "0.2.0", source: .github)
    await #expect(throws: UpdateError.invalidVersion) {
        try await bad.download(older, preferred: .github, to: directory)
    }
    #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
}

@Test func cancellingDownloadDoesNotRetryOrSave() async throws {
    let directory = try temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let release = try AppRelease(data: manifest(), installed: "0.1.1", source: .github)
    let client = UpdateClient { request in
        #expect(request.url == release.original)
        withUnsafeCurrentTask { $0?.cancel() }
        throw URLError(.cancelled)
    }
    let task = Task {
        try await client.download(release, preferred: .github, to: directory)
    }
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
}
