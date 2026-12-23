//
//  NavigatorView.swift
//  FountainUI
//
//  The document outline shown in a sidebar: scene headings and `#` sections.
//  Selecting a row reports the heading via `onSelect` (the host jumps the
//  editor's caret), and the heading containing the caret is highlighted.
//

import SwiftUI
import FountainKit

public struct NavigatorView: View {
    let items: [OutlineItem]
    /// The heading currently containing the caret, highlighted in the list.
    let currentID: OutlineItem.ID?
    let onSelect: (OutlineItem) -> Void

    public init(items: [OutlineItem],
                currentID: OutlineItem.ID?,
                onSelect: @escaping (OutlineItem) -> Void) {
        self.items = items
        self.currentID = currentID
        self.onSelect = onSelect
    }

    public var body: some View {
        Group {
            if items.isEmpty {
                ContentUnavailableView(
                    "No Headings",
                    systemImage: "list.bullet.indent",
                    description: Text("Scene headings and # sections will appear here as you write.")
                )
            } else {
                ScrollViewReader { proxy in
                    List {
                        ForEach(items) { item in
                            row(for: item)
                                .id(item.id)
                                .listRowBackground(
                                    item.id == currentID
                                        ? Color.accentColor.opacity(0.20)
                                        : Color.clear
                                )
                        }
                    }
                    .listStyle(.sidebar)
                    .onChange(of: currentID) { _, newValue in
                        guard let newValue else { return }
                        withAnimation(.easeInOut(duration: 0.15)) {
                            proxy.scrollTo(newValue, anchor: .center)
                        }
                    }
                }
            }
        }
        .navigationTitle("Navigator")
    }

    private func row(for item: OutlineItem) -> some View {
        let isCurrent = item.id == currentID
        return Button {
            onSelect(item)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: item.isScene ? "film" : "number")
                    .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .font(.caption)
                Text(item.title)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .font((item.isScene || isCurrent) ? .callout.weight(.semibold) : .callout)
                    .foregroundStyle(item.isScene || isCurrent ? .primary : .secondary)
                Spacer(minLength: 0)
                if let number = item.sceneNumber {
                    Text(number)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.leading, CGFloat(item.indentLevel) * 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
