import OSLog

@MainActor
final class TerminationDrain {
    private var started = false
    private var reply: (() -> Void)?
    private var drainTask: Task<Void, Never>?
    private var deadlineTask: Task<Void, Never>?
    private let logger = Logger(subsystem: "io.github.yoswiroon.clipnoir", category: "termination")

    func start(drain: @escaping @MainActor () async -> Void, reply: @escaping @MainActor () -> Void) {
        guard !started else { return }
        started = true
        self.reply = reply
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(3)

        // A pending Keychain prompt can outlive cancellation. The deadline must be
        // able to reply without joining the drain task.
        deadlineTask = Task { [weak self] in
            do { try await clock.sleep(until: deadline, tolerance: .zero) }
            catch { return }
            self?.finish(timedOut: true)
        }
        drainTask = Task { [weak self] in
            await drain()
            self?.finish(timedOut: clock.now >= deadline)
        }
    }

    private func finish(timedOut: Bool) {
        guard let reply else { return }
        self.reply = nil
        if timedOut {
            logger.notice("termination_drain=timeout")
            drainTask?.cancel()
        }
        deadlineTask?.cancel()
        drainTask = nil
        deadlineTask = nil
        reply()
    }
}
