// FloatKey: a floating on-screen button for keys and key combinations.
// Holding it holds keys down for as long as the finger stays (e.g. an input method's push-to-talk key); a single, double
// or triple tap and four swipes can each send other keys (e.g. double tap = Return). The panel never takes focus, so the
// keys go to the text field you were in.
//
// Everything is set in the menu-bar item: per gesture, record keys from the keyboard (录制按键…) or pick a common one.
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
        let code = dict["key"] as? Int ?? Int(dict["key"] as? String ?? "") ?? -1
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

let globeKeyCode: CGKeyCode = 179

/// Keys that a held key on a keyboard would sensibly repeat: deleting, moving, spaces, undo and redo.
/// Pasting, copying, Return and the like do not, so that holding a swipe never pastes or sends many times by surprise.
func repeatsByDefault(_ c: Chord) -> Bool {
    guard let key = c.key else { return false }
    let masks = Set(c.mods.map(\.mask.rawValue))
    let editing: Set<CGKeyCode> = [51, 117, 123, 124, 125, 126]  // ⌫ ⌦ ← → ↓ ↑
    if editing.contains(key) {
        // Alone, or with Option (by word), Shift (selecting) or Command (to the end).
        let allowed: Set<UInt64> = [CGEventFlags.maskAlternate.rawValue, CGEventFlags.maskShift.rawValue, CGEventFlags.maskCommand.rawValue]
        return masks.isSubset(of: allowed)
    }
    if key == 49 { return masks.isEmpty }                                       // space
    if key == 6 { return masks.contains(CGEventFlags.maskCommand.rawValue) }    // ⌘Z, ⇧⌘Z
    return false
}

/// What the button shows while a chord is being sent: a glyph for well-known keys, otherwise the chord's own name.
func chordGlyph(_ c: Chord) -> String {
    let cmd = c.mods.count == 1 && c.mods[0].mask == .maskCommand
    let cmdShift = c.mods.count == 2 && Set(c.mods.map(\.mask.rawValue)) == [CGEventFlags.maskCommand.rawValue, CGEventFlags.maskShift.rawValue]
    switch (c.key, c.mods.isEmpty, cmd, cmdShift) {
    case (36?, true, _, _): return "↩"
    case (49?, true, _, _): return "␣"
    case (51?, true, _, _): return "⌫"
    case (117?, true, _, _): return "⌦"
    case (48?, true, _, _): return "⇥"
    case (53?, true, _, _): return "⎋"
    case (123?, true, _, _): return "←"
    case (124?, true, _, _): return "→"
    case (125?, true, _, _): return "↓"
    case (126?, true, _, _): return "↑"
    case (8?, _, true, _): return "📋"   // ⌘C
    case (9?, _, true, _): return "📥"   // ⌘V
    case (7?, _, true, _): return "✂️"   // ⌘X
    case (0?, _, true, _): return "🔲"   // ⌘A
    case (6?, _, true, _): return "↶"    // ⌘Z
    case (6?, _, _, true): return "↷"    // ⇧⌘Z
    case (51?, _, _, _) where c.mods.count == 1 && c.mods[0].mask == .maskAlternate: return "⌫"
    default: return c.display
    }
}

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

// MARK: - Gestures

/// What the button can tell apart. A hold keeps its keys down for as long as the finger stays; the others send their keys once.
enum GestureKind: String, CaseIterable {
    case hold, tap1, tap2, tap3, swipeUp, swipeDown, swipeLeft, swipeRight

    var title: String {
        switch self {
        case .hold: return "按住"
        case .tap1: return "单击"
        case .tap2: return "双击"
        case .tap3: return "三击"
        case .swipeUp: return "上滑"
        case .swipeDown: return "下滑"
        case .swipeLeft: return "左滑"
        case .swipeRight: return "右滑"
        }
    }
}

/// What a gesture does.
enum Action: Equatable {
    case none
    case sameAsHold  // the hold's keys, pressed once (a single tap does this unless told otherwise)
    case chord(Chord)

    var stored: Any {
        switch self {
        case .none: return "none"
        case .sameAsHold: return "hold"
        case .chord(let c): return c.stored
        }
    }

    init?(stored: Any?) {
        switch stored {
        case let s as String where s == "none": self = .none
        case let s as String where s == "hold": self = .sameAsHold
        default:
            guard let c = Chord(stored: stored) else { return nil }
            self = .chord(c)
        }
    }
}

let holdChoices: [(String, Chord)] = [
    ("右 Option", Chord(legacy: "rightoption")!), ("左 Option", Chord(legacy: "leftoption")!),
    ("右 Command", Chord(legacy: "rightcommand")!), ("右 Control", Chord(legacy: "rightcontrol")!),
    ("右 Shift", Chord(legacy: "rightshift")!), ("Fn", Chord(legacy: "fn")!),
] + (13...20).map { ("F\($0)", Chord(legacy: "f\($0)")!) }

