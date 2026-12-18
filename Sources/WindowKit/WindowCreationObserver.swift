import AppKit
import ApplicationServices

/// Tells when an observed app opens a window, even one that opens without bringing its app to the front.
/// Built on an AXObserver per app for `AXWindowCreated`, delivered on the main run loop.
@MainActor
public final class WindowCreationObserver {
    /// Called with the process ID of the app that opened a window.
    public var onWindowCreated: ((pid_t) -> Void)?
    private var observers: [pid_t: AXObserver] = [:]

    public init() {}

    /// Observes exactly these apps: starts the new ones and stops the rest. An app that isn't ready yet
    /// (just launched) is skipped and picked up by a later call.
    public func observe(pids: Set<pid_t>) {
        for pid in Set(observers.keys).subtracting(pids) { stop(pid) }
        for pid in pids where observers[pid] == nil { start(pid) }
    }

    private func start(_ pid: pid_t) {
        var created: AXObserver?
        guard AXObserverCreate(pid, windowCreatedCallback, &created) == .success, let observer = created else { return }
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        let app = AXUIElementCreateApplication(pid)
        guard AXObserverAddNotification(observer, app, "AXWindowCreated" as CFString, refcon) == .success else {
            return
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        observers[pid] = observer
    }

    private func stop(_ pid: pid_t) {
        guard let observer = observers.removeValue(forKey: pid) else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
    }

    fileprivate func windowCreated(pid: pid_t) { onWindowCreated?(pid) }
}

/// AX calls this on the main run loop, where the observers' sources are added.
private func windowCreatedCallback(
    _ observer: AXObserver, _ element: AXUIElement, _ notification: CFString, _ refcon: UnsafeMutableRawPointer?
) {
    guard let refcon else { return }
    var pid: pid_t = 0
    guard AXUIElementGetPid(element, &pid) == .success else { return }
    let address = UInt(bitPattern: refcon)
    MainActor.assumeIsolated {
        guard let pointer = UnsafeMutableRawPointer(bitPattern: address) else { return }
        Unmanaged<WindowCreationObserver>.fromOpaque(pointer).takeUnretainedValue().windowCreated(pid: pid)
    }
}
