import SwiftUI
import Tatami

/// A dependency-free, offline demo of ``Masonry``: 400 cells with mixed aspect
/// ratios, adaptive columns, and ratio clamping. Drop it into any app or
/// preview to see the layout behave:
///
/// ```swift
/// import TatamiDemo
///
/// struct ContentView: View {
///     var body: some View { MasonryDemoView() }
/// }
/// ```
public struct MasonryDemoView: View {
    public struct Item: Identifiable {
        public let id: Int
        public let ratio: Double
        public let hue: Double
    }

    private static let ratios: [Double] = [1, 16 / 9, 9 / 16, 4 / 3, 3 / 4, 21 / 9, 2 / 3, 1]

    @State private var grouped = false
    @State private var split = false
    @State private var width: CGFloat = 0
    private let items: [Item]

    public init(itemCount: Int = 400) {
        self.items = (0..<max(0, itemCount)).map { index in
            Item(
                id: index,
                ratio: Self.ratios[index % Self.ratios.count],
                hue: Double((index * 37) % 360) / 360
            )
        }
    }

    public var body: some View {
        VStack {
            HStack(spacing: 24) {
                Toggle("Sections", isOn: self.$grouped)
                Toggle("Gap", isOn: self.$split)
            }
            .toggleStyle(.switch)
            .padding(.horizontal)
            if self.grouped {
                Masonry(sections: self.sections, aspectRatio: \.ratio) { item in
                    DemoCell(item: item)
                } header: { section in
                    Text("Group \(section.id + 1)")
                        .font(.headline)
                        .padding(.vertical, 8)
                } footer: { section in
                    Text("\(section.items.count) cells")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                }
                .masonrySectionSpacing(16)
            } else {
                Masonry(self.items, aspectRatio: \.ratio) { item in
                    DemoCell(item: item)
                }
            }
        }
        .masonryColumns(.adaptive(minWidth: 110))
        .masonrySpacing(4)
        .masonryGap(32, startingAt: self.split ? (self.width - 8) * 0.55 : nil)
        .masonryClampRatio((9.0 / 16.0)...(16.0 / 9.0))
        .contentMargins(.horizontal, 4, for: .scrollContent)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            self.width = width
        }
    }

    private var sections: [MasonrySection<Int, ArraySlice<Item>>] {
        stride(from: 0, to: self.items.count, by: 40).map { start in
            MasonrySection(id: start / 40, items: self.items[start...].prefix(40))
        }
    }
}

private struct DemoCell: View {
    let item: MasonryDemoView.Item

    @Environment(\.masonryCellSize) private var cellSize

    var body: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(
                LinearGradient(
                    colors: [
                        Color(hue: self.item.hue, saturation: 0.55, brightness: 0.95),
                        Color(hue: self.item.hue, saturation: 0.75, brightness: 0.7),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay {
                VStack(spacing: 2) {
                    Text("#\(self.item.id)")
                        .font(.caption.bold())
                    Text(self.ratioLabel)
                        .font(.caption2)
                    Text("\(Int(self.cellSize.width))×\(Int(self.cellSize.height))")
                        .font(.caption2)
                        .opacity(0.7)
                }
                .foregroundStyle(.white)
            }
    }

    private var ratioLabel: String {
        String(format: "%.2f", self.item.ratio)
    }
}
