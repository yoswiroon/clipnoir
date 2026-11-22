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

@MainActor @Observable
final class UpdateCheck {
    enum State {
        case idle, failed, available(String, URL)
    }
    private(set) var state: State = .idle
    @ObservationIgnored private var task: Task<Void, Never>?
    private let version: AppVersion
    private let allowsNetwork: Bool

    init(version: AppVersion = AppVersion(), allowsNetwork: Bool = true, fakeVersion: String? = nil) {
        self.version = version
        self.allowsNetwork = allowsNetwork
        if !allowsNetwork, let fakeVersion { state = Self.release(tag: fakeVersion) }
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
        struct Release: Decodable {
            let tag_name: String
        }
        guard let current = ReleaseVersion(currentVersion),
              let endpoint = URL(string: "https://api.github.com/repos/yoswiroon/clipnoir/releases/latest") else { return .failed }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 15
        let session = URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.setValue("Clipnoir", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await session.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let release = try? JSONDecoder().decode(Release.self, from: data),
                  let latest = ReleaseVersion(release.tag_name) else { return .failed }
            if latest > current { return Self.release(tag: release.tag_name) }
            return .idle
        } catch { return .failed }
    }

    nonisolated private static func release(tag: String) -> State {
        guard let releases = URL(string: "https://github.com/yoswiroon/clipnoir/releases/tag") else { return .failed }
        let displayVersion = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return .available(displayVersion, releases.appending(component: tag))
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}
