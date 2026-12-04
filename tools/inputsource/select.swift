// Selects a keyboard input source and prints the one that was selected before, so the
// caller can select that one again (tools/build.sh, ADR 0167). XCUITest types by looking
// up each character's key in the current input source, and some sources lose characters
// that way: U.S. International – PC drops every lowercase `c`.
//
//   swift tools/inputsource/select.swift <input source id>
//
// The id is a source's kTISPropertyInputSourceID, such as com.apple.keylayout.ABC. A
// source that is not in the user's list yet is added to it first.

import Carbon

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("select.swift: \(message)\n".utf8))
    exit(1)
}

/// The id of `source`.
func identifier(of source: TISInputSource) -> String? {
    guard let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else {
        return nil
    }
    return Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
}

/// The installed source with `id`, in the user's list or not.
func source(_ id: String) -> TISInputSource? {
    let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
    let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource]
    return list?.first
}

let arguments = CommandLine.arguments.dropFirst()
guard arguments.count == 1, let wanted = arguments.first else {
    fail("usage: select.swift <input source id>")
}
let previous = identifier(of: TISCopyCurrentKeyboardInputSource().takeRetainedValue())
guard let target = source(wanted) else { fail("no input source \(wanted)") }
if TISEnableInputSource(target) != noErr { fail("could not add \(wanted) to the list") }
if TISSelectInputSource(target) != noErr { fail("could not select \(wanted)") }
print(previous ?? "")