private let cmdKey = mod(named: "leftcommand")!, shiftKey = mod(named: "leftshift")!, optKey = mod(named: "leftoption")!
let actionChoices: [(String, Chord)] = [
    ("回车 ↩", Chord(mods: [], key: 36)), ("空格", Chord(mods: [], key: 49)), ("删除 ⌫", Chord(mods: [], key: 51)),
    ("删除一个词 ⌥⌫", Chord(mods: [optKey], key: 51)), ("Tab ⇥", Chord(mods: [], key: 48)), ("Esc", Chord(mods: [], key: 53)),
    ("复制 ⌘C", Chord(mods: [cmdKey], key: 8)), ("粘贴 ⌘V", Chord(mods: [cmdKey], key: 9)), ("剪切 ⌘X", Chord(mods: [cmdKey], key: 7)),
    ("全选 ⌘A", Chord(mods: [cmdKey], key: 0)), ("撤销 ⌘Z", Chord(mods: [cmdKey], key: 6)),
    ("重做 ⇧⌘Z", Chord(mods: [cmdKey, shiftKey], key: 6)),
    ("← 左", Chord(mods: [], key: 123)), ("→ 右", Chord(mods: [], key: 124)), ("↑ 上", Chord(mods: [], key: 126)), ("↓ 下", Chord(mods: [], key: 125)),
]

/// Every gesture's action, and what that means for telling gestures apart.
struct GestureSettings: Equatable {
    var actions: [GestureKind: Action]
    /// The hold's keys go down the moment the finger does; a tap or swipe lets them up again before its own keys.
    var pressAtOnce = true
    /// The user's choice of which swipes repeat while the finger stays down after the swipe; a swipe without one
    /// repeats if its keys are ones a keyboard would sensibly repeat (see `repeatsByDefault`).
    var repeatChoice: [GestureKind: Bool] = [:]

    static let initial = GestureSettings(actions: [.hold: .chord(Chord(legacy: "rightoption")!), .tap1: .sameAsHold])

    func action(_ g: GestureKind) -> Action { actions[g] ?? .none }

    var holdChord: Chord? {
        if case .chord(let c) = action(.hold) { return c }
        return nil
    }

    /// The keys a gesture sends, if any.
    func chord(for g: GestureKind) -> Chord? {
        switch action(g) {
        case .none: return nil
        case .sameAsHold: return g == .hold ? nil : holdChord
        case .chord(let c): return c
        }
    }

    var maxTaps: Int { [GestureKind.tap3, .tap2, .tap1].firstIndex { chord(for: $0) != nil }.map { 3 - $0 } ?? 0 }
    var swipes: Bool { [GestureKind.swipeUp, .swipeDown, .swipeLeft, .swipeRight].contains { chord(for: $0) != nil } }

    /// With nothing but a hold and a plain tap of the same keys, a touch is simply the keys going down: no waiting.
    var instant: Bool {
        action(.tap1) == .sameAsHold && maxTaps <= 1 && !swipes
    }

    /// Pressing at once means every touch begins as a short press of the hold's keys, so a single tap cannot send other keys.
    var pressAtOnceAllowed: Bool {
        holdChord != nil && (action(.tap1) == .none || action(.tap1) == .sameAsHold)
    }
    var pressesAtOnce: Bool { pressAtOnce && pressAtOnceAllowed && !instant }

    var stored: [String: Any] {
        var dict: [String: Any] = Dictionary(uniqueKeysWithValues: actions.map { ($0.key.rawValue, $0.value.stored) })
        dict["pressAtOnce"] = pressAtOnce
        dict["repeat"] = Dictionary(uniqueKeysWithValues: repeatChoice.map { ($0.key.rawValue, $0.value) })
        return dict
    }

    init(actions: [GestureKind: Action], pressAtOnce: Bool = true) {
        self.actions = actions
        self.pressAtOnce = pressAtOnce
    }

    /// Reads the settings; `fallbackHold` is the key of earlier versions, used when no hold is stored.
    init(stored: [String: Any]?, fallbackHold: Chord?) {
        var actions: [GestureKind: Action] = [:]
        for g in GestureKind.allCases { if let a = Action(stored: stored?[g.rawValue]) { actions[g] = a } }
        if actions[.hold] == nil || actions[.hold] == .sameAsHold { actions[.hold] = fallbackHold.map(Action.chord) ?? GestureSettings.initial.actions[.hold]! }
        if actions[.tap1] == nil { actions[.tap1] = .sameAsHold }
        self.actions = actions
        pressAtOnce = stored?["pressAtOnce"] as? Bool ?? true
        if let choice = stored?["repeat"] as? [String: Bool] {
            for (name, on) in choice { if let g = GestureKind(rawValue: name) { repeatChoice[g] = on } }
        }
    }

    static let swipeKinds: [GestureKind: SwipeDirection] = [.swipeUp: .up, .swipeDown: .down, .swipeLeft: .left, .swipeRight: .right]

