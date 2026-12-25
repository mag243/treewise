import XCTest

#if canImport(AppKit)
    import AppKit

    /// Words on the Mac that lose their end, where nothing says what is left out.
    extension UIReviewChecks {
        /// What a checkbox takes beside its title, and what a small one takes.
        private static let checkboxRoom: CGFloat = 22
        private static let smallCheckboxRoom: CGFloat = 18
        /// How much wider than its room a text may measure before it counts as cut.
        private static let wordsSlack: CGFloat = 3
        /// The least height of a checkbox with its text in the system's size; a lower one is a
        /// small control. XCTest gives a checkbox 18 points and a small one 16.
        private static let regularHeight: CGFloat = 17

        static func cutWords(_ placed: [Placed]) -> [UIReviewFinding] {
            cutCheckboxes(placed) + cutSentences(placed) + untitled(placed)
        }

        /// A button that was given no title, which AppKit then names "Button".
        private static func untitled(_ placed: [Placed]) -> [UIReviewFinding] {
            placed.compactMap { item in
                let button = item.snapshot
                guard [.button, .checkBox, .radioButton].contains(button.elementType),
                    button.title == "Button"
                else { return nil }
                return finding("untitled", button, "shows AppKit's own title")
            }
        }

        /// A checkbox whose title is wider than the checkbox. macOS cuts its end, whatever it
        /// is asked, so a long name in it is shortened by Treewise, in its middle (ADR 0200).
        private static func cutCheckboxes(_ placed: [Placed]) -> [UIReviewFinding] {
            placed.compactMap { item in
                let box = item.snapshot
                guard box.elementType == .checkBox, !box.title.isEmpty,
                    box.frame.height < 2 * regularHeight
                else { return nil }
                let isSmall = box.frame.height < regularHeight
                let size = isSmall ? NSFont.smallSystemFontSize : NSFont.systemFontSize
                let needs =
                    width(of: box.title, size: size)
                    + (isSmall ? smallCheckboxRoom : checkboxRoom)
                guard needs > box.frame.width + wordsSlack else { return nil }
                return finding(
                    "cutCheckbox", box, "needs \(Int(needs)) in \(Int(box.frame.width))")
            }
        }

        /// A sentence on one line that is wider than its room, so its end is missing. Measured
        /// in the small size, that of notes, which a larger text needs more than.
        private static func cutSentences(_ placed: [Placed]) -> [UIReviewFinding] {
            placed.compactMap { item in
                let text = item.snapshot
                guard text.elementType == .staticText, let words = text.value as? String,
                    words.hasSuffix("."), words.contains(" "),
                    text.frame.height < 2 * NSFont.smallSystemFontSize
                else { return nil }
                let needs = width(of: words, size: NSFont.smallSystemFontSize)
                guard needs > text.frame.width + wordsSlack else { return nil }
                return finding(
                    "cutSentence", text, "needs \(Int(needs)) in \(Int(text.frame.width))")
            }
        }

        private static func width(of words: String, size: CGFloat) -> CGFloat {
            (words as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size)])
                .width
        }
    }
#endif
