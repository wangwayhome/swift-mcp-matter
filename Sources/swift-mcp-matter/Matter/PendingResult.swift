import Foundation

/// A framework callback may precede the waiter or arrive after cancellation.
/// Resolve exactly once, even if the framework never calls its completion.
final class PendingResult<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var result: Result<Value, Error>?
    private var continuation: CheckedContinuation<Value, Error>?

    func finish(_ result: Result<Value, Error>) {
        lock.lock()
        guard self.result == nil else { lock.unlock(); return }
        self.result = result
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(with: result)
    }

    func wait(seconds: TimeInterval, operation: String) async throws -> Value {
        let timer = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(seconds))
                self?.finish(.failure(MatterError.timeout(operation)))
            } catch {}
        }
        defer { timer.cancel() }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { pending in
                lock.lock()
                if let result {
                    lock.unlock()
                    pending.resume(with: result)
                } else if continuation != nil {
                    lock.unlock()
                    pending.resume(throwing: MatterError.underlying("操作已在等待中"))
                } else {
                    continuation = pending
                    lock.unlock()
                }
            }
        } onCancel: {
            self.finish(.failure(CancellationError()))
        }
    }
}
