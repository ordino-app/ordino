// Prints one line per display: UUID, visible frame in Quartz coordinates (x y w h, origin top-left of the
// primary display), whether the pointer is on it, and its name. Used by the e2e scripts.
import AppKit

let primaryHeight = NSScreen.screens.first { $0.frame.origin == .zero }?.frame.height ?? 0
for screen in NSScreen.screens {
    guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
        let cf = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue(),
        let uuid = CFUUIDCreateString(nil, cf) as String?
    else { continue }
    let v = screen.visibleFrame
    let pointer = NSMouseInRect(NSEvent.mouseLocation, screen.frame, false) ? "pointer" : "-"
    print(uuid, Int(v.minX), Int(primaryHeight - v.maxY), Int(v.width), Int(v.height), pointer, screen.localizedName)
}
