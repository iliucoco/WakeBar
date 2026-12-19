import CryptoKit
import Foundation

enum UpdateSource: String, CaseIterable, Sendable {
    case github = "GitHub"
    case cdn = "jsDelivr CDN"

    static var regionalDefault: Self { Locale.current.region?.identifier == "CN" ? .cdn : .github }
    var alternate: Self { self == .github ? .cdn : .github }

    private static let mirror = URL(string: "https://cdn.jsdelivr.net/gh/iliucoco/WakeBar@updates/")!

    var manifest: URL {
        switch self {
        case .github: URL(string: "https://api.github.com/repos/iliucoco/WakeBar/releases/latest")!
        case .cdn: Self.mirror.appendingPathComponent("latest.json")
        }
    }

    func package(_ release: AppRelease) -> URL {
        switch self {
        case .github: release.original
        case .cdn: Self.mirror.appendingPathComponent(release.filename)
        }
    }
}

enum UpdateError: Error {
    case invalidVersion, invalidRelease, checksum
}

struct AppRelease: Sendable {
    private struct Manifest: Decodable {
        struct Asset: Decodable {
            let name: String
            let digest: String?
            let browserDownloadUrl: URL
        }
        let tagName: String
        let draft: Bool
        let prerelease: Bool
        let assets: [Asset]
        let signature: Data?
    }

    static let releases = URL(string: "https://github.com/iliucoco/WakeBar/releases")!
    let version: String
    let filename: String
    let original: URL
    let notes: URL
    let digest: String
    let isNewer: Bool
    let source: UpdateSource

    private static func numbers(_ value: String) throws -> [Int] {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { throw UpdateError.invalidVersion }
        return try parts.map {
            guard let n = Int($0), n >= 0, String(n) == $0 else { throw UpdateError.invalidVersion }
            return n
        }
    }

    init(data: Data, installed: String, source: UpdateSource) throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let release = try decoder.decode(Manifest.self, from: data)
        let tag = release.tagName
        let version = tag.hasPrefix("V") || tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let newer = try Self.numbers(installed).lexicographicallyPrecedes(Self.numbers(version))
        let name = "WakeBar-\(version)-macOS-universal.zip"
        let url = Self.releases.appending(path: "download/\(tag)/\(name)")
        guard !release.draft, !release.prerelease,
            let asset = release.assets.first(where: { $0.name == name }),
            asset.browserDownloadUrl == url, let digest = asset.digest,
            digest.wholeMatch(of: /sha256:[0-9a-f]{64}/) != nil
        else { throw UpdateError.invalidRelease }
        if source == .cdn {
            // Match the signed SHA256SUMS line, including the versioned filename and trailing newline.
            let checksums = Data("\(digest.dropFirst("sha256:".count))  \(name)\n".utf8)
            guard let signature = release.signature, UpdateSignature.isValid(signature, for: checksums)
            else { throw UpdateError.invalidRelease }
        }
        self.version = version
        self.source = source
        self.digest = digest
        filename = name
        original = url
        notes = Self.releases.appending(path: "tag/\(tag)")
        isNewer = newer
    }
}

struct UpdateClient: Sendable {
    var manifestTimeout: TimeInterval = 8
    var fetch: @Sendable (URLRequest) async throws -> Data = { request in
        let (file, response) = try await URLSession.shared.download(for: request)
        defer { try? FileManager.default.removeItem(at: file) }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
            http.url?.scheme == "https"
        else { throw URLError(.badServerResponse) }
        return try Data(contentsOf: file, options: .mappedIfSafe)
    }

    private func read(_ source: UpdateSource, installed: String, timeout: TimeInterval) async throws -> AppRelease {
        var request = URLRequest(
            url: source.manifest, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        // URLRequest's idle timeout restarts whenever a chunk arrives.
        let deadline = ContinuousClock.now + .seconds(timeout)
        let data = try await withThrowingTaskGroup(of: Data.self) { group in
            group.addTask { [request] in try await fetch(request) }
            group.addTask {
                try await Task.sleep(until: deadline, clock: .continuous)
                throw URLError(.timedOut)
            }
            defer { group.cancelAll() }
            return try await group.next()!
        }
        return try AppRelease(data: data, installed: installed, source: source)
    }

    func check(installed: String, preferred: UpdateSource) async throws -> AppRelease {
        // Start the mirror early on slow connections, but never let a cached release override GitHub.
        async let cached = preferred == .cdn ? read(.cdn, installed: installed, timeout: manifestTimeout) : nil
        do {
            let timeout = preferred == .cdn ? manifestTimeout / 2 : manifestTimeout
            return try await read(.github, installed: installed, timeout: timeout)
        } catch {
            try Task.checkCancellation()
            guard error is URLError || error is DecodingError else { throw error }
            if let release = try await cached { return release }
            return try await read(.cdn, installed: installed, timeout: manifestTimeout)
        }
    }

    private func verifiedPackage(_ release: AppRelease, from source: UpdateSource) async throws -> Data {
        let request = URLRequest(
            url: source.package(release), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        let data: Data
        do {
            data = try await fetch(request)
        } catch URLError.cancelled {
            throw CancellationError()
        }
        try Task.checkCancellation()
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard "sha256:" + hash == release.digest else { throw UpdateError.checksum }
        return data
    }

    func download(_ release: AppRelease, preferred: UpdateSource, to directory: URL) async throws -> (URL, UpdateSource)
    {
        guard release.isNewer else { throw UpdateError.invalidVersion }
        var source = preferred
        let data: Data
        do {
            data = try await verifiedPackage(release, from: source)
        } catch let error where !(error is CancellationError) {
            try Task.checkCancellation()
            source = preferred.alternate
            data = try await verifiedPackage(release, from: source)
        }
        try Task.checkCancellation()
        let file = directory.appendingPathComponent(release.filename)
        try data.write(to: file, options: .withoutOverwriting)
        return (file, source)
    }
}
