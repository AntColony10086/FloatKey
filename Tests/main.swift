// Tests for FloatKey's chord logic, built together with Sources/FloatKey.swift:
//   swiftc Sources/FloatKey.swift Tests/main.swift -o build/tests && build/tests
// They need no permission: events are made in memory and handed to the recorder directly.
import AppKit

var failures = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if !ok { failures += 1; print("FAIL (line \(line)): \(what)") }
}

let rOpt = mod(named: "rightoption")!, lOpt = mod(named: "leftoption")!
let lCmd = mod(named: "leftcommand")!, lShift = mod(named: "leftshift")!, fn = mod(named: "fn")!

func keyEvent(_ code: CGKeyCode, down: Bool, flags: UInt64 = 0, repeating: Bool = false, own: Bool = false) -> CGEvent {
    let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!
    e.flags = CGEventFlags(rawValue: flags)
    if repeating { e.setIntegerValueField(.keyboardEventAutorepeat, value: 1) }
    if own { e.setIntegerValueField(.eventSourceUserData, value: ownEventMarker) }
    return e
}
func flagsEvent(_ m: Mod, flags: UInt64) -> CGEvent {
    let e = keyEvent(m.code, down: true, flags: flags)
    e.type = .flagsChanged
    return e
}

/// Feeds events to a recorder and returns what it recorded, plus which events it swallowed.
func record(_ events: [(CGEventType, CGEvent)]) -> (Chord?, [Bool]) {
    var result: Chord?
    let r = Recorder { result = $0 }
    let swallowed = events.map { r.handle($0.0, $0.1) == nil }
    return (result, swallowed)
}

// MARK: Chord storage and display

do {
    let c = Chord(mods: [lCmd, lShift], key: 9)
    check(Chord(stored: c.stored) == c, "a chord survives being stored")
    check(Chord(stored: Chord(mods: [rOpt], key: nil).stored) == Chord(mods: [rOpt], key: nil), "a lone modifier survives being stored")
    check(Chord(stored: ["mods": [String](), "key": -1]) == nil, "an empty stored chord is rejected")
    check(Chord(stored: "rubbish") == nil, "a malformed stored chord is rejected")
    check(Chord(legacy: "rightoption") == Chord(mods: [rOpt], key: nil), "0.1 setting rightoption still reads")
    check(Chord(legacy: "F18") == Chord(mods: [], key: 79), "0.1 setting F18 still reads")
    check(Chord(legacy: "105") == Chord(mods: [], key: 105), "0.1 numeric key code still reads")
    check(Chord(legacy: "nonsense") == nil, "an unknown 0.1 setting is rejected")

    check(Chord(mods: [rOpt], key: nil).display == "右⌥", "right Option shows as 右⌥, got \(Chord(mods: [rOpt], key: nil).display)")
    check(Chord(mods: [lOpt], key: nil).display == "左⌥", "left Option shows as 左⌥")
    check(Chord(mods: [fn], key: nil).display == "fn", "fn shows as fn")
    check(Chord(mods: [], key: 79).display == "F18", "F18 shows as F18")
    // Display order follows Apple's ⌃⌥⇧⌘ whatever order the keys went down in.
    let shiftCmd = Chord(mods: [lShift, lCmd], key: 49)
    check(shiftCmd.display == "⇧⌘空格", "⇧⌘Space displays in Apple order, got \(shiftCmd.display)")
}

// MARK: Event sequences

do {
    let c = Chord(mods: [lCmd, lShift], key: 9)
    let down = chordEvents(c, down: true), up = chordEvents(c, down: false)
    check(down.map(\.code) == [lCmd.code, lShift.code, 9], "combo goes down modifiers first, then the key")
    check(down.map(\.modifier) == [true, true, false], "modifiers are flagsChanged, the key is a key event")
    check(down[0].flags == lCmd.flags && down[1].flags == lCmd.flags | lShift.flags, "flags accumulate as modifiers go down")
    check(down[2].flags == lCmd.flags | lShift.flags, "the key carries all modifier flags")
    check(up.map(\.code) == [9, lShift.code, lCmd.code], "combo comes up key first, then modifiers in reverse")
    check(up.map(\.down) == [false, false, false], "every release event is an up")
    check(up[1].flags == lCmd.flags && up[2].flags == 0, "flags drop as modifiers come up, ending at none")

    let lone = Chord(mods: [rOpt], key: nil)
    check(chordEvents(lone, down: true) == [KeyEvent(code: 61, down: true, flags: rOpt.flags, modifier: true)], "right Option down")
    check(chordEvents(lone, down: false) == [KeyEvent(code: 61, down: false, flags: 0, modifier: true)], "right Option up")
    check(rOpt.flags & 0x40 != 0 && rOpt.flags & 0x20 == 0, "right Option carries the right-side device bit only")

    let plain = Chord(mods: [], key: 79)
    check(chordEvents(plain, down: true).count == 1 && chordEvents(plain, down: false).count == 1, "a plain key is one down and one up")
}

