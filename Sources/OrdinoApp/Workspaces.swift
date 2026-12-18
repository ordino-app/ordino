import AppKit
import Geometry
import KeyboardShortcuts
import LayoutEngine
import WindowKit

/// A saved arrangement: which apps go where, as fractions of a display's usable area, so it fits any display.
struct Workspace: Codable, Identifiable, Equatable {
    struct Slot: Codable, Equatable {
        var bundleID: String
        var appName: String
        /// Window frame as fractions (0...1) of the display's visible frame.
        var x: Double
        var y: Double
        var w: Double
        var h: Double
        /// The window's title when saved, to pick the same window again (nil in workspaces saved by older versions).
        var title: String? = nil
    }

    var id = UUID()
    var name: String
    var slots: [Slot]
    /// The display the workspace was saved on (nil in workspaces saved by older versions).
    var displayUUID: String? = nil
    var displayName: String? = nil
    /// Apply on the display under the pointer even though a saved display is known.
    var usePointerDisplay: Bool? = nil
    /// The Mission Control Space this workspace is applied on automatically when the user switches to it
    /// (nil = only when asked for).
    var spaceID: String? = nil

    /// Whether applying uses the display under the pointer rather than the saved one.
    var followsPointer: Bool { displayUUID == nil || usePointerDisplay == true }

    var shortcutName: KeyboardShortcuts.Name { .init("workspace-\(id.uuidString)") }
    var summary: String { slots.map(\.appName).joined(separator: ", ") }
}

/// Saves the windows of a display as a workspace, and brings a workspace back: missing apps are opened,
/// then each app's windows go to their slots on the saved display (or the one under the mouse).
@MainActor
final class WorkspaceController {
    enum ApplyResult {
        /// `displayMissing`: name of the saved display when it isn't connected (the pointer's display was used).
        case placed(windows: Int, missing: [String], displayMissing: String?)
        case nothingToPlace
    }

    private let settings: Settings
    private var registered: Set<UUID> = []
    private let mover = WindowMover()

    init(settings: Settings) {
        self.settings = settings
    }

    // MARK: Saving

    /// The windows on `display`, front to back, as a workspace named `name`.
    func capture(on display: DisplayInfo, name: String) -> Workspace? {
        let v = display.visibleFrame
        guard v.w > 0, v.h > 0 else { return nil }
        let windows = WindowDiscovery().windows(on: display, focusedID: nil).windows.sorted { $0.zIndex < $1.zIndex }
        let slots = windows.compactMap { w -> Workspace.Slot? in
            guard let bundleID = w.bundleID else { return nil }
            let f = w.info.frame
            return Workspace.Slot(
                bundleID: bundleID, appName: w.appName,
                x: (f.x - v.x) / v.w, y: (f.y - v.y) / v.h, w: f.w / v.w, h: f.h / v.h,
                title: w.title.isEmpty ? nil : w.title)
        }
        return slots.isEmpty
            ? nil : Workspace(name: name, slots: slots, displayUUID: display.uuid, displayName: display.name)
    }

    /// Asks for a name and saves the display under the mouse as a new workspace.
    func saveCurrent() -> Workspace? {
        guard let display = Displays.underMouse() else { return nil }
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Save Workspace"
        alert.informativeText =
            "ordino remembers where each app's windows are on this display. Bring it back from the menu or with its own shortcut."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.placeholderString = "Name, e.g. Coding"
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let typed = field.stringValue.trimmingCharacters(in: .whitespaces)
        let name = typed.isEmpty ? "Workspace \(settings.workspaces.count + 1)" : typed
        guard let ws = capture(on: display, name: name) else { return nil }
        settings.workspaces.append(ws)
        return ws
    }

    // MARK: Applying

    /// - Parameter launchMissing: open apps that aren't running and wait for their windows. Off when applying
    ///   on a Space switch: only the windows already open are placed, without launching anything.
    func apply(_ ws: Workspace, launchMissing: Bool = true) async -> ApplyResult {
        let saved = ws.followsPointer ? nil : Displays.all().first { $0.uuid == ws.displayUUID }
        guard let display = saved ?? Displays.underMouse() ?? Displays.all().first else { return .nothingToPlace }
        let displayMissing = ws.followsPointer || saved != nil ? nil : ws.displayName
        let needed = Dictionary(grouping: ws.slots, by: \.bundleID)
        var missing: Set<String> = []

        // Open the apps that aren't running, in the background.
        for bundleID in needed.keys
        where launchMissing && NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
                missing.insert(bundleID)
                continue
            }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: config)
        }

        // Wait until every app shows as many windows as it has slots: up to ~6 s for apps just opened, ~2 s on a
        // Space switch (windows can still be animating in, e.g. out of full screen). Apps that aren't running
        // and weren't opened have nothing to wait for.
        let notRunning = Set(
            needed.keys.filter { NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty })
        var windows: [String: [DiscoveredWindow]] = [:]
        for attempt in 0..<(launchMissing ? 24 : 8) {
            if attempt > 0 { try? await Task.sleep(for: .milliseconds(250)) }
            windows = Self.windowsByApp(Set(needed.keys))
            let ready = needed.allSatisfy { bundleID, slots in
                missing.contains(bundleID) || notRunning.contains(bundleID)
                    || windows[bundleID, default: []].count >= slots.count
            }
            if ready { break }
        }

        // A window with the slot's saved title goes there; the rest fill the other slots front to back.
        let v = display.visibleFrame
        var frames: [WindowID: Rect] = [:]
        var targets: [DiscoveredWindow] = []
        for (bundleID, slots) in needed {
            let available = windows[bundleID, default: []]
            let picks = WindowMatching.assign(slotTitles: slots.map(\.title), windowTitles: available.map(\.title))
            for (slot, pick) in zip(slots, picks) {
                guard let pick else { continue }
                let window = available[pick]
                frames[window.info.id] = Rect(
                    x: v.x + slot.x * v.w, y: v.y + slot.y * v.h, w: slot.w * v.w, h: slot.h * v.h)
                targets.append(window)
            }
        }
        let missingNames = missing.compactMap { needed[$0]?.first?.appName }.sorted()
        guard !frames.isEmpty else { return .nothingToPlace }
        _ = await mover.apply(frames, to: targets)
        return .placed(windows: frames.count, missing: missingNames, displayMissing: displayMissing)
    }

    /// Windows of the given apps on every display, front to back.
    private static func windowsByApp(_ bundleIDs: Set<String>) -> [String: [DiscoveredWindow]] {
        let all = Displays.all().flatMap { WindowDiscovery().windows(on: $0, focusedID: nil).windows }
        var result: [String: [DiscoveredWindow]] = [:]
        for w in all {
            guard let id = w.bundleID, bundleIDs.contains(id) else { continue }
            result[id, default: []].append(w)
        }
        return result.mapValues { $0.sorted { $0.zIndex < $1.zIndex } }
    }

    // MARK: Shortcuts

    /// Registers each workspace's shortcut handler once; a deleted workspace's handler finds nothing.
    func registerShortcuts(perform: @escaping @MainActor (UUID) -> Void) {
        for ws in settings.workspaces where !registered.contains(ws.id) {
            registered.insert(ws.id)
            let id = ws.id
            KeyboardShortcuts.onKeyDown(for: ws.shortcutName) { perform(id) }
        }
    }

    func delete(_ id: UUID) {
        if let ws = settings.workspaces.first(where: { $0.id == id }) { KeyboardShortcuts.reset(ws.shortcutName) }
        settings.workspaces.removeAll { $0.id == id }
    }
}
