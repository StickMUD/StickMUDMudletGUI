// Clicks a point of a process's largest window: press.swift PID X Y
// Or takes the mouse from there to a second point: press.swift PID X Y X2 Y2. Qt follows a mouse that only moves in the
// app at the front alone, but also looks where it is when a button goes up. So this is a drag with the middle button.
// All of it goes to that process alone, and the real mouse does not move.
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
let places = CommandLine.arguments.dropFirst(2).map { Double($0)! }
let from = CGPoint(x: places[0], y: places[1])
let to = CGPoint(x: places[places.count - 2], y: places[places.count - 1])
let click: [(NSEvent.EventType, CGPoint)] = [(.mouseMoved, from), (.leftMouseDown, from), (.leftMouseUp, from)]
let drag: [(NSEvent.EventType, CGPoint)] = [(.otherMouseDown, from), (.otherMouseDragged, to), (.otherMouseUp, to)]

// Qt asks for the place in the window, which only this unlisted function sets.
typealias SetPlace = @convention(c) (CGEvent, CGPoint) -> Void
let setPlace = unsafeBitCast(dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGEventSetWindowLocation"), to: SetPlace.self)

for (type, inside) in places.count > 2 ? drag : click {
    let event = NSEvent.mouseEvent(with: type, location: .zero, modifierFlags: [],
                                   timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: number, context: nil,
                                   eventNumber: 0, clickCount: 1, pressure: 1)!.cgEvent!
    event.location = CGPoint(x: frame.minX + inside.x, y: frame.minY + inside.y)
    setPlace(event, inside)
    event.setIntegerValueField(CGEventField(rawValue: 51)!, value: Int64(number))
    event.setIntegerValueField(.mouseEventWindowUnderMousePointer, value: Int64(number))
    event.setIntegerValueField(.mouseEventWindowUnderMousePointerThatCanHandleThisEvent, value: Int64(number))
    if places.count > 2 {
        event.setIntegerValueField(.mouseEventButtonNumber, value: 2)
    }
    event.postToPid(pid)
    usleep(60000)
}
