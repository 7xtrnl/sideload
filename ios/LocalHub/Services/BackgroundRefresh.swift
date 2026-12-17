import Foundation
import BackgroundTasks

/// Makes sure a background task is completed exactly once, even when iOS
/// expires it while the refresh is still running.
private final class TaskCompletionState: @unchecked Sendable {
    private let lock = NSLock()
    private var didFinish = false

    func finish(_ task: BGAppRefreshTask, success: Bool) {
        lock.lock()
        if didFinish {
            lock.unlock()
            return
        }
        didFinish = true
        lock.unlock()
        task.setTaskCompleted(success: success)
    }
}

/// Registers and schedules background refresh of installed apps.
/// iOS decides when the task runs. LocalDevVPN must be connected for it to work;
/// background refresh cannot use the WireGuard loopback because LocalHub is suspended.
enum BackgroundRefreshManager {
    static let taskIdentifier = "com.localhub.app.refresh"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handle(refreshTask)
        }
    }

    static func schedule() {
        let enabled = (UserDefaults.standard.object(forKey: "autoRefreshEnabled") as? Bool) ?? true
        guard enabled else { return }
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 6 * 60 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // The system can reject requests (for example in the simulator). Not fatal.
        }
    }

    private static func handle(_ task: BGAppRefreshTask) {
        schedule()
        let state = TaskCompletionState()
        let work = Task { @MainActor in
            let ok = await HubModel.shared.performBackgroundRefresh()
            state.finish(task, success: ok)
        }
        task.expirationHandler = {
            work.cancel()
            state.finish(task, success: false)
        }
    }
}
