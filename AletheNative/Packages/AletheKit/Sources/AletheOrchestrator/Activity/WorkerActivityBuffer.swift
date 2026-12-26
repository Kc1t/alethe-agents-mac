import Foundation

struct WorkerActivityBuffer: Sendable {
    typealias Item = WorkerActivityItem
    typealias Change = (inout WorkerActivityItem) -> Void

    private(set) var items: [Item] = []
    private(set) var bytes = 0
    private(set) var dirty = false
    private var changed: Set<String> = []
    var nextSeq: UInt64 = 0
    var touched: UInt64 = 0

    init(nextSeq: UInt64 = 0) {
        self.nextSeq = nextSeq
    }

    func position(_ id: String) -> Int? {
        items.lastIndex { $0.id == id }
    }

    func item(_ id: String) -> Item? {
        position(id).map { items[$0] }
    }

    mutating func takeChanged() -> [Item] {
        dirty = false
        let taken = items.filter { changed.contains($0.id) }
        changed = []
        return taken
    }

    mutating func upsert(_ id: String, kind: Item.Kind, now: UInt64, _ change: Change) {
        if let index = position(id) {
            apply(at: index, now: now, created: false) { item in
                item.kind = kind
                change(&item)
            }
            return
        }
        nextSeq += 1
        items.append(Item(id: id, seq: nextSeq, at: now, kind: kind))
        apply(at: items.count - 1, now: now, created: true, change)
    }

    mutating func update(_ id: String, now: UInt64, _ change: Change) {
        guard let index = position(id) else { return }
        apply(at: index, now: now, created: false, change)
    }

    mutating func push(_ prefix: String, kind: Item.Kind, now: UInt64, _ change: Change) {
        upsert("\(prefix)-\(nextSeq + 1)", kind: kind, now: now, change)
    }

    private mutating func apply(at index: Int, now: UInt64, created: Bool, _ change: Change) {
        let previous = items[index]
        var item = previous
        change(&item)
        item.trim()
        guard created || item != previous else { return }
        item.at = now
        bytes += item.weight - previous.weight
        items[index] = item
        changed.insert(item.id)
        dirty = true
        evict(keeping: index)
    }

    private mutating func evict(keeping index: Int) {
        var touched = index
        while items.count > ActivityLimits.maxItems || (bytes > ActivityLimits.maxBytes && items.count > 1) {
            let oldest = touched == 0 ? 1 : 0
            let gone = items.remove(at: oldest)
            bytes -= gone.weight
            changed.remove(gone.id)
            if oldest < touched { touched -= 1 }
        }
    }
}
