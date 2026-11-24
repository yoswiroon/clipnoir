import ClipnoirCore
import Foundation
import Observation

struct AppVersion {
    let version: String
    let build: String

    init(bundle: Bundle = .main) {
        version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    }
    var display: String {
        guard !version.isEmpty, !build.isEmpty else {
            return L10n.text("Unavailable", comment: "Version value when running an unbundled build")
        }
        return L10n.text("\(version) (\(build))", comment: "Version and build from the app bundle")
    }
}

struct UpdateRelease: Sendable {
    let version: String
    let page: URL
    let download: URL?

    init?(tag: String, assets: [Asset] = []) {
        guard ReleaseVersion(tag) != nil,
              let releases = URL(string: "https://github.com/yoswiroon/clipnoir/releases/tag") else { return nil }
        version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        page = releases.appending(component: tag)
        let assetName = "Clipnoir-\(version).dmg"
        download = assets.first { $0.name == assetName }?.browser_download_url
    }

    struct Asset: Decodable {
        let name: String
        let browser_download_url: URL
    }

    static func decode(_ data: Data) throws -> Self? {
        struct Response: Decodable {
            let tag_name: String
            let assets: [Asset]?
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        return Self(tag: response.tag_name, assets: response.assets ?? [])
    }

    func isNewer(than installed: String) -> Bool {
        Self.isNewer(version, than: installed)
    }

    static func isNewer(_ candidate: String, than installed: String) -> Bool {
        guard let candidate = ReleaseVersion(candidate), let installed = ReleaseVersion(installed) else { return false }
        return candidate > installed
    }
}

@MainActor @Observable
final class UpdateCheck {
    enum State {
        case idle, failed, available(UpdateRelease)
    }
    private(set) var state: State = .idle
    @ObservationIgnored private var task: Task<Void, Never>?
    private let version: AppVersion
    private let allowsNetwork: Bool

    init(version: AppVersion = AppVersion(), allowsNetwork: Bool = true, fakeVersion: String? = nil) {
        self.version = version
        self.allowsNetwork = allowsNetwork
        if !allowsNetwork, let fakeVersion, let release = UpdateRelease(tag: fakeVersion) {
            state = .available(release)
        }
    }

    func configure(enabled: Bool) {
        guard allowsNetwork else { return }
        task?.cancel()
        task = nil
        state = .idle
        guard enabled else { return }
        task = Task { [weak self, version] in
            while !Task.isCancelled {
                let nextCheck = ContinuousClock.now + .seconds(86_400)
                let next = await Self.fetch(currentVersion: version.version)
                guard !Task.isCancelled else { return }
                self?.state = next
                do { try await ContinuousClock().sleep(until: nextCheck) }
                catch { return }
            }
        }
    }

    nonisolated private static func fetch(currentVersion: String) async -> State {
        guard ReleaseVersion(currentVersion) != nil,
              let endpoint = URL(string: "https://api.github.com/repos/yoswiroon/clipnoir/releases/latest") else { return .failed }
        let session = URLSession(configuration: UpdateHTTP.configuration(), delegate: NoRedirects(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        var request = UpdateHTTP.request(endpoint)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await session.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let release = try UpdateRelease.decode(data) else { return .failed }
            return release.isNewer(than: currentVersion) ? .available(release) : .idle
        } catch { return .failed }
    }
}

enum UpdateHTTP {
    static func configuration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 15
        return configuration
    }

    static func request(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue("Clipnoir", forHTTPHeaderField: "User-Agent")
        return request
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}
