// FloatKey: a floating on-screen button that acts as one keyboard key.
// Finger (or pen/mouse) down = key down, finger up = key up, so tap, double-tap and long-press all reach the
// focused app exactly as with a real key. The panel never takes focus, so the key goes to the text field you were in.
//
// Settings (also in the menu-bar item):
//   defaults write local.floatkey Key rightoption   # rightoption, leftoption, rightcommand, rightcontrol, fn, f13..f20, or a key code
//   defaults write local.floatkey Label 🎤
//   defaults write local.floatkey Size 64
//   launchctl kickstart -k gui/$(id -u)/local.floatkey
import AppKit
import ApplicationServices

struct KeySpec {
    let code: CGKeyCode
    let flags: CGEventFlags?  // a modifier: sent as flagsChanged with these flags (generic mask + left/right device bit)
}

private func mod(_ code: CGKeyCode, _ mask: CGEventFlags, _ device: UInt64) -> KeySpec {
    KeySpec(code: code, flags: CGEventFlags(rawValue: mask.rawValue | device))
}

// Device-dependent bits from IOLLEvent.h (NX_DEVICE*KEYMASK); apps that tell left from right read these.
let namedKeys: [String: KeySpec] = [
    "rightoption": mod(61, .maskAlternate, 0x40), "leftoption": mod(58, .maskAlternate, 0x20),
    "rightcommand": mod(54, .maskCommand, 0x10), "leftcommand": mod(55, .maskCommand, 0x08),
    "rightcontrol": mod(62, .maskControl, 0x2000), "leftcontrol": mod(59, .maskControl, 0x01),
    "rightshift": mod(60, .maskShift, 0x04), "leftshift": mod(56, .maskShift, 0x02),
    "fn": mod(63, .maskSecondaryFn, 0),
    "f13": KeySpec(code: 105, flags: nil), "f14": KeySpec(code: 107, flags: nil), "f15": KeySpec(code: 113, flags: nil),
    "f16": KeySpec(code: 106, flags: nil), "f17": KeySpec(code: 64, flags: nil), "f18": KeySpec(code: 79, flags: nil),
    "f19": KeySpec(code: 80, flags: nil), "f20": KeySpec(code: 90, flags: nil),
    "space": KeySpec(code: 49, flags: nil), "return": KeySpec(code: 36, flags: nil), "escape": KeySpec(code: 53, flags: nil),
]

let menuKeys: [(String, String)] = [
    ("右 Option", "rightoption"), ("左 Option", "leftoption"), ("右 Command", "rightcommand"), ("右 Control", "rightcontrol"),
    ("右 Shift", "rightshift"), ("Fn", "fn"), ("F13", "f13"), ("F14", "f14"), ("F15", "f15"), ("F16", "f16"),
    ("F17", "f17"), ("F18", "f18"), ("F19", "f19"), ("F20", "f20"),
]

func parseKey(_ name: String) -> KeySpec? {
    let k = name.lowercased().replacingOccurrences(of: " ", with: "")
    if let spec = namedKeys[k] { return spec }
    if let code = UInt16(k) { return KeySpec(code: code, flags: nil) }
    return nil
}

final class Panel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

// AppKit gives a finger on the touchscreen to gesture recognizers (same approach as ErhaiTouchKeyboard).
final class Touches: NSGestureRecognizer {
    weak var owner: ButtonView?
    override func touchesBegan(with event: NSEvent) {
        owner?.touches(event)
        if state == .possible { state = .began }
    }
    override func touchesMoved(with event: NSEvent) {
        owner?.touches(event)
        if state == .began || state == .changed { state = .changed }
    }
    override func touchesEnded(with event: NSEvent) {
        owner?.touches(event)
        if event.touches(matching: .touching, in: view).isEmpty { state = .ended }
    }
    override func touchesCancelled(with event: NSEvent) { touchesEnded(with: event) }
}

