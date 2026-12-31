import Foundation

public enum CaptureChannelKind: String, Sendable {
    case accessibilityDiff = "AX 精准"
    case pasteboardCommit = "剪贴板"
    case compatibleFallback = "兼容捕获"
}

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
    /// Computes the exact newly inserted UTF-16 range and substring when `after` changed from `before`.
    /// Supports:
    /// 1. Appending at the end or inserting in the middle of an existing document.
    /// 2. Replacing a previously selected range (`selectedUTF16Length > 0`), even when the new speech
    ///    text is shorter than the replaced selection.
    /// 3. Doubao replacing an earlier rough ASR draft with an organized Chinese version (always diffed
    ///    against the pre-recording `before` snapshot).
    public static func computeInsertion(
        before: String,
        after: String,
        preferredInsertionUTF16Offset: Int? = nil,
        selectedUTF16Length: Int = 0
    ) -> TextInsertionDelta? {
        guard before != after else { return nil }

        let rawOldUnits = Array(before.utf16)
        let newUnits = Array(after.utf16)

        // If user had an active selection before speaking, strip that selected range from `before`
        // so replacing a long selection with a shorter dictated phrase is treated as a clean insertion.
        let oldUnits: [UInt16]
        if selectedUTF16Length > 0,
           let offset = preferredInsertionUTF16Offset,
           offset >= 0,
           offset + selectedUTF16Length <= rawOldUnits.count {
            var stripped = rawOldUnits
            stripped.removeSubrange(offset..<(offset + selectedUTF16Length))
            oldUnits = stripped
        } else {
            oldUnits = rawOldUnits
        }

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

    /// Computes a revision-aware adaptive debounce so VoiceBridge ALWAYS waits for Doubao's
    /// smart-organization pass to finish before translating, while firing rapidly once a
    /// polished revision lands.
    public static func computeAdaptiveDebounceSeconds(
        channel: CaptureChannelKind,
        textLength: Int,
        revisionCount: Int = 1,
        baseDebounceMs: Int,
        adaptiveEnabled: Bool
    ) -> Double {
        let clampedBase = Double(max(250, baseDebounceMs)) / 1000.0
        guard adaptiveEnabled else { return clampedBase }

        switch channel {
        case .pasteboardCommit:
            // Doubao typically commits the organized text via Cmd+V as a polished block.
            return revisionCount >= 2 ? min(clampedBase, 0.22) : min(clampedBase, 0.34)
        case .compatibleFallback:
            return 0.15
        case .accessibilityDiff:
            if revisionCount >= 2 {
                // Observed an in-place rewrite (Doubao replaced raw ASR draft with organized text) -> translate fast!
                return min(clampedBase, 0.24)
            }
            // Only seen first draft so far: give Doubao enough time to finish smart organization.
            if textLength <= 14 {
                return min(clampedBase, 0.52)
            } else {
                return clampedBase
            }
        }
    }
}
