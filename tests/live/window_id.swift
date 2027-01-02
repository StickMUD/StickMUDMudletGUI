// Prints the number of the largest window of a process, or of the one with a title, for screencapture -l.
// Usage: swift window_id.swift PID [TITLE]
import CoreGraphics
import Foundation

let given = Array(CommandLine.arguments.dropFirst())
let pid = Int(given.first ?? "") ?? 0
let title = given.count > 1 ? given[1] : nil
let windows = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []

func area(_ window: [String: Any]) -> Double {
    let bounds = window[kCGWindowBounds as String] as? [String: Double] ?? [:]
    return (bounds["Width"] ?? 0) * (bounds["Height"] ?? 0)
}

let shown = windows.filter {
    $0[kCGWindowOwnerPID as String] as? Int == pid && $0[kCGWindowIsOnscreen as String] as? Bool == true
        && (title == nil || $0[kCGWindowName as String] as? String == title)
}
guard let largest = shown.max(by: { area($0) < area($1) }), let id = largest[kCGWindowNumber as String] as? Int else {
    FileHandle.standardError.write("no window on screen for process \(pid)\n".data(using: .utf8)!)
    exit(1)
}
print(id)
