import Foundation
import History

struct Limits: Equatable {
    var days: Int
    var count: Int
    var megabytes: Int

    var bytes: Int { megabytes * 1024 * 1024 }
}

enum HistoryChange {
    case limits(Limits)
    case unpin(UUID)
    case clear(includePins: Bool)
}

struct DeletionReview: Identifiable {
    let id = UUID()
    let change: HistoryChange
    let removed: Set<UUID>
    let pins: Int

    var isUnpin: Bool {
        if case .unpin = change { return true }
        return false
    }

    var explanation: String {
        let count = removed.count
        let total = count == 1 ? "1 clip" : "\(count) clips"
        let detail = pins == 0 ? "Pins will stay." : "\(pins) pinned \(pins == 1 ? "clip" : "clips") included."
        switch change {
        case .unpin(let id) where removed.contains(id):
            return count == 1 ? "Unpinning will delete this clip immediately." :
                "Unpinning will delete \(total), including this one."
        case .unpin:
            return "Unpinning will delete \(total) to make room."
        case .limits(let limits):
            return "Keep \(limits.count) recent clips for up to \(limits.days) \(limits.days == 1 ? "day" : "days") within \(limits.megabytes) MB? \(total) will be deleted. Pins will stay."
        default:
            return "\(total) will be deleted. \(detail)"
        }
    }
}

extension Model {
    var limits: Limits { Limits(days: days, count: limit, megabytes: size) }

    // Recompute on approval. A new copy or an age boundary can change which IDs would be lost.
    func apply(_ change: HistoryChange, approving review: DeletionReview? = nil, now: Date = Date()) {
        guard deletion == nil, loadHistory(create: false) else { return }
        limitError = ""
        var next = history
        var proposed = limits
        switch change {
        case .limits(let value):
            proposed = value
            if next.pinnedBytes > proposed.bytes {
                limitError = "Pins exceed this limit. Choose more space or remove pins first."
                return
            }
        case .unpin(let id):
            guard let i = next.items.firstIndex(where: { $0.id == id && $0.pinned }) else { return }
            next.items[i].pinned = false
        case .clear(let includePins):
            next.items.removeAll { includePins || !$0.pinned }
        }
        next.trim(to: proposed, now: now)
        let kept = Set(next.items.map(\.id))
        let deleted = history.items.filter { !kept.contains($0.id) }
        let removed = Set(deleted.map(\.id))
        let pins = deleted.filter(\.pinned).count
        if !removed.isEmpty && (review?.removed != removed || review?.pins != pins) {
            deletion = DeletionReview(change: change, removed: removed, pins: pins)
            return
        }
        if case .limits = change {
            days = proposed.days
            limit = proposed.count
            size = proposed.megabytes
        }
        if case .unpin(let id) = change { selected = kept.contains(id) ? id : nil }
        if case .clear = change { discardPendingCopies() }
        history = next
        persistTrimmed(now: now)
    }

    func confirmDeletion(_ review: DeletionReview) {
        guard deletion?.id == review.id else { return }
        deletion = nil
        apply(review.change, approving: review)
    }
}

extension History {
    var pinnedBytes: Int { items.lazy.filter(\.pinned).reduce(0) { $0 + $1.bytes } }

    mutating func trim(to limits: Limits, now: Date) {
        // A legacy archive may already exceed a restored preference. Keep every pin.
        prune(days: limits.days, count: limits.count, bytes: max(limits.bytes, pinnedBytes), now: now)
    }
}
