//
//  OutlineState.swift
//  Tvali
//
//  Pure state for the Outline lens: which sections are collapsed, which row
//  is selected, and keyboard navigation over the visible rows.
//

import Foundation

nonisolated struct OutlineRow: Equatable, Sendable {
    let ref: NodeRef
    let title: String
    let level: Int
    let depth: Int
    let hasChildren: Bool
    let isCollapsed: Bool
}

nonisolated struct OutlineState: Sendable {

    /// Node keys of collapsed sections.
    private(set) var collapsed: Set<String> = []
    /// Node key of the selected row.
    private(set) var selection: String?
    /// The document these keys belong to; a new document resets the state.
    private(set) var documentKey: String?

    // MARK: Rows

    /// Rows currently visible (children of collapsed sections are hidden).
    func rows(for sections: [Section]) -> [OutlineRow] {
        var rows: [OutlineRow] = []
        func visit(_ sections: [Section], depth: Int) {
            for section in sections {
                let isCollapsed = collapsed.contains(section.ref.nodeKey)
                let title = section.heading.plainText.trimmingCharacters(in: .whitespacesAndNewlines)
                rows.append(OutlineRow(
                    ref: section.ref,
                    title: title.isEmpty ? "Untitled section" : title,
                    level: section.level,
                    depth: depth,
                    hasChildren: !section.children.isEmpty,
                    isCollapsed: isCollapsed
                ))
                if !isCollapsed {
                    visit(section.children, depth: depth + 1)
                }
            }
        }
        visit(sections, depth: 0)
        return rows
    }

    // MARK: Document changes

    /// Keeps collapse/selection across revisions of the same document,
    /// resets them for a new one.
    mutating func sync(documentKey: String?) {
        guard documentKey != self.documentKey else { return }
        self.documentKey = documentKey
        collapsed = []
        selection = nil
    }

    // MARK: Selection

    mutating func select(_ nodeKey: String?) {
        selection = nodeKey
    }

    /// Selects the row for `current` (the section being read), expanding
    /// collapsed ancestors so it is visible.
    mutating func reveal(_ current: NodeRef?, in sections: [Section]) {
        guard let current else { return }
        if let path = Self.path(to: current.nodeKey, in: sections) {
            for ancestor in path.dropLast() { collapsed.remove(ancestor) }
        }
        selection = current.nodeKey
    }

    /// j / k: move by `delta` visible rows, clamped.
    mutating func move(_ delta: Int, in sections: [Section], current: NodeRef?) {
        let visible = rows(for: sections)
        guard !visible.isEmpty else { return }
        let startKey = selection ?? current?.nodeKey
        let index = visible.firstIndex { $0.ref.nodeKey == startKey }
        let target: Int
        if let index {
            target = min(max(index + delta, 0), visible.count - 1)
        } else {
            target = delta >= 0 ? 0 : visible.count - 1
        }
        selection = visible[target].ref.nodeKey
    }

    mutating func selectFirst(in sections: [Section]) {
        selection = rows(for: sections).first?.ref.nodeKey
    }

    mutating func selectLast(in sections: [Section]) {
        selection = rows(for: sections).last?.ref.nodeKey
    }

    /// h: collapse the selected section; if it is already collapsed (or a
    /// leaf), move to its parent.
    mutating func collapseOrParent(in sections: [Section]) {
        guard let key = selection, let row = rows(for: sections).first(where: { $0.ref.nodeKey == key }) else { return }
        if row.hasChildren && !row.isCollapsed {
            collapsed.insert(key)
        } else if let path = Self.path(to: key, in: sections), path.count >= 2 {
            selection = path[path.count - 2]
        }
    }

    /// l: expand the selected section; if already expanded, move to its first child.
    mutating func expandOrChild(in sections: [Section]) {
        guard let key = selection, let section = Self.find(key, in: sections), !section.children.isEmpty else { return }
        if collapsed.contains(key) {
            collapsed.remove(key)
        } else {
            selection = section.children.first?.ref.nodeKey
        }
    }

    mutating func toggle(_ nodeKey: String) {
        if collapsed.contains(nodeKey) {
            collapsed.remove(nodeKey)
        } else {
            collapsed.insert(nodeKey)
        }
    }

    /// The selected section's ref, if it still exists.
    func selectedRef(in sections: [Section]) -> NodeRef? {
        guard let selection else { return nil }
        return Self.find(selection, in: sections)?.ref
    }

    // MARK: Tree helpers

    /// Node keys from the root down to `nodeKey` (inclusive).
    static func path(to nodeKey: String, in sections: [Section]) -> [String]? {
        for section in sections {
            if section.ref.nodeKey == nodeKey { return [nodeKey] }
            if let sub = path(to: nodeKey, in: section.children) {
                return [section.ref.nodeKey] + sub
            }
        }
        return nil
    }

    static func find(_ nodeKey: String, in sections: [Section]) -> Section? {
        for section in sections {
            if section.ref.nodeKey == nodeKey { return section }
            if let found = find(nodeKey, in: section.children) { return found }
        }
        return nil
    }
}
