import Foundation

/// Which verses in a list are chosen. Works like a Mac list: click for one,
/// Shift-click for everything in between, ⌘-click to add or remove single verses.
struct VerseSelection: Equatable {
    private(set) var indices: Set<Int> = []
    /// Where a Shift-click measures from.
    private var anchor: Int?

    init() {}
    init(_ indices: Set<Int>) {
        self.indices = indices
        anchor = indices.min()
    }

    var isEmpty: Bool { indices.isEmpty }
    var isMultiple: Bool { indices.count > 1 }
    var first: Int? { indices.min() }

    mutating func click(_ index: Int, shift: Bool = false, command: Bool = false) {
        if shift, let anchor {
            let range = Set(min(anchor, index)...max(anchor, index))
            indices = command ? indices.union(range) : range
        } else if command {
            if indices.contains(index) {
                // Something always stays chosen, so Preview never empties by accident.
                if indices.count > 1 { indices.remove(index) }
            } else {
                indices.insert(index)
            }
            anchor = index
        } else {
            indices = [index]
            anchor = index
        }
    }

    /// "1-3,7" → 1, 2, 3, 7. Half-typed text such as "4-" counts as 4.
    static func verseNumbers(_ text: String) -> Set<Int> {
        let longest = 176 // Psalm 119
        var result = Set<Int>()
        for part in text.split(separator: ",") {
            let ends = part.split(separator: "-").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            guard let first = ends.first else { continue }
            let last = ends.count > 1 ? ends[1] : first
            let low = max(1, min(first, last)), high = min(longest, max(first, last))
            if low <= high { result.formUnion(low...high) }
        }
        return result
    }

    /// 1, 2, 3, 7 → "1-3,7"
    static func text(_ numbers: some Sequence<Int>) -> String {
        var runs: [(Int, Int)] = []
        for number in Set(numbers).sorted() {
            if let last = runs.last, last.1 + 1 == number { runs[runs.count - 1].1 = number } else { runs.append((number, number)) }
        }
        return runs.map { $0.0 == $0.1 ? "\($0.0)" : "\($0.0)-\($0.1)" }.joined(separator: ",")
    }
}

extension ScriptureVerse {
    /// "John 3:16-18,20" or, across chapters, "John 3:16; Romans 8:28". Only names verses that are there.
    static func citation(_ verses: [ScriptureVerse]) -> String {
        var groups: [(book: String, chapter: Int, verses: [Int])] = []
        for verse in verses {
            if let last = groups.last, last.book == verse.book, last.chapter == verse.chapter {
                groups[groups.count - 1].verses.append(verse.verse)
            } else {
                groups.append((verse.book, verse.chapter, [verse.verse]))
            }
        }
        return groups.map { "\($0.book) \($0.chapter):\(VerseSelection.text($0.verses))" }.joined(separator: "; ")
    }
}
