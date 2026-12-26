// FloatKey: a floating on-screen button that acts as a key or a key combination.
// Finger (or pen/mouse) down = keys down, finger up = keys up, so tap, double-tap and long-press all reach the
// focused app exactly as with a real keyboard. The panel never takes focus, so the keys go to the text field you were in.
//
// What the button sends is chosen in the menu-bar item: record it from the keyboard (录制按键…), or pick a common key.
// Other settings:
//   defaults write local.floatkey Label 🎤
//   defaults write local.floatkey Size 64
//   defaults write local.floatkey MaxHold 120
import AppKit
import ApplicationServices
import Carbon.HIToolbox

// MARK: - Keys

/// A modifier key. `device` is its left/right bit from IOLLEvent.h (NX_DEVICE*KEYMASK); apps that tell sides apart read it.
struct Mod: Equatable {
    let name: String
    let code: CGKeyCode
    let mask: CGEventFlags
    let device: UInt64
    let symbol: String
    let right: Bool

    var flags: UInt64 { mask.rawValue | device }
}

let allMods: [Mod] = [  // in Apple's display order: ⌃ ⌥ ⇧ ⌘ fn
    Mod(name: "leftcontrol", code: 59, mask: .maskControl, device: 0x01, symbol: "⌃", right: false),
    Mod(name: "rightcontrol", code: 62, mask: .maskControl, device: 0x2000, symbol: "⌃", right: true),
    Mod(name: "leftoption", code: 58, mask: .maskAlternate, device: 0x20, symbol: "⌥", right: false),
    Mod(name: "rightoption", code: 61, mask: .maskAlternate, device: 0x40, symbol: "⌥", right: true),
    Mod(name: "leftshift", code: 56, mask: .maskShift, device: 0x02, symbol: "⇧", right: false),
    Mod(name: "rightshift", code: 60, mask: .maskShift, device: 0x04, symbol: "⇧", right: true),
    Mod(name: "leftcommand", code: 55, mask: .maskCommand, device: 0x08, symbol: "⌘", right: false),
    Mod(name: "rightcommand", code: 54, mask: .maskCommand, device: 0x10, symbol: "⌘", right: true),
    Mod(name: "fn", code: 63, mask: .maskSecondaryFn, device: 0, symbol: "fn", right: false),
]

func mod(named name: String) -> Mod? { allMods.first { $0.name == name } }
func mod(code: CGKeyCode) -> Mod? { allMods.first { $0.code == code } }

let namedKeyCodes: [String: CGKeyCode] = [
    "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100, "f9": 101, "f10": 109,
    "f11": 103, "f12": 111, "f13": 105, "f14": 107, "f15": 113, "f16": 106, "f17": 64, "f18": 79, "f19": 80, "f20": 90,
    "space": 49, "return": 36, "tab": 48, "escape": 53, "delete": 51,
]

let specialKeyNames: [CGKeyCode: String] = [
    36: "↩", 48: "⇥", 49: "空格", 51: "⌫", 53: "Esc", 117: "⌦", 76: "⌤", 71: "⌧",
    123: "←", 124: "→", 125: "↓", 126: "↑", 115: "Home", 119: "End", 116: "PgUp", 121: "PgDn", 114: "Help",
    122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10",
    103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
]

/// What a key prints on the current ASCII-capable layout (the input method's own layout, e.g. pinyin, would not tell).
func keyName(_ code: CGKeyCode) -> String {
    if let name = specialKeyNames[code] { return name }
    if let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
       let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) {
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var dead: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 4)
        var length = 0
        let status = data.withUnsafeBytes { bytes -> OSStatus in
            UCKeyTranslate(bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress, code, UInt16(kUCKeyActionDisplay), 0,
                           UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &length, &chars)
        }
        let text = String(utf16CodeUnits: chars, count: length).trimmingCharacters(in: .whitespacesAndNewlines)
        if status == noErr, !text.isEmpty { return text.uppercased() }
    }
    return "键\(code)"
}

/// What the button sends: modifiers (held in this order) and at most one ordinary key.
struct Chord: Equatable {
    var mods: [Mod]
    var key: CGKeyCode?

    var isEmpty: Bool { mods.isEmpty && key == nil }

    var display: String {
        let sorted = allMods.filter { mods.contains($0) }
        if key == nil && sorted.count == 1, let only = sorted.first {  // a lone modifier: say which side
            return only.name == "fn" ? "fn" : (only.right ? "右" : "左") + only.symbol
        }
        let prefix = sorted.map { ($0.right ? "右" : "") + $0.symbol }.joined()
        return prefix + (key.map(keyName) ?? "")
    }

    var stored: [String: Any] { ["mods": mods.map(\.name), "key": key.map { Int($0) } ?? -1] }