final class ButtonView: NSView {
    enum Source { case touch, mouse }
    var onPress: () -> Void = {}
    var onRelease: () -> Void = {}
    var onMoved: () -> Void = {}
    var moveMode = false { didSet { needsDisplay = true } }
    var pressed = false { didSet { needsDisplay = true } }
    var ready = true { didSet { needsDisplay = true } }
    var label = "🎤" { didSet { needsDisplay = true } }
    private var active: Source?
    private var dragStart: (screen: NSPoint, origin: NSPoint)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        let touches = Touches(target: nil, action: nil)
        touches.owner = self
        touches.allowedTouchTypes = .direct
        addGestureRecognizer(touches)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let circle = NSBezierPath(ovalIn: bounds.insetBy(dx: 2, dy: 2))
        let fill: NSColor = pressed ? .systemRed : moveMode ? .systemBlue : ready ? .black : .systemOrange
        fill.withAlphaComponent(pressed ? 0.85 : 0.55).setFill()
        circle.fill()
        NSColor.white.withAlphaComponent(0.8).setStroke()
        circle.lineWidth = 2
        circle.stroke()
        let text = moveMode ? "✥" : ready ? label : "!"
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: bounds.height * 0.42), .foregroundColor: NSColor.white]
        let size = text.size(withAttributes: attrs)
        text.draw(at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2), withAttributes: attrs)
    }

    private func begin(_ source: Source, at point: NSPoint) {
        guard active == nil else { return }
        active = source
        if moveMode, let window { dragStart = (point, window.frame.origin) } else { onPress() }
    }
    private func move(_ source: Source, to point: NSPoint) {
        guard active == source, moveMode, let start = dragStart else { return }
        window?.setFrameOrigin(NSPoint(x: start.origin.x + point.x - start.screen.x, y: start.origin.y + point.y - start.screen.y))
    }
    private func end(_ source: Source) {
        guard active == source else { return }
        active = nil
        if dragStart != nil { dragStart = nil; onMoved() } else { onRelease() }
    }

    func touches(_ event: NSEvent) {
        let touching = event.touches(matching: .touching, in: self)
        if let touch = touching.first, let window {
            let point = window.convertPoint(toScreen: convert(touch.location(in: self), to: nil))
            if active == nil { begin(.touch, at: point) } else { move(.touch, to: point) }
        } else {
            end(.touch)
        }
    }
    override func mouseDown(with event: NSEvent) { begin(.mouse, at: NSEvent.mouseLocation) }
    override func mouseDragged(with event: NSEvent) { move(.mouse, to: NSEvent.mouseLocation) }
    override func mouseUp(with event: NSEvent) { end(.mouse) }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let defaults = UserDefaults.standard
    var panel: Panel!
    var button: ButtonView!
    var item: NSStatusItem!
    var key = namedKeys["rightoption"]!
    var isDown = false
    var safety: Timer?
    var signals: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: ["Key": "rightoption", "Label": "🎤", "Size": 64.0, "MaxHold": 120.0])
        loadKey()
        let size = max(32, defaults.double(forKey: "Size"))
        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 800, height: 600)
        var origin = NSPoint(x: visible.maxX - size - 16, y: visible.midY - size / 2)
        if defaults.object(forKey: "X") != nil { origin = NSPoint(x: defaults.double(forKey: "X"), y: defaults.double(forKey: "Y")) }

        panel = Panel(contentRect: NSRect(origin: origin, size: NSSize(width: size, height: size)),
                      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true  // before the level: setting it resets the level to .floating
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.assistiveTechHighWindow)))
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true

        button = ButtonView(frame: NSRect(x: 0, y: 0, width: size, height: size))
        button.label = defaults.string(forKey: "Label") ?? "🎤"
        button.onPress = { [weak self] in self?.press() }
        button.onRelease = { [weak self] in self?.release() }
        button.onMoved = { [weak self] in self?.savePosition() }
        panel.contentView = button
        keepOnScreen()
        panel.orderFrontRegardless()

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let image = NSImage(systemSymbolName: "smallcircle.filled.circle", accessibilityDescription: "FloatKey") {
            item.button?.image = image
        } else {
            item.button?.title = "◉"
        }
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu

        // Posting key events needs the Accessibility permission; ask once, then show "!" until it is granted.
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        refreshPermission()
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refreshPermission() }

        // Never leave a key stuck down.
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification] {
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.release() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) {
            [weak self] _ in self?.keepOnScreen()
        }
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { [weak self] in self?.release(); exit(0) }
            source.resume()
            signals.append(source)
        }
    }

    func applicationWillTerminate(_ notification: Notification) { release() }

    func loadKey() {
        let name = defaults.string(forKey: "Key") ?? "rightoption"
        if let spec = parseKey(name) { key = spec } else { NSLog("unknown Key %@, using rightoption", name) }
    }

    func refreshPermission() { button.ready = CGPreflightPostEventAccess() }

    func post(_ down: Bool) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: key.code, keyDown: down) else { return }
        if let flags = key.flags {
            event.type = .flagsChanged
            event.flags = down ? flags : []
        }
        event.post(tap: .cghidEventTap)
    }

    func press() {
        guard !isDown else { return }
        isDown = true
        button.pressed = true
        post(true)
        safety = Timer.scheduledTimer(withTimeInterval: max(1, defaults.double(forKey: "MaxHold")), repeats: false) { [weak self] _ in
            self?.release()
        }
    }

    func release() {
        guard isDown else { return }
        isDown = false
        button.pressed = false
        safety?.invalidate()
        post(false)
    }

    func savePosition() {
        keepOnScreen()
        defaults.set(panel.frame.origin.x, forKey: "X")
        defaults.set(panel.frame.origin.y, forKey: "Y")
    }

    func keepOnScreen() {
        guard let panel else { return }
        let screens = NSScreen.screens
        guard !screens.contains(where: { $0.visibleFrame.intersects(panel.frame.insetBy(dx: 8, dy: 8)) }),
              let visible = (NSScreen.main ?? screens.first)?.visibleFrame else { return }
        panel.setFrameOrigin(NSPoint(x: visible.maxX - panel.frame.width - 16, y: visible.midY - panel.frame.height / 2))
    }

    // The menu is rebuilt each time it opens, so it always shows the current state.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let current = (defaults.string(forKey: "Key") ?? "rightoption").lowercased()
        let keys = NSMenu()
        for (title, name) in menuKeys {
            let entry = NSMenuItem(title: title, action: #selector(chooseKey(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = name
            entry.state = name == current ? .on : .off
            keys.addItem(entry)
        }
        if !menuKeys.contains(where: { $0.1 == current }) {
            let custom = NSMenuItem(title: "自定义：\(current)", action: nil, keyEquivalent: "")
            custom.state = .on
            keys.addItem(custom)
        }
        let keyItem = NSMenuItem(title: "按键", action: nil, keyEquivalent: "")
        keyItem.submenu = keys
        menu.addItem(keyItem)

        let moveItem = NSMenuItem(title: "移动悬浮球", action: #selector(toggleMove), keyEquivalent: "")
        moveItem.target = self
        moveItem.state = button.moveMode ? .on : .off
        menu.addItem(moveItem)

        let showItem = NSMenuItem(title: panel.isVisible ? "隐藏悬浮球" : "显示悬浮球", action: #selector(toggleShown), keyEquivalent: "")
        showItem.target = self
        menu.addItem(showItem)

        menu.addItem(.separator())
        if !CGPreflightPostEventAccess() {
            let perm = NSMenuItem(title: "未授权：打开「辅助功能」设置…", action: #selector(openPrivacy), keyEquivalent: "")
            perm.target = self
            menu.addItem(perm)
        }
        let quit = NSMenuItem(title: "退出 FloatKey", action: #selector(quit), keyEquivalent: "")
        quit.target = self
        menu.addItem(quit)
    }

    @objc func chooseKey(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        release()
        defaults.set(name, forKey: "Key")
        loadKey()
    }

    @objc func toggleMove() {
        release()
        button.moveMode.toggle()
    }

    @objc func toggleShown() {
        release()
        if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
    }

    @objc func openPrivacy() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc func quit() {
        release()
        exit(0)  // a clean exit: launchd does not restart it until the next login
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
