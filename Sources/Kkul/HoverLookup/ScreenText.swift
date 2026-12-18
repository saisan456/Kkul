import AppKit
import ApplicationServices
import KkulKit
import ScreenCaptureKit
import os

/// Hover lookup's log: `log stream --predicate 'subsystem == "com.sai.kkul"'` shows each step.
let lookupLog = Logger(subsystem: "com.sai.kkul", category: "lookup")

/// Text under the pointer in any app (S-036): first through macOS accessibility (real text),
/// then, for pictures of text like video subtitles, by reading the screen around the pointer.
/// Points are global, origin at the top left of the main display (the accessibility convention).
enum ScreenText {
    /// A line of text around the pointer, the pointer's UTF-16 offset in it, and how to find
    /// where a range of it sits on screen.
    struct Hit {
        let text: String
        let offset: Int
        let bounds: (NSRange) -> CGRect?
        let fromScreen: Bool
    }

    // MARK: Accessibility

    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Asks macOS to let Kkul read other apps' text (System Settings > Privacy & Security > Accessibility).
    static func askForAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func accessibilityText(at point: CGPoint) -> Hit? {
        let system = AXUIElementCreateSystemWide()
        var found: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &found) == .success,
              let element = found else { return nil }
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        // Kkul's own popup never looks itself up.
        if pid == ProcessInfo.processInfo.processIdentifier, NSApp.windows.contains(where: { $0 is LookupPanel && $0.isVisible && $0.frame.contains(NSEvent.mouseLocation) }) {
            return nil
        }
        wakeAccessibility(of: pid)
        var position = point
        guard let pointValue = AXValueCreate(.cgPoint, &position) else { return nil }
        var rangeValue: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXRangeForPositionParameterizedAttribute as CFString,
                                                         pointValue, &rangeValue) == .success,
              let rangeValue, CFGetTypeID(rangeValue) == AXValueGetTypeID() else {
            // Web views (Safari, Mail, Chrome, most Electron apps) answer through text markers instead.
            return webText(at: point, near: element)
        }
        var range = CFRange()
        guard AXValueGetValue(rangeValue as! AXValue, .cfRange, &range), range.location >= 0 else { return nil }
        var countValue: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXNumberOfCharactersAttribute as CFString, &countValue)
        let total = (countValue as? Int) ?? (range.location + 60)
        // A window of text around the pointer: enough for the word and its sentence.
        let start = max(0, range.location - 80)
        var window = CFRange(location: start, length: max(0, min(total, range.location + 80) - start))
        guard window.length > 0, let windowValue = AXValueCreate(.cfRange, &window) else { return nil }
        var stringValue: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString,
                                                         windowValue, &stringValue) == .success,
              let text = stringValue as? String, !text.isEmpty else { return nil }
        return Hit(text: text, offset: range.location - start, bounds: { local in
            var target = CFRange(location: start + local.location, length: local.length)
            guard let targetValue = AXValueCreate(.cfRange, &target) else { return nil }
            var boundsValue: CFTypeRef?
            guard AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString,
                                                             targetValue, &boundsValue) == .success,
                  let boundsValue, CFGetTypeID(boundsValue) == AXValueGetTypeID() else { return nil }
            var rect = CGRect.zero
            guard AXValueGetValue(boundsValue as! AXValue, .cgRect, &rect), rect.width > 0 else { return nil }
            return rect
        }, fromScreen: false)
    }

    /// Chromium apps (Chrome, Arc, Edge, Electron apps like Discord) build their text tree only
    /// when an assistive app asks, so ask once per app.
    @MainActor private static var woken: Set<pid_t> = []

    private static func wakeAccessibility(of pid: pid_t) {
        guard pid != ProcessInfo.processInfo.processIdentifier, !woken.contains(pid) else { return }
        woken.insert(pid)
        let app = AXUIElementCreateApplication(pid)
        if AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue) != .success {
            AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        }
        lookupLog.notice("asked app \(pid) for its text tree")
    }

    // MARK: Web views

    /// Text under the pointer in a web view, through WebKit's text markers: the line at the
    /// pointer, the pointer's offset in it, and bounds by walking markers along the line.
    private static func webText(at point: CGPoint, near element: AXUIElement) -> Hit? {
        // Text-marker calls answer on the web area, or on any element inside it.
        var candidates = [element]
        var current = element
        for _ in 0..<12 {
            var parent: CFTypeRef?
            guard AXUIElementCopyAttributeValue(current, kAXParentAttribute as CFString, &parent) == .success,
                  let parent, CFGetTypeID(parent) == AXUIElementGetTypeID() else { break }
            current = parent as! AXUIElement
            var role: CFTypeRef?
            AXUIElementCopyAttributeValue(current, kAXRoleAttribute as CFString, &role)
            if (role as? String) == "AXWebArea" { candidates.append(current); break }
        }
        var position = point
        guard let pointValue = AXValueCreate(.cgPoint, &position) else { return nil }
        for area in candidates.reversed() {
            guard let marker = parameterized(area, "AXTextMarkerForPosition", pointValue),
                  let line = parameterized(area, "AXLineTextMarkerRangeForTextMarker", marker),
                  let text = parameterized(area, "AXStringForTextMarkerRange", line) as? String, !text.isEmpty,
                  let lineStart = parameterized(area, "AXStartTextMarkerForTextMarkerRange", line) else { continue }
            let before = parameterized(area, "AXTextMarkerRangeForUnorderedTextMarkers", [lineStart, marker] as CFArray)
                .flatMap { parameterized(area, "AXStringForTextMarkerRange", $0) as? String } ?? ""
            let offset = before.utf16.count
            return Hit(text: text, offset: offset, bounds: { range in
                guard let start = moved(lineStart, by: range.location, in: area),
                      let end = moved(start, by: range.length, in: area),
                      let markers = parameterized(area, "AXTextMarkerRangeForUnorderedTextMarkers", [start, end] as CFArray),
                      let boundsValue = parameterized(area, "AXBoundsForTextMarkerRange", markers),
                      CFGetTypeID(boundsValue) == AXValueGetTypeID() else { return nil }
                var rect = CGRect.zero
                guard AXValueGetValue(boundsValue as! AXValue, .cgRect, &rect), rect.width > 0 else { return nil }
                return rect
            }, fromScreen: false)
        }
        return nil
    }

    private static func parameterized(_ element: AXUIElement, _ attribute: String, _ parameter: CFTypeRef) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, attribute as CFString, parameter, &value) == .success else { return nil }
        return value
    }

    /// A marker `count` characters on: by index when the app supports it (one call), else step by step.
    private static func moved(_ marker: CFTypeRef, by count: Int, in area: AXUIElement) -> CFTypeRef? {
        if let index = parameterized(area, "AXIndexForTextMarker", marker) as? Int,
           let moved = parameterized(area, "AXTextMarkerForIndex", (index + count) as CFNumber) {
            return moved
        }
        return advance(marker, by: count, in: area)
    }

    /// A text marker moved forward by `count` characters.
    private static func advance(_ marker: CFTypeRef, by count: Int, in area: AXUIElement) -> CFTypeRef? {
        var current = marker
        for _ in 0..<max(0, count) {
            guard let next = parameterized(area, "AXNextTextMarkerForTextMarker", current) else { return nil }
            current = next
        }
        return current
    }

    // MARK: Reading the screen

    static var canRecordScreen: Bool { CGPreflightScreenCaptureAccess() }

    /// Asks macOS to let Kkul read the screen (System Settings > Privacy & Security > Screen Recording).
    static func askForScreenRecording() { _ = CGRequestScreenCaptureAccess() }

    /// The last strip read, reused while the pointer moves along it (subtitles): moving from word
    /// to word then needs no new capture.
    @MainActor private static var lastStrip: (rect: CGRect, lines: [RecognizedLine], time: Date)?

    /// Reads a strip of the screen around the pointer and finds the line and character under it.
    static func recognizedText(at point: CGPoint) async -> Hit? {
        if let cached = lastStrip, Date().timeIntervalSince(cached.time) < 1.5,
           cached.rect.insetBy(dx: 60, dy: 20).contains(point) {
            return hit(at: point, in: cached.lines, strip: cached.rect)
        }
        guard canRecordScreen else { lookupLog.notice("screen reading: no permission"); return nil }
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
              let display = content.displays.first(where: { $0.frame.contains(point) }) else {
            lookupLog.notice("screen reading: no display at the pointer")
            return nil
        }
        let own = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: own, exceptingWindows: [])
        let strip = CGRect(x: point.x - 360, y: point.y - 50, width: 720, height: 100)
            .intersection(display.frame)
        guard !strip.isNull, strip.width > 40 else { return nil }
        let local = strip.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
        let config = SCStreamConfiguration()
        let scale = CGFloat(filter.pointPixelScale)
        config.sourceRect = local
        config.width = Int(local.width * scale)
        config.height = Int(local.height * scale)
        config.showsCursor = false
        guard let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) else {
            lookupLog.notice("screen reading: capture failed")
            return nil
        }
        guard let lines = try? await TextRecognizer.linesWithBoxes(in: image) else {
            return nil
        }
        lastStrip = (strip, lines, Date())
        return hit(at: point, in: lines, strip: strip)
    }

    private static func hit(at point: CGPoint, in lines: [RecognizedLine], strip: CGRect) -> Hit? {
        // Vision's space is normalized with the origin at the bottom left.
        let normalized = CGPoint(x: (point.x - strip.minX) / strip.width, y: 1 - (point.y - strip.minY) / strip.height)
        for line in lines {
            guard let offset = line.offset(at: normalized) else { continue } // grid: ok a text offset, not layout
            return Hit(text: line.text, offset: offset, bounds: { range in
                let box = line.box(for: range)
                guard !box.isNull else { return nil }
                return CGRect(x: strip.minX + box.minX * strip.width, y: strip.minY + (1 - box.maxY) * strip.height,
                              width: box.width * strip.width, height: box.height * strip.height)
            }, fromScreen: true)
        }
        return nil
    }
}