    init(mods: [Mod], key: CGKeyCode?) {
        self.mods = mods
        self.key = key
    }

    init?(stored: Any?) {
        guard let dict = stored as? [String: Any] else { return nil }
        mods = (dict["mods"] as? [String] ?? []).compactMap(mod(named:))
        let code = dict["key"] as? Int ?? -1
        key = code >= 0 ? CGKeyCode(code) : nil
        if isEmpty { return nil }
    }

    /// The single-key names of version 0.1 ("rightoption", "f18", a number).
    init?(legacy name: String) {
        let k = name.lowercased().replacingOccurrences(of: " ", with: "")
        if let m = mod(named: k) { self.init(mods: [m], key: nil) }
        else if let code = namedKeyCodes[k] ?? UInt16(k) { self.init(mods: [], key: code) }
        else { return nil }
    }
}

let commonChords: [(String, Chord)] = [
    ("右 Option", Chord(legacy: "rightoption")!), ("左 Option", Chord(legacy: "leftoption")!),
    ("右 Command", Chord(legacy: "rightcommand")!), ("右 Control", Chord(legacy: "rightcontrol")!),
    ("右 Shift", Chord(legacy: "rightshift")!), ("Fn", Chord(legacy: "fn")!),
] + (13...20).map { ("F\($0)", Chord(legacy: "f\($0)")!) }

let globeKeyCode: CGKeyCode = 179

/// One posted event of a chord.
struct KeyEvent: Equatable {
    let code: CGKeyCode
    let down: Bool
    let flags: UInt64
    let modifier: Bool  // posted as flagsChanged
}

/// Modifiers go down one by one, then the key; on release the key comes up first, then the modifiers in reverse.
/// Each event carries the flags of the modifiers that are down after it, as a real keyboard's would.
func chordEvents(_ c: Chord, down: Bool) -> [KeyEvent] {
    func flags(_ mods: ArraySlice<Mod>) -> UInt64 { mods.reduce(0) { $0 | $1.flags } }
    var events: [KeyEvent] = []
    if down {
        for i in c.mods.indices { events.append(KeyEvent(code: c.mods[i].code, down: true, flags: flags(c.mods[...i]), modifier: true)) }
        if let key = c.key { events.append(KeyEvent(code: key, down: true, flags: flags(c.mods[...]), modifier: false)) }
    } else {
        if let key = c.key { events.append(KeyEvent(code: key, down: false, flags: flags(c.mods[...]), modifier: false)) }
        for i in c.mods.indices.reversed() { events.append(KeyEvent(code: c.mods[i].code, down: false, flags: flags(c.mods[..<i]), modifier: true)) }
    }
    return events
}

/// Marks the events FloatKey posts, so its own recorder never mistakes them for the user's.
let ownEventMarker: Int64 = 0x466C_4B79  // "FlKy"

// MARK: - Recording

/// Takes the next key or key combination from any keyboard (including on-screen ones) and swallows it,
/// so recording does not type into the focused app.
final class Recorder {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var held: [Mod] = []          // modifiers down now, in the order they went down
    private var gesture: [Mod] = []       // every modifier that went down during this recording
    private var downKeys = Set<CGKeyCode>()
    private var done = false              // the chord is taken; still swallowing until every key is up
    private var timer: Timer?
    private let onDone: (Chord?) -> Void

    init(onDone: @escaping (Chord?) -> Void) { self.onDone = onDone }

    var isActive: Bool { tap != nil }

