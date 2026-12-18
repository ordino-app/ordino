/// Pairs a workspace's saved slots of one app with that app's windows when the workspace is applied.
public enum WindowMatching {
    /// For each slot, the index of the window that goes there, or nil when the app has too few windows.
    ///
    /// A window whose title equals a slot's saved title goes to that slot first. The other slots then take
    /// the remaining windows in order (front to back), as before titles were saved. Titles change (a
    /// browser's tab, an edited document), so a title is a hint, never a requirement. Empty titles never match.
    ///
    /// - Parameters:
    ///   - slotTitles: saved window titles, one per slot in slot order (nil for workspaces saved without them).
    ///   - windowTitles: current titles of the app's windows, front to back.
    public static func assign(slotTitles: [String?], windowTitles: [String]) -> [Int?] {
        var result = [Int?](repeating: nil, count: slotTitles.count)
        var taken = Set<Int>()
        for (slot, title) in slotTitles.enumerated() {
            guard let title, !title.isEmpty,
                let match = windowTitles.indices.first(where: { !taken.contains($0) && windowTitles[$0] == title })
            else { continue }
            result[slot] = match
            taken.insert(match)
        }
        var remaining = windowTitles.indices.filter { !taken.contains($0) }.makeIterator()
        for slot in result.indices where result[slot] == nil {
            result[slot] = remaining.next()
        }
        return result
    }
}
