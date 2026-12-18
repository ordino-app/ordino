import Foundation

/// Mission Control Spaces. macOS has no public API for them; the long-standing CoreGraphics server calls are
/// looked up at run time, so a future macOS without them just turns the Space features off.
///
/// With "Displays have separate Spaces" (the default) every display shows its own Space; the "active" Space is
/// only the one on the display that has keyboard focus.
public enum Spaces {
    private typealias MainConnection = @convention(c) () -> Int32
    private typealias ActiveSpace = @convention(c) (Int32) -> UInt64
    private typealias ManagedDisplaySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?

    private static var handle: UnsafeMutableRawPointer? { UnsafeMutableRawPointer(bitPattern: -2) }  // RTLD_DEFAULT

    private static let connection: MainConnection? = dlsym(handle, "CGSMainConnectionID").map {
        unsafeBitCast($0, to: MainConnection.self)
    }
    private static let activeSpace: ActiveSpace? = dlsym(handle, "CGSGetActiveSpace").map {
        unsafeBitCast($0, to: ActiveSpace.self)
    }
    private static let managedDisplaySpaces: ManagedDisplaySpaces? = dlsym(handle, "CGSCopyManagedDisplaySpaces").map {
        unsafeBitCast($0, to: ManagedDisplaySpaces.self)
    }

    /// The Space on the display with keyboard focus, or nil when it can't be read.
    public static func activeSpaceID() -> String? {
        guard let connection, let activeSpace else { return nil }
        let id = activeSpace(connection())
        return id == 0 ? nil : String(id)
    }

    /// The Space each display shows now, by display UUID, or nil when it can't be read. With "Displays have
    /// separate Spaces" off there is one entry, not keyed by a display UUID.
    public static func currentSpaceIDs() -> [String: String]? {
        guard let connection, let managedDisplaySpaces,
            let displays = managedDisplaySpaces(connection())?.takeRetainedValue() as? [[String: Any]]
        else { return nil }
        var result: [String: String] = [:]
        for display in displays {
            guard let uuid = display["Display Identifier"] as? String,
                let current = display["Current Space"] as? [String: Any],
                let id = (current["ManagedSpaceID"] as? NSNumber)?.uint64Value, id != 0
            else { continue }
            result[uuid] = String(id)
        }
        return result.isEmpty ? nil : result
    }

    /// The Space shown on the display with this UUID; the active Space when that can't be told.
    public static func spaceID(onDisplay uuid: String) -> String? {
        currentSpaceIDs()?[uuid] ?? activeSpaceID()
    }

    /// Every Space shown on some display now (the active one alone when per-display Spaces can't be read).
    public static func visibleSpaceIDs() -> Set<String> {
        if let all = currentSpaceIDs() { return Set(all.values) }
        return activeSpaceID().map { [$0] } ?? []
    }
}
