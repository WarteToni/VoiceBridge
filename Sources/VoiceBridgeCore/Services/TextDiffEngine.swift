import Foundation

public struct TextInsertionDelta: Equatable, Sendable {
    /// UTF-16 offset where the newly inserted text starts (matches macOS AXSelectedTextRange).
    public let utf16Location: Int
    /// UTF-16 length of the newly inserted text.
    public let utf16Length: Int
    /// The newly inserted text substring.
    public let insertedText: String

    public init(utf16Location: Int, utf16Length: Int, insertedText: String) {
        self.utf16Location = utf16Location
        self.utf16Length = utf16Length
        self.insertedText = insertedText
    }
}

public enum TextDiffEngine {
    /// Computes the exact newly inserted UTF-16 range and substring when `after` grew from `before`.
    /// Works reliably for appending at the end, inserting in the middle of an email, or when Doubao
    /// replaces an earlier rough ASR draft with a newly organized Chinese document (always diffed
    /// against the pre-recording `before` snapshot).
    public static func computeInsertion(
        before: String,
        after: String,
        preferredInsertionUTF16Offset: Int? = nil
    ) -> TextInsertionDelta? {
        guard before != after else { return nil }

        let oldUnits = Array(before.utf16)
        let newUnits = Array(after.utf16)
        guard newUnits.count > oldUnits.count else { return nil }

        // Common prefix length
        var prefix = 0
        let maxPrefixLimit: Int
        if let preferred = preferredInsertionUTF16Offset {
            maxPrefixLimit = min(oldUnits.count, newUnits.count, max(0, preferred))
        } else {
            maxPrefixLimit = min(oldUnits.count, newUnits.count)
        }

        while prefix < maxPrefixLimit && oldUnits[prefix] == newUnits[prefix] {
            prefix += 1
        }

        // Common suffix length (cannot overlap prefix)
        var suffix = 0
        let maxSuffix = min(oldUnits.count - prefix, newUnits.count - prefix)
        while suffix < maxSuffix
            && oldUnits[oldUnits.count - 1 - suffix] == newUnits[newUnits.count - 1 - suffix] {
            suffix += 1
        }

        let start = prefix
        let end = newUnits.count - suffix
        guard end > start else { return nil }

        let insertedSlice = Array(newUnits[start..<end])
        let inserted = String(decoding: insertedSlice, as: UTF16.self)
        guard !inserted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        return TextInsertionDelta(
            utf16Location: start,
            utf16Length: end - start,
            insertedText: inserted
        )
    }
}
