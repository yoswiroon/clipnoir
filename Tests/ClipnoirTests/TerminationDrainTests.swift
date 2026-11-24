import Foundation
import Testing
import ClipnoirTestSupport
@testable import Clipnoir

@Test(arguments: [true, false])
@MainActor func terminationRepliesOnceWhenTheDrainStallsOrFinishes(_ stalled: Bool) async throws {
    let termination = TerminationDrain()
    let (replies, reportReply) = AsyncStream<ContinuousClock.Instant>.makeStream()
    let (drainCompletion, reportDrainCompletion) = AsyncStream<Void>.makeStream()
    var blockedDrain: CheckedContinuation<Void, Never>?
    var drainFinished = false
    var replyCount = 0
    let started = ContinuousClock.now

    termination.start(drain: {
        // A checked continuation stays suspended even when the task is cancelled.
        if stalled { await withCheckedContinuation { blockedDrain = $0 } }
        drainFinished = true
        reportDrainCompletion.finish()
    }, reply: {
        replyCount += 1
        reportReply.yield(ContinuousClock.now)
        reportReply.finish()
    })
    termination.start(drain: {
        Issue.record("A second quit started another drain")
    }, reply: {
        replyCount += 1
        Issue.record("A second quit sent another reply")
    })

    let replyUpperBound: Duration = .seconds(isRunningOnCI ? 8 : 4)
    let watchdog = Task {
        // Give the deadline assertion its full window before failing a missing reply.
        do { try await Task.sleep(until: started + replyUpperBound + .seconds(1), clock: .continuous) }
        catch { return }
        reportReply.finish()
    }
    defer {
        watchdog.cancel()
        blockedDrain?.resume()
    }
    var replyIterator = replies.makeAsyncIterator()
    let replied = try #require(await replyIterator.next())
    let elapsed = started.duration(to: replied)

    if stalled {
        #expect(!drainFinished)
        #expect(elapsed >= .seconds(3))
        #expect(elapsed < replyUpperBound)

        // Release the test drain after the reply and check that late completion is harmless.
        let suspended = try #require(blockedDrain)
        blockedDrain = nil
        suspended.resume()
        var completionIterator = drainCompletion.makeAsyncIterator()
        _ = await completionIterator.next()
    } else {
        #expect(drainFinished)
        if !isRunningOnCI { #expect(elapsed < .seconds(3)) }
    }
    #expect(replyCount == 1)
}

@Test
@MainActor func terminationRequestRunsAfterTheRequestingTaskCompletes() async {
    let (calls, reportCall) = AsyncStream<Bool>.makeStream()
    var taskFinished = false
    let probe = TerminationProbe {
        reportCall.yield(taskFinished)
        reportCall.finish()
    }
    await Task {
        defer { taskFinished = true }
        AppTermination.request(on: probe)
    }.value

    let watchdog = Task {
        do { try await Task.sleep(for: .seconds(2)) }
        catch { return }
        reportCall.finish()
    }
    defer { watchdog.cancel() }
    var iterator = calls.makeAsyncIterator()
    #expect(await iterator.next() == true)
}

@MainActor
private final class TerminationProbe: NSObject {
    private let onTerminate: () -> Void

    init(onTerminate: @escaping () -> Void) {
        self.onTerminate = onTerminate
    }

    @objc func terminate(_ sender: Any?) {
        onTerminate()
    }
}