    func start() -> Bool {
        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        let me = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: CGEventMask(mask), callback: { _, type, event, info in
                                              Unmanaged<Recorder>.fromOpaque(info!).takeUnretainedValue().handle(type, event)
                                          }, userInfo: me) else { return false }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: false) { [weak self] _ in self?.finish(nil) }
        return true
    }

    func cancel() { finish(nil) }

    /// Internal rather than private so the tests can feed it events.
    func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        if event.getIntegerValueField(.eventSourceUserData) == ownEventMarker { return Unmanaged.passUnretained(event) }
        let code = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        // The Globe key sends fn (a flagsChanged) and then this key; fn alone is what it means.
        if code == globeKeyCode && (type == .keyDown || type == .keyUp) { return nil }
        switch type {
        case .keyDown:
            downKeys.insert(code)
            if !done && event.getIntegerValueField(.keyboardEventAutorepeat) == 0 { take(Chord(mods: held, key: code)) }
        case .keyUp:
            downKeys.remove(code)
        case .flagsChanged:
            guard let m = mod(code: code) else { return Unmanaged.passUnretained(event) }  // caps lock and the like
            if isDown(m, event.flags) {
                if !held.contains(m) { held.append(m) }
                if !gesture.contains(m) { gesture.append(m) }
            } else {
                held.removeAll { $0 == m }
                // Modifiers alone, all released without an ordinary key: that is the chord (e.g. right Option).
                if !done && held.isEmpty && !gesture.isEmpty { take(Chord(mods: gesture, key: nil)) }
            }
        default:
            return Unmanaged.passUnretained(event)
        }
        if done && held.isEmpty && downKeys.isEmpty { DispatchQueue.main.async { self.stop() } }
        return nil
    }

    private func isDown(_ m: Mod, _ flags: CGEventFlags) -> Bool {
        guard flags.contains(m.mask) else { return false }
        let sameKind = allMods.filter { $0.mask == m.mask }.reduce(UInt64(0)) { $0 | $1.device }
        // Some keyboards set only the generic bit; then the generic bit is all there is to go by.
        return flags.rawValue & sameKind == 0 || flags.rawValue & m.device != 0
    }

    private func take(_ chord: Chord) {
        done = true
        timer?.invalidate()
        // Keys still down are swallowed until they are up, but never for long.
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: false) { [weak self] _ in self?.stop() }
        onDone(chord)
    }

    private func finish(_ chord: Chord?) {
        guard isActive else { return }
        let reported = done
        stop()
        if !reported { onDone(chord) }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
    }
}

// MARK: - Windows

final class Panel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

func makePanel(_ frame: NSRect) -> Panel {
    let panel = Panel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.isFloatingPanel = true  // before the level: setting it resets the level to .floating
    panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.assistiveTechHighWindow)))
    panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    panel.hidesOnDeactivate = false
    panel.becomesKeyOnlyIfNeeded = true
    panel.isOpaque = false
    panel.backgroundColor = .clear
    return panel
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
    var recording = false { didSet { needsDisplay = true } }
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
        let fill: NSColor = pressed ? .systemRed : recording ? .systemPurple : moveMode ? .systemBlue : ready ? .black : .systemOrange
        fill.withAlphaComponent(pressed || recording ? 0.85 : 0.55).setFill()
        circle.fill()
        NSColor.white.withAlphaComponent(0.8).setStroke()
        circle.lineWidth = 2
        circle.stroke()
        let text = recording ? "⌨" : moveMode ? "✥" : ready ? label : "!"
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

/// A small message next to the button; it never takes touches or focus.
final class Hint {
    private let panel = makePanel(NSRect(x: 0, y: 0, width: 10, height: 10))
    private let field = NSTextField(labelWithString: "")
    private var hideTimer: Timer?

