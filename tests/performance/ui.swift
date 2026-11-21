import AppKit
import ApplicationServices

let args = Array(CommandLine.arguments.dropFirst())
let realID = "se.jimmy.dubbelkommando"
let env = ProcessInfo.processInfo.environment
let signed = (env["DUALPANE_SIGNED_TEST"] ?? env["COMMANDER_SIGNED_TEST"]) == "1"
guard args.count == 4, (args[1].hasPrefix(realID + ".perf") || (signed && args[1] == realID)),
      args[2].contains("/Testfiler/"), args[3].contains("/Testfiler/") else {
    fatalError("Ange testbundle, test-bundle-ID, stor mapp och motpanel – båda under Testfiler")
}
precondition(NSRunningApplication.runningApplications(withBundleIdentifier: args[1]).isEmpty, "Stäng DualPane normalt före startmätningen")
func footprint(_ pid: pid_t) -> Double {
    var usage = rusage_info_v4()
    let rc = withUnsafeMutablePointer(to: &usage) {
        $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
    }
    precondition(rc == 0)
    return Double(usage.ri_phys_footprint) / 1048576
}
let start = ProcessInfo.processInfo.systemUptime
func wait<T>(_ label: String, _ check: () -> T?) -> T {
    let deadline = ProcessInfo.processInfo.systemUptime + 12
    while ProcessInfo.processInfo.systemUptime < deadline {
        if let found = check() { return found }
        Thread.sleep(forTimeInterval: 0.012)
    }
    fatalError("Tidsgräns: \(label)")
}
func ms(_ from: Double) -> String { String(format: "%.0f ms", 1000 * (ProcessInfo.processInfo.systemUptime - from)) }
func value(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
    var raw: CFTypeRef?
    AXUIElementCopyAttributeValue(element, key as CFString, &raw)
    return raw
}
func children(_ el: AXUIElement) -> [AXUIElement] { value(el, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
func find(_ el: AXUIElement, _ predicate: (AXUIElement) -> Bool) -> AXUIElement? {
    if predicate(el) { return el }
    if (value(el, kAXRoleAttribute) as? String) == "AXScrollArea" { return nil }
    for child in children(el) { if let match = find(child, predicate) { return match } }
    return nil
}

let launch = Process()
let prefs = UserDefaults(suiteName: args[1])!
let panelKeys = (0...1).map { "dubbelkommando.panel\($0).path" }
let saved = prefs.persistentDomain(forName: args[1]) ?? [:]
launch.executableURL = URL(fileURLWithPath: "/usr/bin/open")
launch.arguments = ["-n", "-a", args[0], "--args", "-dubbelkommando.panel0.path", args[2], "-dubbelkommando.panel1.path", args[3],
                    "-panel0.view", "2", "-panel1.view", "2"]
try launch.run()
let app = wait("testprocess") { NSRunningApplication.runningApplications(withBundleIdentifier: args[1]).first }
defer {
    app.terminate()
    _ = wait("avslutad testkörning") { kill(app.processIdentifier, 0) != 0 && errno == ESRCH ? true : nil }
    for (i,key) in panelKeys.enumerated() where prefs.string(forKey: key) == args[i+2] {
        prefs.set(saved[key], forKey: key)
    }
    prefs.synchronize()
}
let root = AXUIElementCreateApplication(app.processIdentifier)
AXUIElementSetMessagingTimeout(root, 0.45)
let window = wait("fönster") { (value(root, kAXWindowsAttribute) as? [AXUIElement])?.first }
print("Fönstret tillgängligt från open: \(ms(start))")
func status(_ text: String) -> AXUIElement? {
    find(window) { (value($0, kAXValueAttribute) as? String)?.hasPrefix(text) == true }
}
_ = wait("20 000 rader") { status("20000 objekt") }
print("20 000 objekt klara från open: \(ms(start))")
Thread.sleep(forTimeInterval: 0.25)
print(String(format: "Fysiskt avtryck, färdig lista: %.2f MiB", footprint(app.processIdentifier)))
let field = wait("vänster sökfält") {
    find(window) { (value($0, kAXDescriptionAttribute) as? String) == "Sök i vänster panel" }
}
let activate = Process()
activate.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
activate.arguments = ["-e", "tell application \"System Events\" to set frontmost of (first application process whose unix id is \(app.processIdentifier)) to true"]
try activate.run()
activate.waitUntilExit()
let p = wait("fokuserat sökfält") { app.isActive ? value(field, kAXPositionAttribute) : nil }
var point = CGPoint.zero
AXValueGetValue(p as! AXValue, .cgPoint, &point)
point.x += 44
point.y += 10
for kind in [CGEventType.leftMouseDown, .leftMouseUp] {
    CGEvent(mouseEventSource: nil, mouseType: kind, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
}
Thread.sleep(forTimeInterval: 0.08)
let queryStart = ProcessInfo.processInfo.systemUptime
for char in "fil 019" {
    var chars = Array(String(char).utf16)
    let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true)
    event?.keyboardSetUnicodeString(stringLength: chars.count, unicodeString: &chars)
    event?.post(tap: .cghidEventTap)
}
_ = wait("100 sökträffar") { status("100 träffar") ?? status("100 av 20000 objekt") }
print("Snabb inmatning till rätt 100 sökträffar: \(ms(queryStart))")
if let destination = env["DUALPANE_CAPTURE"] ?? env["COMMANDER_CAPTURE"],
   let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]],
   let id = windows.first(where: { ($0[kCGWindowOwnerPID as String] as? Int32) == app.processIdentifier &&
        ["DualPane", "Quirkado Commander"].contains($0[kCGWindowName as String] as? String ?? "") })?[kCGWindowNumber as String] as? Int {
    let capture = Process()
    capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    capture.arguments = ["-x", "-o", "-l", String(id), destination]
    try capture.run()
    capture.waitUntilExit()
    precondition(capture.terminationStatus == 0)
}
