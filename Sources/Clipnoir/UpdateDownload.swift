import Foundation
import Synchronization

struct UpdateDownloadProgress: Sendable {
    let received: Int64
    let total: Int64?

    var fraction: Double {
        Double(received) / Double(total ?? UpdateDownloadPolicy.maximumBytes)
    }
}

enum UpdateDownloadPolicy {
    static let maximumBytes: Int64 = 100_000_000
    private static let hosts: Set<String> = [
        "github.com", "objects.githubusercontent.com", "release-assets.githubusercontent.com"
    ]

    static func allows(_ url: URL?) -> Bool {
        guard let url,
              url.scheme?.lowercased() == "https",
              url.user == nil, url.password == nil, url.port == nil || url.port == 443,
              let host = url.host?.lowercased() else { return false }
        return hosts.contains(host)
    }

    static func fits(received: Int64, adding incoming: Int64) -> Bool {
        received >= 0 && received <= maximumBytes && incoming >= 0 && incoming <= maximumBytes - received
    }
}

enum UpdateDownload {
    static func fetch(_ url: URL, to destination: URL,
                      progress: @escaping @Sendable (UpdateDownloadProgress) -> Void) async throws {
        guard UpdateDownloadPolicy.allows(url) else { throw UpdateInstallError.downloadFailed }
        try Task.checkCancellation()
        try Data().write(to: destination, options: .withoutOverwriting)
        let file = try FileHandle(forWritingTo: destination)
        let cancellation = DownloadCancellation()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let delegate = UpdateDownloadDelegate(file: file, progress: progress, completion: continuation)
                let session = URLSession(configuration: UpdateHTTP.configuration(), delegate: delegate, delegateQueue: nil)
                var request = UpdateHTTP.request(url)
                request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
                let task = session.dataTask(with: request)
                task.resume()
                cancellation.register(task)
            }
        } onCancel: {
            cancellation.cancel()
        }
        try Task.checkCancellation()
    }
}

private final class DownloadCancellation: Sendable {
    private let state = Mutex((cancelled: false, task: Optional<URLSessionDataTask>.none))

    func register(_ task: URLSessionDataTask) {
        let cancelled = state.withLock {
            $0.task = task
            return $0.cancelled
        }
        if cancelled { task.cancel() }
    }

    func cancel() {
        let task = state.withLock {
            $0.cancelled = true
            return $0.task
        }
        task?.cancel()
    }
}

// The session's serial delegate queue owns the file and the transfer state.
private final class UpdateDownloadDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let file: FileHandle
    private let progress: @Sendable (UpdateDownloadProgress) -> Void
    private let completion: CheckedContinuation<Void, any Error>
    private var received: Int64 = 0
    private var total: Int64?
    private var nextProgress = ContinuousClock.now
    private var failure: (any Error)?

    init(file: FileHandle, progress: @escaping @Sendable (UpdateDownloadProgress) -> Void,
         completion: CheckedContinuation<Void, any Error>) {
        self.file = file
        self.progress = progress
        self.completion = completion
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        guard let url = request.url, UpdateDownloadPolicy.allows(url) else {
            completionHandler(nil)
            return
        }
        var redirect = UpdateHTTP.request(url)
        redirect.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        completionHandler(redirect)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void) {
        guard let response = response as? HTTPURLResponse, response.statusCode == 200,
              UpdateDownloadPolicy.allows(response.url),
              response.expectedContentLength <= UpdateDownloadPolicy.maximumBytes else {
            failure = UpdateInstallError.downloadFailed
            completionHandler(.cancel)
            return
        }
        if response.expectedContentLength > 0 { total = response.expectedContentLength }
        progress(.init(received: 0, total: total))
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard failure == nil else { return }
        let incoming = Int64(data.count)
        guard UpdateDownloadPolicy.fits(received: received, adding: incoming) else {
            failure = UpdateInstallError.downloadFailed
            dataTask.cancel()
            return
        }
        do {
            try file.write(contentsOf: data)
            received += incoming
            let now = ContinuousClock.now
            if now >= nextProgress || received == total {
                progress(.init(received: received, total: total))
                nextProgress = now + .milliseconds(150)
            }
        } catch {
            failure = error
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        do { try file.close() }
        catch { if failure == nil { failure = error } }
        session.finishTasksAndInvalidate()
        if let failure { completion.resume(throwing: failure) }
        else if let error { completion.resume(throwing: error) }
        else if received == 0 { completion.resume(throwing: UpdateInstallError.downloadFailed) }
        else { completion.resume() }
    }
}