    init() {
        panel.ignoresMouseEvents = true
        let box = NSView()
        box.wantsLayer = true
        box.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.8).cgColor
        box.layer?.cornerRadius = 10
        field.textColor = .white
        field.font = .systemFont(ofSize: 15, weight: .medium)
        field.alignment = .center
        field.maximumNumberOfLines = 0
        box.addSubview(field)
        panel.contentView = box
    }

    func show(_ text: String, near anchor: NSRect, for seconds: TimeInterval? = nil) {
        hideTimer?.invalidate()
        field.stringValue = text
        let size = field.fittingSize
        let frame = NSRect(x: 0, y: 0, width: size.width + 28, height: size.height + 18)
        field.frame = frame.insetBy(dx: 14, dy: 9)
        let visible = NSScreen.screens.first { $0.frame.intersects(anchor) }?.visibleFrame ?? NSScreen.main?.visibleFrame ?? anchor
        var origin = NSPoint(x: anchor.midX - frame.width / 2, y: anchor.maxY + 8)
        if origin.y + frame.height > visible.maxY { origin.y = anchor.minY - frame.height - 8 }
        origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - frame.width - 8)
        panel.setFrame(NSRect(origin: origin, size: frame.size), display: true)
        panel.orderFrontRegardless()
        if let seconds { hideTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in self?.hide() } }
    }

    func hide() {
        hideTimer?.invalidate()
        panel.orderOut(nil)
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let defaults = UserDefaults.standard
    var panel: Panel!
    var button: ButtonView!
    var item: NSStatusItem!
    let hint = Hint()
    var recorder: Recorder?
    var chord = Chord(legacy: "rightoption")!
    var sent: Chord?  // what went down, so exactly that comes up again
    var safety: Timer?
    var signals: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // One button is enough: a Login Item and the LaunchAgent may both start it at login. The first to take the lock
        // stays; the lock goes with the process, however it ends.
        let lock = open(NSTemporaryDirectory() + "local.floatkey.lock", O_CREAT | O_RDWR, 0o600)
        if lock < 0 || flock(lock, LOCK_EX | LOCK_NB) != 0 { exit(0) }

        defaults.register(defaults: ["Label": "🎤", "Size": 64.0, "MaxHold": 120.0])
        loadChord()
        let size = max(32, defaults.double(forKey: "Size"))
        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 800, height: 600)
        var origin = NSPoint(x: visible.maxX - size - 16, y: visible.midY - size / 2)
        if defaults.object(forKey: "X") != nil { origin = NSPoint(x: defaults.double(forKey: "X"), y: defaults.double(forKey: "Y")) }

        panel = makePanel(NSRect(origin: origin, size: NSSize(width: size, height: size)))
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

        // Posting and recording keys need the Accessibility permission; ask once, then show "!" until it is granted.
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

    func loadChord() {
        if let stored = Chord(stored: defaults.object(forKey: "Chord")) { chord = stored }
        else if let name = defaults.string(forKey: "Key"), let legacy = Chord(legacy: name) { chord = legacy }
    }

    func setChord(_ new: Chord) {
        release()
        chord = new
        defaults.set(new.stored, forKey: "Chord")
        defaults.removeObject(forKey: "Key")
    }

    private var reportedPermission: Bool?

    func refreshPermission() {
        let ready = CGPreflightPostEventAccess()
        if reportedPermission != ready { NSLog("FloatKey: Accessibility permission %@", ready ? "granted" : "missing") }
        reportedPermission = ready
        button.ready = ready
    }

    // MARK: Sending

    func send(_ c: Chord, down: Bool) {
        let source = CGEventSource(stateID: .hidSystemState)
        for e in chordEvents(c, down: down) {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: e.code, keyDown: e.down) else { continue }
            if e.modifier { event.type = .flagsChanged }
            event.flags = CGEventFlags(rawValue: e.flags)
            event.setIntegerValueField(.eventSourceUserData, value: ownEventMarker)
            event.post(tap: .cghidEventTap)
        }
    }

    func press() {
        if let recorder, recorder.isActive {  // a touch while recording cancels it
            recorder.cancel()
            return
        }
        guard sent == nil else { return }
        sent = chord
        button.pressed = true
        send(chord, down: true)
        safety = Timer.scheduledTimer(withTimeInterval: max(1, defaults.double(forKey: "MaxHold")), repeats: false) { [weak self] _ in
            self?.release()
        }
    }

    func release() {
        guard let c = sent else { return }
        sent = nil
        button.pressed = false
        safety?.invalidate()
        send(c, down: false)
    }

    // MARK: Recording

    @objc func startRecording() {
        release()
        if button.moveMode { button.moveMode = false }
        // After the menu has closed, so its own tracking does not get in the way.
        DispatchQueue.main.async { [self] in
            let recorder = Recorder { [weak self] result in self?.recorded(result) }
            guard recorder.start() else {
                hint.show("录制需要「辅助功能」权限\n请在 系统设置 → 隐私与安全性 → 辅助功能 里打开 FloatKey", near: panel.frame, for: 5)
                return
            }
            self.recorder = recorder
            button.recording = true
            hint.show("请在键盘上按下要录制的按键或组合键\n（点悬浮球取消）", near: panel.frame)
        }
    }

    func recorded(_ result: Chord?) {
        button.recording = false
        if let result, !result.isEmpty {
            setChord(result)
            hint.show("已录制：\(result.display)", near: panel.frame, for: 2.5)
        } else {
            hint.show("已取消，仍然是：\(chord.display)", near: panel.frame, for: 2)
        }
    }

    // MARK: Placement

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

    // MARK: Menu

    // The menu is rebuilt each time it opens, so it always shows the current state.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(NSMenuItem(title: "当前按键：\(chord.display)", action: nil, keyEquivalent: ""))

        let record = NSMenuItem(title: "录制按键…", action: #selector(startRecording), keyEquivalent: "")
        record.target = self
        menu.addItem(record)

        let common = NSMenu()
        for (title, c) in commonChords {
            let entry = NSMenuItem(title: title, action: #selector(chooseCommon(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = c.stored
            entry.state = c == chord ? .on : .off
            common.addItem(entry)
        }
        let commonItem = NSMenuItem(title: "常用按键", action: nil, keyEquivalent: "")
        commonItem.submenu = common
        menu.addItem(commonItem)

        menu.addItem(.separator())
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

    @objc func chooseCommon(_ sender: NSMenuItem) {
        if let c = Chord(stored: sender.representedObject) { setChord(c) }
    }

    @objc func toggleMove() {
        release()
        recorder?.cancel()
        button.moveMode.toggle()
    }

    @objc func toggleShown() {
        release()
        recorder?.cancel()
        if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
    }

    @objc func openPrivacy() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc func quit() {
        release()
        recorder?.cancel()
        exit(0)  // a clean exit: launchd does not restart it until the next login
    }
}
