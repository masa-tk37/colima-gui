@MainActor
final class MonitorSlot {
  private var isHeld = false
  private var waiters: [(id: Int, continuation: CheckedContinuation<Bool, Never>)] = []
  private var nextID = 0

  /// - Parameter onJoin: runs when another caller is already polling, so a screen that just opened does not wait for
  ///   the next round.
  func run(_ body: () async -> Void, onJoin: () async -> Void) async {
    if isHeld { await onJoin() }
    guard await acquire() else { return }
    defer { release() }
    guard !Task.isCancelled else { return }
    await body()
  }

  private func acquire() async -> Bool {
    guard isHeld else {
      isHeld = true
      return true
    }
    let id = nextID
    nextID += 1
    return await withTaskCancellationHandler {
      await withCheckedContinuation { continuation in
        if Task.isCancelled {
          continuation.resume(returning: false)
        } else {
          waiters.append((id, continuation))
        }
      }
    } onCancel: {
      Task { @MainActor in self.abandon(id) }
    }
  }

  private func abandon(_ id: Int) {
    guard let index = waiters.firstIndex(where: { $0.id == id }) else { return }
    waiters.remove(at: index).continuation.resume(returning: false)
  }

  private func release() {
    if waiters.isEmpty {
      isHeld = false
    } else {
      waiters.removeFirst().continuation.resume(returning: true)
    }
  }
}
