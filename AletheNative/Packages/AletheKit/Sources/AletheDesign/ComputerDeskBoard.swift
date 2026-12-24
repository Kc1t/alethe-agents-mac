import SwiftUI

public struct ComputerDeskBoard: View {
    public enum Tone: Sendable { case none, online, attention, off }

    public struct Status: Sendable {
        public let label: String
        public let tone: Tone
        public let detail: String
        public let hint: String

        public init(label: String, tone: Tone = .none, detail: String = "", hint: String = "") {
            self.label = label
            self.tone = tone
            self.detail = detail
            self.hint = hint
        }
    }

    public struct Computer: Identifiable, Sendable {
        public let id: String
        public let name: String
        public let platform: String
        public let status: Status

        public init(id: String, name: String, platform: String, status: Status) {
            self.id = id
            self.name = name
            self.platform = platform
            self.status = status
        }
    }

    public struct Labels: Sendable {
        public let here: String
        public let empty: String
        public let remove: String

        public init(here: String, empty: String, remove: String) {
            self.here = here
            self.empty = empty
            self.remove = remove
        }
    }

    private static let columns = 3
    private static let centre = 4
    private static let places = [3, 5, 1, 7, 0, 2, 6, 8]
    private let own: Computer
    private let linked: [Computer]
    private let labels: Labels
    private let remove: (String) -> Void
    @Environment(\.metrics) private var metrics
    @Environment(\.theme) private var theme

    public init(own: Computer, linked: [Computer], labels: Labels, remove: @escaping (String) -> Void) {
        self.own = own
        self.linked = linked
        self.labels = labels
        self.remove = remove
    }

    private var rows: [Int] {
        Set(([Self.centre] + Array(Self.places.prefix(linked.count))).map { $0 / Self.columns }).sorted()
    }

    public var body: some View {
        VStack(spacing: metrics.size(12)) {
            Grid(horizontalSpacing: metrics.size(12), verticalSpacing: metrics.size(12)) {
                ForEach(rows, id: \.self) { row in
                    GridRow {
                        ForEach(0..<Self.columns, id: \.self) { column in cell(row * Self.columns + column) }
                    }
                }
            }
            if linked.isEmpty { Text(verbatim: labels.empty).foregroundStyle(theme[.fgMuted]) }
        }
        .font(metrics.font(size: 11))
        .padding(.horizontal, metrics.size(16)).padding(.vertical, metrics.size(18))
        .frame(maxWidth: .infinity)
        .background(theme[.bgSunken], in: RoundedRectangle(cornerRadius: metrics.size(8)))
        .overlay(RoundedRectangle(cornerRadius: metrics.size(8))
            .stroke(theme[.borderSubtle], lineWidth: metrics.size(1)))
    }

    @ViewBuilder private func cell(_ position: Int) -> some View {
        if position == Self.centre {
            card(Computer(id: own.id, name: own.name, platform: own.platform, status: Status(label: labels.here)))
        } else if let index = Self.places.firstIndex(of: position), linked.indices.contains(index) {
            let computer = linked[index]
            card(computer).overlay(alignment: .topTrailing) { removeButton(computer) }
        } else {
            Color.clear.frame(maxWidth: .infinity, minHeight: metrics.size(1))
        }
    }

    private func removeButton(_ computer: Computer) -> some View {
        Button { remove(computer.id) } label: {
            Image(systemName: "xmark").font(metrics.font(size: 9)).foregroundStyle(theme[.fgFaint])
                .frame(width: metrics.size(22), height: metrics.size(22)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).padding(metrics.size(4))
        .accessibilityLabel(Text(verbatim: labels.remove.replacingOccurrences(of: "{name}", with: computer.name)))
    }

    private func card(_ computer: Computer) -> some View {
        VStack(spacing: 0) {
            monitor(computer)
            Rectangle().fill(theme[.borderStrong]).frame(width: metrics.size(10), height: metrics.size(8))
            Rectangle().fill(theme[.borderStrong]).frame(width: metrics.size(58), height: metrics.size(2))
        }
    }

    private func monitor(_ computer: Computer) -> some View {
        VStack(alignment: .leading, spacing: metrics.size(2)) {
            Text(verbatim: computer.name).font(metrics.font(size: 13, weight: 600)).foregroundStyle(theme[.fg])
                .lineLimit(1).padding(.trailing, metrics.size(16))
            Text(verbatim: computer.platform)
            HStack(spacing: metrics.size(6)) {
                if let dot = dot(computer.status.tone) {
                    Circle().fill(dot).frame(width: metrics.size(7), height: metrics.size(7))
                }
                Text(verbatim: computer.status.label).lineLimit(1)
            }
            .padding(.top, metrics.size(6)).help(computer.status.hint)
            if !computer.status.detail.isEmpty {
                Text(verbatim: computer.status.detail).font(metrics.font(size: 10)).lineLimit(3)
            }
        }
        .foregroundStyle(theme[.fgMuted])
        .padding(metrics.size(12)).frame(maxWidth: .infinity, minHeight: metrics.size(92), alignment: .leading)
        .background(computer.id == own.id ? theme[.panelHover] : theme[.panel],
                    in: RoundedRectangle(cornerRadius: metrics.size(8)))
        .overlay(RoundedRectangle(cornerRadius: metrics.size(8))
            .stroke(theme[.borderStrong], lineWidth: metrics.size(1)))
    }

    private func dot(_ tone: Tone) -> Color? {
        let colors: [Tone: Color] = [
            .online: theme[.statusWorking], .attention: theme[.statusWaiting], .off: theme[.statusStopped],
        ]
        return colors[tone]
    }
}