    func repeats(_ g: GestureKind) -> Bool {
        guard GestureSettings.swipeKinds[g] != nil, let c = chord(for: g) else { return false }
        return repeatChoice[g] ?? repeatsByDefault(c)
    }

    var repeatingSwipes: Set<SwipeDirection> {
        Set(GestureSettings.swipeKinds.filter { repeats($0.key) }.map(\.value))
    }

    var summary: String {
        let parts = GestureKind.allCases.compactMap { g -> String? in
            if g == .tap1 && action(g) == .sameAsHold { return nil }
            guard let c = chord(for: g) else { return nil }
            return "\(g.title) \(c.display)"
        }
        return parts.isEmpty ? "未设置" : parts.joined(separator: " · ")
    }
}

enum SwipeDirection: Equatable { case up, down, left, right }

enum GestureOutput: Equatable {
    case holdBegan, holdEnded, taps(Int), swipe(SwipeDirection)
    /// The finger stayed down after a swipe: send the swipe's keys again, as a held key repeats on a keyboard.
    case swipeRepeat(SwipeDirection)
}

struct GestureConfig: Equatable {
    var holdEnabled = true
    var maxTaps = 1
    var swipes = false
    var instant = true
    /// The hold's keys go down with the finger, and come up again if the touch turns out to be a tap or a swipe.
    var pressAtOnce = false
    /// After a tap or swipe, the next touch does not press at once for this long, so that the short presses it leaves
    /// can never add up to a double click of the hold's keys (macOS's double-click interval, 0.5 s unless changed).
    var quietWindow: TimeInterval = 0.5
    var holdDelay: TimeInterval = 0.25    // a touch still and down this long is a hold
    var tapInterval: TimeInterval = 0.3   // the next tap of a double or triple tap comes within this
    var slop: CGFloat = 10                // a tap may wander this far (a hold may wander up to a swipe)
    var swipeDistance: CGFloat = 24       // a swipe goes this far
    /// Swipes whose keys repeat while the finger stays down after the swipe.
    var repeatingSwipes: Set<SwipeDirection> = []
    var repeatDelay: TimeInterval = 0.5       // from the swipe to the first repeat (macOS: Keyboard > Delay until repeat)
    var repeatInterval: TimeInterval = 0.083  // between repeats (macOS: Keyboard > Key repeat rate)
}

/// Tells holds, taps (single, double, triple) and swipes apart. It knows no clock: every call gets the time, and when
/// `deadline` is set the host calls `tick` then. Points are in screen coordinates, y up.
///
/// With `pressAtOnce`, a touch begins as a hold at once (`holdBegan` on down). If it turns out to be a tap or a swipe,
/// `holdEnded` comes first, then the tap or swipe; a single tap that began that way needs nothing more, it was the press.
final class GestureMachine {
    var config: GestureConfig {
        didSet { pendingTaps = 0; tapsDueAt = nil; pendingPressed = false }
    }
    private enum Phase: Equatable {
        case idle
        /// `pressed`: the hold's keys went down with the finger.
        case undecided(start: CGPoint, holdAt: TimeInterval?, moved: Bool, pressed: Bool)
        case holding    // the hold's keys are down, and stay down until the finger lifts
        case repeating(SwipeDirection, next: TimeInterval)  // swiped and still down: the swipe's keys repeat
        case finished   // decided (a swipe, or nothing to do): the rest of this touch is ignored
    }
    private var phase = Phase.idle
    private var pendingTaps = 0
    private var pendingPressed = false   // the first tap of those pending was a press at once
    private var tapsDueAt: TimeInterval?
    private var lastQuickEnd: TimeInterval?  // when the last tap or swipe lifted

    init(config: GestureConfig) { self.config = config }

    var deadline: TimeInterval? {
        var times: [TimeInterval] = []
        if case .undecided(_, let holdAt?, _, _) = phase { times.append(holdAt) }
        if case .repeating(_, let next) = phase { times.append(next) }
        if let tapsDueAt { times.append(tapsDueAt) }
        return times.min()
    }

    func down(at point: CGPoint, time: TimeInterval) -> [GestureOutput] {
        guard phase == .idle else { return [] }
        if config.instant {
            phase = config.holdEnabled ? .holding : .finished
            return config.holdEnabled ? [.holdBegan] : []
        }
        tapsDueAt = nil  // while the finger is down, this touch may still join the taps before it
        let quiet = lastQuickEnd.map { time - $0 >= config.quietWindow } ?? true
        let pressed = config.pressAtOnce && config.holdEnabled && pendingTaps == 0 && quiet
        phase = .undecided(start: point, holdAt: config.holdEnabled ? time + config.holdDelay : nil, moved: false, pressed: pressed)
        return pressed ? [.holdBegan] : []
    }

