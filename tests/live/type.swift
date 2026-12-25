// Types into one process alone: type.swift PID TEXT. A new line in the text is Enter.
import AppKit

let pid = pid_t(CommandLine.arguments[1])!
for letter in CommandLine.arguments[2] {
    let enter = letter == "\n"
    for down in [true, false] {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: enter ? 36 : 0, keyDown: down)!
        if !enter {
            let units = Array(String(letter).utf16)
            event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
        }
        event.flags = []
        event.postToPid(pid)
        usleep(15000)
    }
}
usleep(100000)
