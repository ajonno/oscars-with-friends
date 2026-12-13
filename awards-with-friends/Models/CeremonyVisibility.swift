import Foundation

/// Which ceremonies users see, and which ones a new competition can be created for.
/// Hidden ceremonies are for testing and are never shown. Generic over the item so it can be
/// tested with plain values.
nonisolated enum CeremonyVisibility {

    /// True when the ceremony's `hidden` flag hides it. A missing flag means visible.
    static func isHidden(_ hidden: Bool?) -> Bool {
        hidden == true
    }

    /// True for both spellings of the completed status.
    static func isCompleted(_ status: CeremonyStatus) -> Bool {
        switch status {
        case .complete, .completed: return true
        case .upcoming, .live: return false
        }
    }

    /// The items that are not hidden, in the given order.
    static func visible<Item>(_ items: [Item], isHidden: (Item) -> Bool) -> [Item] {
        items.filter { !isHidden($0) }
    }

    /// The items a competition can be created for: not hidden and not completed, in the given order.
    static func offered<Item>(
        _ items: [Item],
        isHidden: (Item) -> Bool,
        isCompleted: (Item) -> Bool
    ) -> [Item] {
        items.filter { !isHidden($0) && !isCompleted($0) }
    }

    /// The event filter pill names: one per event among the visible items, sorted.
    static func eventNames<Item>(
        _ items: [Item],
        isHidden: (Item) -> Bool,
        eventName: (Item) -> String
    ) -> [String] {
        Array(Set(visible(items, isHidden: isHidden).map(eventName))).sorted()
    }

    /// The id to select: the current one while it is still offered, otherwise the first one
    /// offered; nil when none is offered.
    static func selection(current: String?, offered: [String]) -> String? {
        if let current, offered.contains(current) {
            return current
        }
        return offered.first
    }
}