    /// Without swipes, where the finger goes does not matter: a hold for voice input survives a drifting finger.
    func move(to point: CGPoint, time: TimeInterval) -> [GestureOutput] {
        guard config.swipes, case .undecided(let start, let holdAt, let moved, let pressed) = phase else { return [] }
        let dx = point.x - start.x, dy = point.y - start.y
        let distance = hypot(dx, dy)
        if distance >= config.swipeDistance {
            let direction: SwipeDirection = abs(dx) > abs(dy) ? (dx > 0 ? .right : .left) : (dy > 0 ? .up : .down)
            phase = config.repeatingSwipes.contains(direction) ? .repeating(direction, next: time + config.repeatDelay) : .finished
            return (pressed ? [.holdEnded] : []) + flush() + [.swipe(direction)]
        }
        if !moved && distance > config.slop { phase = .undecided(start: start, holdAt: holdAt, moved: true, pressed: pressed) }
        return []
    }

    func up(time: TimeInterval) -> [GestureOutput] {
        switch phase {
        case .idle:
            return []
        case .holding:
            phase = .idle
            return [.holdEnded]
        case .finished, .repeating:
            phase = .idle
            lastQuickEnd = time
            return []
        case .undecided(_, _, let moved, let pressed):
            phase = .idle
            lastQuickEnd = time
            let out: [GestureOutput] = pressed ? [.holdEnded] : []
            if moved || config.maxTaps == 0 { return out + flush() }  // wandered off, or taps do nothing
            pendingTaps += 1
            if pendingTaps == 1 { pendingPressed = pressed }
            if pendingTaps >= config.maxTaps { return out + flush() }  // no more taps can follow: no reason to wait
            tapsDueAt = time + config.tapInterval
            return out
        }
    }

    func tick(time: TimeInterval) -> [GestureOutput] {
        var out: [GestureOutput] = []
        // A finger that drifted but did not swipe is still a hold: pressing on glass is never perfectly still.
        if case .undecided(_, let holdAt?, _, let pressed) = phase, time >= holdAt {
            phase = .holding
            out += flush() + (pressed ? [] : [.holdBegan])  // taps before this touch were complete
        }
        if case .repeating(let direction, var next) = phase, time >= next {
            // Late by many intervals (the app was busy): send one, not a burst.
            out.append(.swipeRepeat(direction))
            next += config.repeatInterval
            if next <= time { next = time + config.repeatInterval }
            phase = .repeating(direction, next: next)
        }
        if phase == .idle, let due = tapsDueAt, time >= due { out += flush() }
        return out
    }

    /// Forgets everything, letting go of the hold's keys if they are down.
    func reset() -> [GestureOutput] {
        var down = phase == .holding
        if case .undecided(_, _, _, true) = phase { down = true }
        phase = .idle
        pendingTaps = 0
        pendingPressed = false
        tapsDueAt = nil
        return down ? [.holdEnded] : []
    }

    private func flush() -> [GestureOutput] {
        tapsDueAt = nil
        guard pendingTaps > 0 else { return [] }
        let count = pendingTaps, pressed = pendingPressed
        pendingTaps = 0
        pendingPressed = false
        // A single tap that pressed at once has already been sent: it was the short press of the hold's keys.
        return count == 1 && pressed ? [] : [.taps(count)]
    }
}

