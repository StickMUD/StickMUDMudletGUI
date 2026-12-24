// Clicks a point of a process's largest window: press.swift PID X Y
// The click goes to that process alone, and the real mouse does not move.
import AppKit

let pid = pid_t(CommandLine.arguments[1])!
var number = 0
var frame = CGRect.zero
for window in CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
where window[kCGWindowOwnerPID as String] as? pid_t == pid {
    let bounds = CGRect(dictionaryRepresentation: window[kCGWindowBounds as String] as! CFDictionary)!
    if bounds.width * bounds.height > frame.width * frame.height {
        frame = bounds
        number = window[kCGWindowNumber as String] as! Int
    }
}
let inside = CGPoint(x: Double(CommandLine.arguments[2])!, y: Double(CommandLine.arguments[3])!)

// Qt asks for the place in the window, which only this unlisted function sets.
typealias SetPlace = @convention(c) (CGEvent, CGPoint) -> Void
let setPlace = unsafeBitCast(dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGEventSetWindowLocation"), to: SetPlace.self)

for type in [NSEvent.EventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
    let event = NSEvent.mouseEvent(with: type, location: .zero, modifierFlags: [],
                                   timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: number, context: nil,
                                   eventNumber: 0, clickCount: 1, pressure: 1)!.cgEvent!
    event.location = CGPoint(x: frame.minX + inside.x, y: frame.minY + inside.y)
    setPlace(event, inside)
    event.setIntegerValueField(CGEventField(rawValue: 51)!, value: Int64(number))
    event.setIntegerValueField(.mouseEventWindowUnderMousePointer, value: Int64(number))
    event.setIntegerValueField(.mouseEventWindowUnderMousePointerThatCanHandleThisEvent, value: Int64(number))
    event.postToPid(pid)
    usleep(60000)
}
