import AppKit
import ApplicationServices

// Default to the isolated bundle; opt in to the signed app to avoid new TCC identities.
let env = ProcessInfo.processInfo.environment
let signed = (env["DUALPANE_SIGNED_TEST"] ?? env["COMMANDER_SIGNED_TEST"]) == "1"
let bundle = signed ? "se.jimmy.dubbelkommando" : "se.jimmy.dubbelkommando.musprov"
guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first else {
    fatalError("Starta rätt DualPane-app först")
}

func value(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
    var result: CFTypeRef?
    AXUIElementCopyAttributeValue(element, key as CFString, &result)
    return result
}

func point(_ element: AXUIElement) -> CGPoint? {
    guard let raw = value(element, kAXPositionAttribute), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
    var position = CGPoint.zero
    return AXValueGetValue(raw as! AXValue, .cgPoint, &position) ? position : nil
}

func center(_ element: AXUIElement) -> CGPoint? {
    guard let origin = point(element), let raw = value(element, kAXSizeAttribute), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
    var size = CGSize.zero
    guard AXValueGetValue(raw as! AXValue, .cgSize, &size) else { return nil }
    return CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)
}

func walk(_ element: AXUIElement) {
    let role = value(element, kAXRoleAttribute) as? String ?? ""
    let title = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute]
        .compactMap { value(element, $0) as? String }.filter { !$0.isEmpty }
    if !title.isEmpty, let position = point(element) {
        print("\(Int(position.x)),\(Int(position.y)) \(role) \(title.joined(separator: " | "))")
    }
    (value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []).forEach(walk)
}

let args = Array(CommandLine.arguments.dropFirst())
let root = AXUIElementCreateApplication(app.processIdentifier)
func matches(_ el: AXUIElement, _ label: String) -> [AXUIElement] {
    let direct = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute]
        .contains { (value(el, $0) as? String) == label }
    return (direct ? [el] : []) + (value(el, kAXChildrenAttribute) as? [AXUIElement] ?? []).flatMap { matches($0, label) }
}
if args.first == "drag", args.count >= 3 {
    let side = args[2] == "left" ? "vänster" : "höger"
    guard app.isActive, let file = matches(root, args[1]).first, let start = center(file),
          let field = matches(root, "Sök i \(side) panel").first, let top = center(field) else {
        fatalError("Källa eller mål för dragprovet hittades inte")
    }
    let end = CGPoint(x: top.x, y: top.y + 230)
    let command = args.contains("cmd")
    var flags: CGEventFlags = []
    func send(_ kind: CGEventType, _ point: CGPoint) {
        let action = CGEvent(mouseEventSource: nil, mouseType: kind, mouseCursorPosition: point, mouseButton: .left)
        action?.flags = flags
        action?.setIntegerValueField(.mouseEventClickState, value: 1)
        action?.post(tap: .cghidEventTap)
    }
    send(.mouseMoved, start)
    send(.leftMouseDown, start)
    Thread.sleep(forTimeInterval: 0.12)
    for step in 1...28 {
        if step == 7 && command {
            flags = .maskCommand
            let key = CGEvent(keyboardEventSource: nil, virtualKey: 55, keyDown: true)
            key?.type = .flagsChanged
            key?.flags = flags
            key?.post(tap: .cghidEventTap)
        }
        let t = CGFloat(step) / 28
        send(.leftMouseDragged, CGPoint(x: start.x + t * (end.x - start.x), y: start.y + t * (end.y - start.y)))
        Thread.sleep(forTimeInterval: 0.018)
    }
    Thread.sleep(forTimeInterval: 0.18)
    send(.leftMouseUp, end)
    if command {
        Thread.sleep(forTimeInterval: 0.20)
        let key = CGEvent(keyboardEventSource: nil, virtualKey: 55, keyDown: false)
        key?.type = .flagsChanged
        key?.post(tap: .cghidEventTap)
    }
} else if args.first == "press", let label = args.dropFirst().first {
    let candidates = matches(root, label)
    let control = args.contains("button") ? candidates.first { value($0, kAXRoleAttribute) as? String == "AXButton" } : candidates.first
    guard app.isActive, let control,
          AXUIElementPerformAction(control, kAXPressAction as CFString) == .success else {
        fatalError("Kontrollen kunde inte aktiveras: \(label)")
    }
} else if args.first == "click" || args.first == "label" {
    guard app.isActive else { fatalError("Testappen måste vara i förgrunden") }
    let location: CGPoint
    if args.first == "label", args.count >= 2 {
        let candidates = matches(root, args[1])
        let index = args.contains("second") ? 1 : 0
        guard candidates.indices.contains(index), let p = center(candidates[index]) else { fatalError("Kontrollen hittades inte: \(args[1])") }
        location = p
    } else {
        guard args.count >= 3, let x = Double(args[1]), let y = Double(args[2]) else { fatalError("Ange x och y") }
        location = CGPoint(x: x, y: y)
    }
    let right = args.contains("right")
    let button: CGMouseButton = right ? .right : .left
    let (down, up): (CGEventType, CGEventType) = right ? (.rightMouseDown, .rightMouseUp) : (.leftMouseDown, .leftMouseUp)
    let modifier: CGEventFlags = args.contains("cmd") ? .maskCommand : (args.contains("shift") ? .maskShift : [])
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: location, mouseButton: button)?.post(tap: .cghidEventTap)
    for n in 1...(args.contains("double") ? 2 : 1) {
        for type in [down, up] {
            let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: location, mouseButton: button)
            event?.flags = modifier
            event?.setIntegerValueField(.mouseEventClickState, value: Int64(n))
            event?.post(tap: .cghidEventTap)
            Thread.sleep(forTimeInterval: 0.045)
        }
    }
} else {
    (value(root, kAXWindowsAttribute) as? [AXUIElement] ?? []).forEach(walk)
}