/// A timer that also fires while AppKit tracks a touch or a mouse drag, when the run loop is not in its default mode.
@discardableResult
func commonTimer(_ interval: TimeInterval, _ block: @escaping () -> Void) -> Timer {
    let timer = Timer(timeInterval: max(0, interval), repeats: false) { _ in block() }
    RunLoop.main.add(timer, forMode: .common)
    return timer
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

final class ButtonView: NSView, CALayerDelegate {
    enum Source { case touch, mouse }
    /// The finger (or mouse) went down, moved, or came up; points are in screen coordinates.
    var onDown: (NSPoint) -> Void = { _ in }
    var onMove: (NSPoint) -> Void = { _ in }
    var onUp: () -> Void = {}
    var onMoved: () -> Void = {}
    var moveMode = false { didSet { refresh() } }
    var recording = false { didSet { refresh() } }
    var pressed = false { didSet { refresh() } }
    var ready = true { didSet { refresh() } }
    var label = "🎤" { didSet { refresh() } }
    private var active: Source?
    private var dragStart: (screen: NSPoint, origin: NSPoint)?
    /// Shown instead of the label while a tap or swipe sends its keys, until the finger lifts and a moment after.
    private var shownGlyph: String?
    private var glyphTimer: Timer?

    // Everything is drawn in layers that change only when the state does: nothing runs while the button sits still.
    private let disc = CAShapeLayer()
    private let text = CATextLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer = CALayer()
        layer?.masksToBounds = false
        disc.path = CGPath(ellipseIn: bounds.insetBy(dx: 2, dy: 2), transform: nil)
        disc.frame = bounds
        disc.lineWidth = 2
        disc.strokeColor = NSColor.white.withAlphaComponent(0.8).cgColor
        layer?.addSublayer(disc)
        text.alignmentMode = .center
        text.contentsScale = NSScreen.main?.backingScaleFactor ?? 2
        text.foregroundColor = NSColor.white.cgColor
        layer?.addSublayer(text)
        let touches = Touches(target: nil, action: nil)
        touches.owner = self
        touches.allowedTouchTypes = .direct
        addGestureRecognizer(touches)
        refresh(animated: false)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        text.contentsScale = window?.backingScaleFactor ?? 2
    }

    /// While a tap or swipe sends its keys: show their glyph, pop it in, and keep it until the finger lifts.
    func showAction(_ glyph: String) {
        glyphTimer?.invalidate()
        shownGlyph = glyph
        refresh(animated: false)
        pop(scale: 1.18, color: .systemGreen)
        if active == nil { scheduleRestore() }
    }

    /// Each repeat of a held swipe: a small beat, so the repeating can be seen.
    func pulse() {
        let beat = CAKeyframeAnimation(keyPath: "transform.scale")
        beat.values = [1, 1.07, 1]
        beat.duration = 0.07
        for l in [disc, text] as [CALayer] { l.add(beat, forKey: "beat") }
    }

    private func scheduleRestore() {
        glyphTimer?.invalidate()
        glyphTimer = commonTimer(0.35) { [weak self] in
            guard let self else { return }
            self.shownGlyph = nil
            self.refresh(animated: true)
        }
    }

    private func pop(scale: CGFloat, color: NSColor) {
        let grow = CAKeyframeAnimation(keyPath: "transform.scale")
        grow.values = [1, scale, 1]
        grow.keyTimes = [0, 0.35, 1]
        grow.duration = 0.28
        grow.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)]
        let tint = CABasicAnimation(keyPath: "fillColor")
        tint.fromValue = color.withAlphaComponent(0.9).cgColor
        tint.duration = 0.35
        for l in [disc, text] as [CALayer] { l.add(grow, forKey: "pop") }
        disc.add(tint, forKey: "tint")
    }

    /// Puts the layers in the state's look. Animations are one-shot and short; none repeats.
    private func refresh(animated: Bool = true) {
        let fill: NSColor = pressed ? .systemRed : recording ? .systemPurple : moveMode ? .systemBlue : ready ? .black : .systemOrange
        let alpha: CGFloat = pressed || recording ? 0.85 : 0.55
        let glyph = recording ? "⌨" : moveMode ? "✥" : !ready ? "!" : pressed ? label : shownGlyph ?? label
        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(0.15)
        disc.fillColor = fill.withAlphaComponent(alpha).cgColor
        let scale: CGFloat = pressed ? 1.08 : 1
        for l in [disc, text] as [CALayer] {
            l.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            l.position = CGPoint(x: bounds.midX, y: bounds.midY)
            l.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
        }
        // As large as fits: 42% of the button for one character, smaller for wider text, so 2–3 characters stay inside.
        var size = bounds.height * 0.42
        let room = bounds.width * 0.72
        let width = (glyph as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: .semibold)]).width
        if width > room { size *= room / width }
        let font = NSFont.systemFont(ofSize: size, weight: .semibold)
        text.font = font
        text.fontSize = size
        text.string = glyph
        let lineHeight = ceil(font.ascender - font.descender)
        text.bounds = CGRect(x: 0, y: 0, width: bounds.width, height: lineHeight)
        CATransaction.commit()
    }

    private func begin(_ source: Source, at point: NSPoint) {
        guard active == nil else { return }
        active = source
        if moveMode, let window { dragStart = (point, window.frame.origin) } else { onDown(point) }
    }
    private func move(_ source: Source, to point: NSPoint) {
        guard active == source else { return }
        if moveMode {
            guard let start = dragStart else { return }
            window?.setFrameOrigin(NSPoint(x: start.origin.x + point.x - start.screen.x, y: start.origin.y + point.y - start.screen.y))
        } else {
            onMove(point)
        }
    }
    private func end(_ source: Source) {
        guard active == source else { return }
        active = nil
        if dragStart != nil { dragStart = nil; onMoved() } else { onUp() }
        if shownGlyph != nil { scheduleRestore() }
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

let iconChoices: [String] = ["🎤", "🎙", "🗣", "💬", "⌨️", "●", "◎", "✦", "⭐️", "🔴", "🟢", "🔵", "👆", "✋", "🐱", "🐶", "🦊", "🐼", "🌙", "⚡️"]

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let defaults = UserDefaults.standard
    var panel: Panel!
    var button: ButtonView!
    var item: NSStatusItem!
    let hint = Hint()
    var recorder: Recorder?
    var settings = GestureSettings.initial
    let machine = GestureMachine(config: GestureConfig())
    var tickTimer: Timer?
    var held: Chord?  // the hold's keys while they are down, so exactly those come up again
    var safety: Timer?
    var signals: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // One button is enough: a Login Item and the LaunchAgent may both start it at login. The first to take the lock
        // stays; the lock goes with the process, however it ends.
        let lock = open(NSTemporaryDirectory() + "local.floatkey.lock", O_CREAT | O_RDWR, 0o600)
        if lock < 0 || flock(lock, LOCK_EX | LOCK_NB) != 0 { exit(0) }

        defaults.register(defaults: ["Label": "🎤", "Size": 64.0, "MaxHold": 120.0])
        loadSettings()
        let size = max(32, defaults.double(forKey: "Size"))
        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 800, height: 600)
        var origin = NSPoint(x: visible.maxX - size - 16, y: visible.midY - size / 2)
        if defaults.object(forKey: "X") != nil { origin = NSPoint(x: defaults.double(forKey: "X"), y: defaults.double(forKey: "Y")) }

        panel = makePanel(NSRect(origin: origin, size: NSSize(width: size, height: size)))
        panel.hasShadow = true
        button = ButtonView(frame: NSRect(x: 0, y: 0, width: size, height: size))
        button.label = defaults.string(forKey: "Label") ?? "🎤"
        button.onDown = { [weak self] p in self?.touchDown(p) }
        button.onMove = { [weak self] p in self?.touchMoved(p) }
        button.onUp = { [weak self] in self?.touchUp() }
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
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.letGo() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) {
            [weak self] _ in self?.keepOnScreen()
        }
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { [weak self] in self?.letGo(); exit(0) }
            source.resume()
            signals.append(source)
        }
    }

    func applicationWillTerminate(_ notification: Notification) { letGo() }

    // MARK: Settings

    func loadSettings() {
        // Before 0.3 there was one key: "Chord" (0.2) or "Key" (0.1). It becomes the hold, and a tap does the same.
        var fallback = Chord(stored: defaults.object(forKey: "Chord"))
        if fallback == nil, let name = defaults.string(forKey: "Key") { fallback = Chord(legacy: name) }
        settings = GestureSettings(stored: defaults.dictionary(forKey: "Gestures"), fallbackHold: fallback)
        applySettings()
    }

    func saveSettings() {
        defaults.set(settings.stored, forKey: "Gestures")
        defaults.removeObject(forKey: "Chord")
        defaults.removeObject(forKey: "Key")
        applySettings()
    }

    func applySettings() {
        letGo()
        var config = machine.config
        config.holdEnabled = settings.holdChord != nil
        config.maxTaps = settings.maxTaps
        config.swipes = settings.swipes
        config.instant = settings.instant
        config.pressAtOnce = settings.pressesAtOnce
        config.repeatingSwipes = settings.repeatingSwipes
        config.repeatDelay = NSEvent.keyRepeatDelay        // the user's own Keyboard settings
        config.repeatInterval = max(0.015, NSEvent.keyRepeatInterval)
        config.quietWindow = max(config.tapInterval, NSEvent.doubleClickInterval)
        machine.config = config
    }

    func setAction(_ g: GestureKind, _ a: Action) {
        settings.actions[g] = a
        saveSettings()
    }

    private var reportedPermission: Bool?

    func refreshPermission() {
        let ready = CGPreflightPostEventAccess()
        if reportedPermission != ready { NSLog("FloatKey: Accessibility permission %@", ready ? "granted" : "missing") }
        reportedPermission = ready
        button.ready = ready
    }

    // MARK: Touches

    func now() -> TimeInterval { ProcessInfo.processInfo.systemUptime }

    func touchDown(_ p: NSPoint) {
        if let recorder, recorder.isActive {  // a touch while recording cancels it
            recorder.cancel()
            return
        }
        perform(machine.down(at: p, time: now()))
    }

    // The machine first catches up with the clock: a hold that fell due goes down before the move or lift is judged.
    func touchMoved(_ p: NSPoint) { perform(machine.tick(time: now()) + machine.move(to: p, time: now())) }
    func touchUp() { perform(machine.tick(time: now()) + machine.up(time: now())) }

    func perform(_ outputs: [GestureOutput]) {
        for output in outputs {
            if case .swipeRepeat = output {} else { NSLog("FloatKey: %@", "\(output)") }
            switch output {
            case .holdBegan: holdDown()
            case .holdEnded: holdUp()
            case .taps(let n): fire([.tap1, .tap2, .tap3][min(n, 3) - 1])
            case .swipe(let d): fire([.up: .swipeUp, .down: .swipeDown, .left: .swipeLeft, .right: .swipeRight][d]!)
            case .swipeRepeat(let d): fire([.up: .swipeUp, .down: .swipeDown, .left: .swipeLeft, .right: .swipeRight][d]!, again: true)
            }
        }
        // Wake when the machine has something to decide, e.g. a hold after 0.25 s or a tap after the double-tap wait.
        tickTimer?.invalidate()
        tickTimer = nil
        if let deadline = machine.deadline {
            tickTimer = commonTimer(deadline - now()) { [weak self] in
                guard let self else { return }
                self.perform(self.machine.tick(time: self.now()))
            }
        }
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

    func fire(_ g: GestureKind, again: Bool = false) {
        guard let c = settings.chord(for: g) else { return }
        if again { button.pulse() } else { button.showAction(chordGlyph(c)) }
        send(c, down: true)
        send(c, down: false)
    }

    func holdDown() {
        guard held == nil, let c = settings.holdChord else { return }
        held = c
        button.pressed = true
        send(c, down: true)
        safety = commonTimer(max(1, defaults.double(forKey: "MaxHold"))) { [weak self] in self?.letGo() }
    }

    func holdUp() {
        guard let c = held else { return }
        held = nil
        button.pressed = false
        safety?.invalidate()
        send(c, down: false)
    }

    /// Lets go of everything, wherever the gesture was.
    func letGo() {
        tickTimer?.invalidate()
        tickTimer = nil
        _ = machine.reset()
        holdUp()
    }

    // MARK: Recording

    func startRecording(for g: GestureKind) {
        letGo()
        if button.moveMode { button.moveMode = false }
        // After the menu has closed, so its own tracking does not get in the way.
        DispatchQueue.main.async { [self] in
            let recorder = Recorder { [weak self] result in self?.recorded(result, for: g) }
            guard recorder.start() else {
                hint.show("录制需要「辅助功能」权限\n请在 系统设置 → 隐私与安全性 → 辅助功能 里打开 FloatKey", near: panel.frame, for: 5)
                return
            }
            self.recorder = recorder
            button.recording = true
            hint.show("「\(g.title)」：请在键盘上按下要录制的按键或组合键\n（点悬浮球取消）", near: panel.frame)
        }
    }

    func recorded(_ result: Chord?, for g: GestureKind) {
        button.recording = false
        if let result, !result.isEmpty {
            setAction(g, .chord(result))
            hint.show("「\(g.title)」已录制：\(result.display)", near: panel.frame, for: 2.5)
        } else {
            hint.show("已取消", near: panel.frame, for: 1.5)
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

    private final class Choice: NSObject {
        let gesture: GestureKind
        let action: Action?  // nil: record
        init(_ g: GestureKind, _ a: Action?) { gesture = g; action = a }
    }

    private func entry(_ title: String, _ g: GestureKind, _ a: Action?, on: Bool = false) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(choose(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = Choice(g, a)
        item.state = on ? .on : .off
        return item
    }

    private func describe(_ g: GestureKind) -> String {
        switch settings.action(g) {
        case .none: return "无"
        case .sameAsHold: return settings.holdChord.map { "同按住（\($0.display)）" } ?? "无"
        case .chord(let c): return c.display
        }
    }

    private func gestureMenu(_ g: GestureKind) -> NSMenuItem {
        let current = settings.action(g)
        let sub = NSMenu()
        sub.addItem(entry("录制按键…", g, nil))
        sub.addItem(.separator())
        let choices = g == .hold ? holdChoices : actionChoices
        var known = false
        for (title, c) in choices {
            let on = current == .chord(c)
            known = known || on
            sub.addItem(entry(title, g, .chord(c), on: on))
        }
        if case .chord(let c) = current, !known {
            sub.addItem(entry("已录制：\(c.display)", g, current, on: true))
        }
        sub.addItem(.separator())
        if g != .hold { sub.addItem(entry("同按住的按键", g, .sameAsHold, on: current == .sameAsHold)) }
        sub.addItem(entry("无", g, Action.none, on: current == .none))
        if [.swipeUp, .swipeDown, .swipeLeft, .swipeRight].contains(g) {
            sub.addItem(.separator())
            let r = NSMenuItem(title: "滑动后不松手：连续发送", action: #selector(toggleRepeat(_:)), keyEquivalent: "")
            r.target = self
            r.representedObject = g.rawValue
            r.state = settings.repeats(g) ? .on : .off
            sub.addItem(r)
        }
        let item = NSMenuItem(title: "\(g.title)：\(describe(g))", action: nil, keyEquivalent: "")
        item.submenu = sub
        return item
    }

    /// What the menu depends on besides the gesture settings.
    struct MenuState {
        var visible: Bool      // the button is on screen
        var moving: Bool       // move mode is on
        var permitted: Bool    // Accessibility permission is granted
        var version: String?
    }

    // The menu is rebuilt each time it opens, so it always shows the current state.
    func menuNeedsUpdate(_ menu: NSMenu) {
        buildMenu(menu, MenuState(visible: panel.isVisible, moving: button.moveMode, permitted: CGPreflightPostEventAccess(),
                                  version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String))
    }

    /// Top to bottom: what blocks everything, what is used most, what each gesture does, options set once, quitting.
    func buildMenu(_ menu: NSMenu, _ state: MenuState) {
        menu.removeAllItems()
        func header(_ title: String) {
            if #available(macOS 14, *) { menu.addItem(.sectionHeader(title: title)) }
        }
        func add(_ title: String, _ action: Selector?, on: Bool = false) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.state = on ? .on : .off
            menu.addItem(item)
            return item
        }

        // Nothing works without the permission, so say so first.
        if !state.permitted {
            _ = add("⚠️ 未授权：打开「辅助功能」设置…", #selector(openPrivacy))
            menu.addItem(.separator())
        }

        // The button itself.
        _ = add(state.visible ? "隐藏悬浮球" : "显示悬浮球", #selector(toggleShown))
        _ = add(state.moving ? "完成移动" : "移动悬浮球", #selector(toggleMove), on: state.moving)

        // What each gesture does.
        menu.addItem(.separator())
        header("点按")
        for g in [GestureKind.hold, .tap1, .tap2, .tap3] { menu.addItem(gestureMenu(g)) }
        header("滑动")
        for g in [GestureKind.swipeUp, .swipeDown, .swipeLeft, .swipeRight] { menu.addItem(gestureMenu(g)) }

        // Options that are set once.
        menu.addItem(.separator())
        header("选项")
        if !settings.instant {
            let eager = add("按下立即按键（按住更跟手）", #selector(togglePressAtOnce), on: settings.pressesAtOnce)
            eager.isEnabled = settings.pressAtOnceAllowed
            let why = settings.pressAtOnceAllowed
                ? (settings.pressesAtOnce ? "手指一碰就按下；是点击或滑动时，先松开再发它们的键" : "关闭时：按住要等 0.25 秒才按下")
                : "单击设成了别的键时不能用"
            if #available(macOS 14.4, *) {
                eager.subtitle = why
            } else {
                let note = NSMenuItem(title: why, action: nil, keyEquivalent: "")
                note.isEnabled = false
                menu.addItem(note)
            }
        }
        menu.addItem(iconMenu())

        menu.addItem(.separator())
        _ = add("退出 FloatKey", #selector(quit))
        if let version = state.version {
            let v = NSMenuItem(title: "版本 \(version)", action: nil, keyEquivalent: "")
            v.isEnabled = false
            menu.addItem(v)
        }
    }

    @objc private func choose(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? Choice else { return }
        if let a = choice.action { setAction(choice.gesture, a) } else { startRecording(for: choice.gesture) }
    }

    private func iconMenu() -> NSMenuItem {
        let current = button.label
        let sub = NSMenu()
        for icon in iconChoices {
            let item = NSMenuItem(title: icon, action: #selector(chooseIcon(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = icon
            item.state = icon == current ? .on : .off
            sub.addItem(item)
        }
        if !iconChoices.contains(current) {
            let item = NSMenuItem(title: current, action: nil, keyEquivalent: "")
            item.state = .on
            sub.addItem(item)
        }
        sub.addItem(.separator())
        let custom = NSMenuItem(title: "自定义文字或表情…", action: #selector(customIcon), keyEquivalent: "")
        custom.target = self
        sub.addItem(custom)
        let item = NSMenuItem(title: "按钮图标：\(current)", action: nil, keyEquivalent: "")
        item.submenu = sub
        return item
    }

    func setIcon(_ icon: String) {
        let trimmed = icon.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let short = String(trimmed.prefix(3))  // a button this small fits a few characters at most
        button.label = short
        defaults.set(short, forKey: "Label")
    }

    @objc func chooseIcon(_ sender: NSMenuItem) {
        if let icon = sender.representedObject as? String { setIcon(icon) }
    }

    /// Asks for any text or emoji. The alert needs focus to be typed into, so FloatKey comes to the front for it,
    /// and the app that had focus gets it back afterwards.
    @objc func customIcon() {
        DispatchQueue.main.async { [self] in
            let previous = NSWorkspace.shared.frontmostApplication
            let alert = NSAlert()
            alert.messageText = "按钮图标"
            alert.informativeText = "输入 1 到 3 个字符，例如 🎤、说、Go。按 ⌃⌘空格 可以打开表情面板。"
            let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
            field.stringValue = button.label
            alert.accessoryView = field
            alert.addButton(withTitle: "好")
            alert.addButton(withTitle: "取消")
            alert.window.initialFirstResponder = field
            NSApp.activate(ignoringOtherApps: true)
            let answer = alert.runModal()
            if answer == .alertFirstButtonReturn { setIcon(field.stringValue) }
            if let previous, previous != NSRunningApplication.current { previous.activate() }
        }
    }

    @objc func toggleRepeat(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String, let g = GestureKind(rawValue: name) else { return }
        settings.repeatChoice[g] = !settings.repeats(g)
        saveSettings()
    }

    @objc func togglePressAtOnce() {
        settings.pressAtOnce.toggle()
        saveSettings()
    }

    @objc func toggleMove() {
        letGo()
        recorder?.cancel()
        button.moveMode.toggle()
    }

    @objc func toggleShown() {
        letGo()
        recorder?.cancel()
        if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
    }

    @objc func openPrivacy() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc func quit() {
        letGo()
        recorder?.cancel()
        exit(0)  // a clean exit: launchd does not restart it until the next login
    }
}