// MARK: Recording

do {
    // ⌘⇧V: cmd down, shift down, V down, V up, shift up, cmd up.
    let c = lCmd.flags, cs = lCmd.flags | lShift.flags
    let (got, swallowed) = record([
        (.flagsChanged, flagsEvent(lCmd, flags: c)), (.flagsChanged, flagsEvent(lShift, flags: cs)),
        (.keyDown, keyEvent(9, down: true, flags: cs)), (.keyUp, keyEvent(9, down: false, flags: cs)),
        (.flagsChanged, flagsEvent(lShift, flags: c)), (.flagsChanged, flagsEvent(lCmd, flags: 0)),
    ])
    check(got == Chord(mods: [lCmd, lShift], key: 9), "records ⌘⇧V, got \(String(describing: got?.display))")
    check(swallowed.allSatisfy { $0 }, "recording swallows the whole combo, so nothing types into the app")
}

do {
    // Right Option alone: down then up, no ordinary key.
    let (got, _) = record([(.flagsChanged, flagsEvent(rOpt, flags: rOpt.flags)), (.flagsChanged, flagsEvent(rOpt, flags: 0))])
    check(got == Chord(mods: [rOpt], key: nil), "records right Option alone, got \(String(describing: got?.display))")
}

do {
    // Left and right Option told apart.
    let (got, _) = record([(.flagsChanged, flagsEvent(lOpt, flags: lOpt.flags)), (.flagsChanged, flagsEvent(lOpt, flags: 0))])
    check(got == Chord(mods: [lOpt], key: nil), "records left Option, not right")
}

do {
    // A keyboard that sets only the generic Option bit, no side bit.
    let (got, _) = record([(.flagsChanged, flagsEvent(rOpt, flags: CGEventFlags.maskAlternate.rawValue)),
                           (.flagsChanged, flagsEvent(rOpt, flags: 0))])
    check(got == Chord(mods: [rOpt], key: nil), "records right Option from a keyboard without side bits")
}

do {
    // ⌘ and ⌥ together with nothing else: both modifiers, in the order pressed.
    let co = lCmd.flags | rOpt.flags
    let (got, _) = record([
        (.flagsChanged, flagsEvent(lCmd, flags: lCmd.flags)), (.flagsChanged, flagsEvent(rOpt, flags: co)),
        (.flagsChanged, flagsEvent(rOpt, flags: lCmd.flags)), (.flagsChanged, flagsEvent(lCmd, flags: 0)),
    ])
    check(got == Chord(mods: [lCmd, rOpt], key: nil), "records two modifiers pressed together")
}

do {
    // The first key wins; a second one before release does not change it.
    let (got, _) = record([(.keyDown, keyEvent(0, down: true)), (.keyDown, keyEvent(11, down: true)),
                           (.keyUp, keyEvent(0, down: false)), (.keyUp, keyEvent(11, down: false))])
    check(got == Chord(mods: [], key: 0), "the first key pressed is what is recorded")
}

do {
    // FloatKey's own posted events are let through and never recorded.
    let (got, swallowed) = record([(.keyDown, keyEvent(0, down: true, own: true)), (.keyUp, keyEvent(0, down: false, own: true))])
    check(got == nil, "FloatKey's own events are not recorded")
    check(!swallowed.contains(true), "FloatKey's own events pass through")
}

do {
    // An auto-repeat key down is not taken as the press.
    let (got, _) = record([(.keyDown, keyEvent(0, down: true, repeating: true))])
    check(got == nil, "an auto-repeat event is not recorded")
}

do {
    // The Globe key: fn flagsChanged plus key code 179 events; it records as fn.
    let (got, _) = record([
        (.flagsChanged, flagsEvent(fn, flags: fn.flags)), (.keyDown, keyEvent(globeKeyCode, down: true, flags: fn.flags)),
        (.keyUp, keyEvent(globeKeyCode, down: false, flags: fn.flags)), (.flagsChanged, flagsEvent(fn, flags: 0)),
    ])
    check(got == Chord(mods: [fn], key: nil), "the Globe key records as fn, got \(String(describing: got?.display))")
}

do {
    // A key with a modifier still held after it: the modifier counts, the later release changes nothing.
    let s = lShift.flags
    let (got, _) = record([
        (.flagsChanged, flagsEvent(lShift, flags: s)), (.keyDown, keyEvent(0, down: true, flags: s)),
        (.flagsChanged, flagsEvent(lShift, flags: 0)), (.keyUp, keyEvent(0, down: false)),
    ])
    check(got == Chord(mods: [lShift], key: 0), "⇧A recorded even when shift is released before A")
}

print(failures == 0 ? "all tests passed" : "\(failures) test(s) failed")
exit(failures == 0 ? 0 : 1)
