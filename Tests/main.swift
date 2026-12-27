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

// MARK: Gestures

let origin = CGPoint(x: 100, y: 100)
func at(_ dx: CGFloat, _ dy: CGFloat) -> CGPoint { CGPoint(x: origin.x + dx, y: origin.y + dy) }

/// Runs a script of touches against a machine, calling tick at every deadline that falls due, as the app's timer would.
/// Steps: ("d", t) down, ("u", t) up, ("m", t, dx, dy) move, ("w", t) just let time pass to t.
func run(_ config: GestureConfig, _ steps: [(String, TimeInterval, CGFloat, CGFloat)]) -> [(TimeInterval, GestureOutput)] {
    let m = GestureMachine(config: config)
    var out: [(TimeInterval, GestureOutput)] = []
    func advance(to t: TimeInterval) {
        while let d = m.deadline, d <= t { out += m.tick(time: d).map { (d, $0) } }
    }
    for (kind, t, dx, dy) in steps {
        advance(to: t)
        switch kind {
        case "d": out += m.down(at: at(dx, dy), time: t).map { (t, $0) }
        case "u": out += m.up(time: t).map { (t, $0) }
        case "m": out += m.move(to: at(dx, dy), time: t).map { (t, $0) }
        default: break
        }
    }
    advance(to: 1_000)
    return out
}
func d(_ t: TimeInterval) -> (String, TimeInterval, CGFloat, CGFloat) { ("d", t, 0, 0) }
func u(_ t: TimeInterval) -> (String, TimeInterval, CGFloat, CGFloat) { ("u", t, 0, 0) }
func mv(_ t: TimeInterval, _ dx: CGFloat, _ dy: CGFloat) -> (String, TimeInterval, CGFloat, CGFloat) { ("m", t, dx, dy) }
func outs(_ r: [(TimeInterval, GestureOutput)]) -> [GestureOutput] { r.map(\.1) }

var full = GestureConfig()
full.maxTaps = 3; full.swipes = true; full.instant = false
var instant = GestureConfig()  // hold + plain tap of the same keys: the 0.2 behavior

do {
    // Instant mode: keys go down the moment the finger does, whatever happens next.
    let r = run(instant, [d(0), u(0.05)])
    check(outs(r) == [.holdBegan, .holdEnded], "instant: a quick tap is keys down and up")
    check(r.first?.0 == 0, "instant: keys go down at once, no 0.25 s wait")
    check(outs(run(instant, [d(0), mv(0.1, 80, 0), u(2)])) == [.holdBegan, .holdEnded], "instant: moving does not interrupt")
}

do {
    // A hold: still and down past 0.25 s.
    let r = run(full, [d(0), u(3)])
    check(outs(r) == [.holdBegan, .holdEnded], "hold: down, then up when the finger lifts, got \(outs(r))")
    check(r[0].0 == 0.25, "hold begins at 0.25 s, got \(r[0].0)")
    check(r[1].0 == 3, "hold ends when the finger lifts")
}

do {
    let r = run(full, [d(0), u(0.1)])
    check(outs(r) == [.taps(1)], "a single tap")
    check(abs(r[0].0 - 0.4) < 1e-9, "a single tap is sent once the double-tap wait (0.3 s) has passed, got \(r[0].0)")
}

do {
    check(outs(run(full, [d(0), u(0.1), d(0.25), u(0.33)])) == [.taps(2)], "a double tap")
    let r = run(full, [d(0), u(0.08), d(0.2), u(0.28), d(0.4), u(0.48)])
    check(outs(r) == [.taps(3)], "a triple tap")
    check(r[0].0 == 0.48, "the third tap is sent at once: no fourth can follow, got \(r[0].0)")
}

do {
    // Two taps too far apart are two single taps.
    check(outs(run(full, [d(0), u(0.1), d(0.6), u(0.7)])) == [.taps(1), .taps(1)], "slow taps are separate singles")
}

do {
    // With at most double taps, the second tap is sent at once.
    var two = full; two.maxTaps = 2
    let r = run(two, [d(0), u(0.1), d(0.2), u(0.28)])
    check(outs(r) == [.taps(2)] && r[0].0 == 0.28, "with nothing past double, a double tap is sent without waiting")
    // With only single taps, a tap is sent the moment the finger lifts.
    var one = full; one.maxTaps = 1
    let r1 = run(one, [d(0), u(0.1)])
    check(outs(r1) == [.taps(1)] && r1[0].0 == 0.1, "with only single taps, no double-tap wait")
}

do {
    // Tap, then hold: the tap goes first, then the hold.
    let r = run(full, [d(0), u(0.1), d(0.25), u(2)])
    check(outs(r) == [.taps(1), .holdBegan, .holdEnded], "tap then hold: tap first, then hold, got \(outs(r))")
}

do {
    // A hold right after a tap does not count the hold's touch as a tap.
    let r = run(full, [d(0), u(0.1), d(0.2), u(1), d(5), u(5.05)])
    check(outs(r) == [.taps(1), .holdBegan, .holdEnded, .taps(1)], "holds and taps stay apart, got \(outs(r))")
}

do {
    // Swipes in four directions; y is up, as on screen.
    check(outs(run(full, [d(0), mv(0.05, 30, 2), u(0.1)])) == [.swipe(.right)], "swipe right")
    check(outs(run(full, [d(0), mv(0.05, -30, 3), u(0.1)])) == [.swipe(.left)], "swipe left")
    check(outs(run(full, [d(0), mv(0.05, 1, 30), u(0.1)])) == [.swipe(.up)], "swipe up")
    check(outs(run(full, [d(0), mv(0.05, 2, -30), u(0.1)])) == [.swipe(.down)], "swipe down")
    // A swipe only counts once: the rest of that touch does nothing.
    check(outs(run(full, [d(0), mv(0.05, 30, 0), mv(0.1, 90, 0), mv(0.2, 0, 90), u(0.3)])) == [.swipe(.right)], "one swipe per touch")
    // A swipe never becomes a hold, even if the finger rests afterwards.
    check(outs(run(full, [d(0), mv(0.05, 30, 0), u(3)])) == [.swipe(.right)], "a swipe that rests is not a hold")
}

do {
    // A small wobble while holding is still a hold.
    check(outs(run(full, [d(0), mv(0.1, 4, 3), mv(0.4, 6, -2), u(2)])) == [.holdBegan, .holdEnded], "a wobbling hold is a hold")
    // Once held, moving far does not make it a swipe.
    check(outs(run(full, [d(0), mv(0.5, 80, 0), u(2)])) == [.holdBegan, .holdEnded], "moving after the hold began keeps the hold")
    // Wandering past the tap slop but short of a swipe, lifted quickly: nothing.
    check(outs(run(full, [d(0), mv(0.05, 15, 0), u(0.15)])) == [], "a drag too short for a swipe and too long for a tap does nothing")
    // The bug of 0.3.0: a finger that drifts past the tap slop early, then stays down, must still be a hold.
    check(outs(run(full, [d(0), mv(0.03, 12, 5), mv(0.1, 16, 8), u(2)])) == [.holdBegan, .holdEnded],
          "a hold whose finger drifted early is still a hold, got \(outs(run(full, [d(0), mv(0.03, 12, 5), mv(0.1, 16, 8), u(2)])))")
    // A drifted press that stays down past the hold time and then swipes is still a hold (the swipe comes too late).
    check(outs(run(full, [d(0), mv(0.05, 15, 0), mv(0.5, 60, 0), u(1)])) == [.holdBegan, .holdEnded], "a late swipe during a hold is ignored")
}

do {
    // Without swipes, a drifting finger is still a hold (voice input with a shaky hand).
    var noSwipe = full; noSwipe.swipes = false
    check(outs(run(noSwipe, [d(0), mv(0.1, 40, 40), u(2)])) == [.holdBegan, .holdEnded], "without swipes, drift does not cancel a hold")
    check(outs(run(noSwipe, [d(0), mv(0.05, 40, 0), u(0.1)])) == [.taps(1)], "without swipes, a moving tap is still a tap")
}

do {
    // Without a hold, a long press is nothing, and pending taps are still sent.
    var noHold = full; noHold.holdEnabled = false
    // With no hold to tell it from, a slow press is just a tap: forgiving on a touchscreen.
    check(outs(run(noHold, [d(0), u(2)])) == [.taps(1)], "without a hold, a long press counts as a tap")
    check(outs(run(noHold, [d(0), u(0.1), d(0.2), u(0.3)])) == [.taps(2)], "without a hold, taps still work")
}

do {
    // reset lets go of a hold, and of taps waiting to be sent.
    let m = GestureMachine(config: full)
    _ = m.down(at: origin, time: 0)
    _ = m.tick(time: 0.25)
    check(m.reset() == [.holdEnded], "reset lets go of a hold")
    _ = m.down(at: origin, time: 1); _ = m.up(time: 1.1)
    check(m.reset() == [] && m.deadline == nil, "reset drops pending taps without sending them")
    check(m.up(time: 2) == [], "an up after reset does nothing")
}

do {
    // A late timer: the hold fell due but tick did not run before the next move. The app calls tick first.
    let m = GestureMachine(config: full)
    _ = m.down(at: origin, time: 0)
    let late = m.tick(time: 0.6) + m.move(to: at(30, 0), time: 0.6)
    check(late == [.holdBegan], "a hold that fell due wins over a swipe that comes after it, got \(late)")
    check(m.up(time: 1) == [.holdEnded], "and it ends on lift")
}

// MARK: Press at once

var eager = full
eager.pressAtOnce = true

do {
    // A hold: keys down with the finger, no 0.25 s wait, and only one down/up pair.
    let r = run(eager, [d(0), u(2)])
    check(outs(r) == [.holdBegan, .holdEnded], "press at once: a hold is one down and one up, got \(outs(r))")
    check(r[0].0 == 0, "press at once: keys go down with the finger")
    check(r[1].0 == 2, "press at once: keys come up with the finger")
}

do {
    // A single tap: it was the short press. Nothing else is sent, and nothing waits.
    let r = run(eager, [d(0), u(0.1)])
    check(outs(r) == [.holdBegan, .holdEnded], "press at once: a single tap is just the short press, got \(outs(r))")
}

do {
    // A double tap: the first touch pressed, is let go, and then the double tap goes (Return), not a second press.
    let r = run(eager, [d(0), u(0.1), d(0.25), u(0.33)])
    check(outs(r) == [.holdBegan, .holdEnded, .taps(2)], "press at once: double tap, got \(outs(r))")
    // A triple tap.
    let t = run(eager, [d(0), u(0.08), d(0.2), u(0.28), d(0.4), u(0.48)])
    check(outs(t) == [.holdBegan, .holdEnded, .taps(3)], "press at once: triple tap, got \(outs(t))")
}

do {
    // A swipe: the press is let go first, then the swipe's keys.
    let r = run(eager, [d(0), mv(0.05, -30, 0), u(0.1)])
    check(outs(r) == [.holdBegan, .holdEnded, .swipe(.left)], "press at once: swipe lets go first, got \(outs(r))")
}

do {
    // Right after a tap or swipe, the next touch does not press at once, so short presses never make a double click.
    let r = run(eager, [d(0), mv(0.05, -30, 0), u(0.1), d(0.3), u(2)])
    check(outs(r) == [.holdBegan, .holdEnded, .swipe(.left), .holdBegan, .holdEnded], "a hold just after a swipe still works, got \(outs(r))")
    check(r[3].0 == 0.55, "a hold just after a swipe waits the 0.25 s, as without press at once, got \(r[3].0)")
    // After the quiet window, touches press at once again.
    let q = run(eager, [d(0), u(0.1), d(2), u(4)])
    check(q.filter { $0.1 == .holdBegan }.map(\.0) == [0, 2], "after a pause, touches press at once again")
}

do {
    // Tap then hold: the second touch joins the pending tap and does not press at once; it becomes a hold at 0.25 s.
    let r = run(eager, [d(0), u(0.1), d(0.25), u(2)])
    check(outs(r) == [.holdBegan, .holdEnded, .holdBegan, .holdEnded], "tap then hold, got \(outs(r))")
}

do {
    // reset lets go of a press at once.
    let m = GestureMachine(config: eager)
    check(m.down(at: origin, time: 0) == [.holdBegan], "press at once on down")
    check(m.reset() == [.holdEnded], "reset lets go of a press at once")
}

do {
    // Which settings press at once.
    var s = GestureSettings(stored: nil, fallbackHold: Chord(legacy: "rightoption"))
    s.actions[.tap2] = .chord(Chord(mods: [], key: 36))
    check(s.pressesAtOnce, "a hold with double tap presses at once by default")
    s.actions[.tap1] = Action.none
    check(s.pressesAtOnce, "single tap set to nothing still presses at once")
    s.actions[.tap1] = .chord(Chord(mods: [], key: 49))
    check(!s.pressesAtOnce && !s.pressAtOnceAllowed, "a single tap of other keys cannot press at once")
    s.actions[.tap1] = .sameAsHold
    s.pressAtOnce = false
    check(!s.pressesAtOnce, "press at once can be turned off")
    check(GestureSettings(stored: s.stored, fallbackHold: nil).pressAtOnce == false, "press at once setting survives storing")
}

// MARK: Swipe and hold to repeat

var rep = full
rep.repeatingSwipes = [.left]
rep.repeatDelay = 0.5
rep.repeatInterval = 0.1

do {
    // Swipe left and keep the finger down 1 s: the swipe, then repeats from 0.5 s after it, every 0.1 s.
    let r = run(rep, [d(0), mv(0.05, -30, 0), u(1.05)])
    let repeats = r.filter { $0.1 == .swipeRepeat(.left) }.map(\.0)
    check(outs(r).first == .swipe(.left), "a held swipe first sends the swipe")
    check(repeats.count == 6, "repeats from 0.55 s to 1.05 s every 0.1 s: 6, got \(repeats.count) at \(repeats)")
    check(abs((repeats.first ?? 0) - 0.55) < 1e-9, "the first repeat comes after the repeat delay, got \(repeats.first ?? -1)")
    check(!outs(r).contains(.holdBegan), "a held swipe never becomes a hold")
}

do {
    // A quick flick does not repeat.
    check(outs(run(rep, [d(0), mv(0.05, -30, 0), u(0.2)])) == [.swipe(.left)], "a quick swipe does not repeat")
    // A swipe that is not set to repeat does not.
    check(outs(run(rep, [d(0), mv(0.05, 30, 0), u(2)])) == [.swipe(.right)], "a non-repeating swipe does not repeat")
}

do {
    // Lifting stops the repeats at once; nothing more is sent afterwards.
    let r = run(rep, [d(0), mv(0.05, -30, 0), u(0.75), ("w", 5, 0, 0)])
    check(r.filter { $0.1 == .swipeRepeat(.left) }.count == 3, "repeats stop when the finger lifts")
}

do {
    // Moving after the swipe does not change direction or start a new swipe; the repeats go on.
    let r = run(rep, [d(0), mv(0.05, -30, 0), mv(0.3, 40, 0), mv(0.6, 0, 80), u(0.85)])
    check(outs(r).filter { if case .swipe = $0 { return true }; return false } == [.swipe(.left)], "only the first swipe counts")
    check(r.filter { $0.1 == .swipeRepeat(.left) }.count == 4, "repeats keep their direction after the finger moves")
}

do {
    // A stalled app does not burst: a tick long overdue sends one repeat and goes on from then.
    let m = GestureMachine(config: rep)
    _ = m.down(at: origin, time: 0)
    _ = m.move(to: at(-30, 0), time: 0.05)
    check(m.tick(time: 3) == [.swipeRepeat(.left)], "an overdue tick sends one repeat, not a burst")
    check(abs((m.deadline ?? 0) - 3.1) < 1e-9, "and the next comes one interval later, got \(m.deadline ?? -1)")
    check(m.reset() == [] && m.deadline == nil, "reset stops repeating")
}

do {
    // With press at once, a held swipe lets the hold's keys up first, then swipes and repeats.
    var both = rep
    both.pressAtOnce = true
    let r = run(both, [d(0), mv(0.05, -30, 0), u(0.7)])
    check(Array(outs(r).prefix(3)) == [.holdBegan, .holdEnded, .swipe(.left)], "press at once, then swipe, got \(outs(r))")
    check(r.filter { $0.1 == .swipeRepeat(.left) }.count == 2, "and it repeats")
}

do {
    // Which keys repeat by default: editing and moving yes, pasting and Return no.
    let cmd = mod(named: "leftcommand")!, opt = mod(named: "leftoption")!, shift = mod(named: "leftshift")!
    check(repeatsByDefault(Chord(mods: [], key: 51)), "Delete repeats")
    check(repeatsByDefault(Chord(mods: [opt], key: 51)), "Option-Delete repeats")
    check(repeatsByDefault(Chord(mods: [shift], key: 123)), "Shift-Left repeats (selecting)")
    check(repeatsByDefault(Chord(mods: [], key: 49)), "Space repeats")
    check(repeatsByDefault(Chord(mods: [cmd], key: 6)), "Undo repeats")
    check(repeatsByDefault(Chord(mods: [cmd, shift], key: 6)), "Redo repeats")
    check(!repeatsByDefault(Chord(mods: [cmd], key: 9)), "Paste does not repeat")
    check(!repeatsByDefault(Chord(mods: [cmd], key: 8)), "Copy does not repeat")
    check(!repeatsByDefault(Chord(mods: [], key: 36)), "Return does not repeat")
    check(!repeatsByDefault(Chord(mods: [], key: 6)), "a plain Z does not repeat")
    check(!repeatsByDefault(Chord(mods: [mod(named: "leftcontrol")!], key: 51)), "Control-Delete does not repeat by default")
    check(!repeatsByDefault(Chord(mods: [mod(named: "rightoption")!], key: nil)), "a lone modifier does not repeat")
}

do {
    // The user's presets: left Delete and right Undo repeat; up Copy and down Paste do not.
    var s = GestureSettings(stored: nil, fallbackHold: Chord(legacy: "rightoption"))
    let cmd = mod(named: "leftcommand")!
    s.actions[.swipeLeft] = .chord(Chord(mods: [], key: 51))
    s.actions[.swipeRight] = .chord(Chord(mods: [cmd], key: 6))
    s.actions[.swipeUp] = .chord(Chord(mods: [cmd], key: 8))
    s.actions[.swipeDown] = .chord(Chord(mods: [cmd], key: 9))
    check(s.repeatingSwipes == [.left, .right], "delete and undo repeat, copy and paste do not, got \(s.repeatingSwipes)")
    // The user can turn repeat on or off for any swipe, and that choice survives storing.
    s.repeatChoice[.swipeDown] = true
    s.repeatChoice[.swipeLeft] = false
    check(s.repeatingSwipes == [.down, .right], "the user's choice wins over the default")
    check(GestureSettings(stored: s.stored, fallbackHold: nil).repeatingSwipes == [.down, .right], "repeat choice survives storing")
    // A swipe that does nothing never repeats.
    s.actions[.swipeDown] = Action.none
    check(!s.repeats(.swipeDown), "a swipe set to nothing does not repeat")
    // Taps and holds never repeat.
    check(!s.repeats(.tap2) && !s.repeats(.hold), "only swipes repeat")
}

// MARK: Glyphs

do {
    let cmd = mod(named: "leftcommand")!, shift = mod(named: "leftshift")!, opt = mod(named: "leftoption")!
    check(chordGlyph(Chord(mods: [], key: 36)) == "↩", "Return shows ↩")
    check(chordGlyph(Chord(mods: [], key: 49)) == "␣", "Space shows ␣")
    check(chordGlyph(Chord(mods: [], key: 51)) == "⌫", "Delete shows ⌫")
    check(chordGlyph(Chord(mods: [opt], key: 51)) == "⌫", "Option-Delete shows ⌫")
    check(chordGlyph(Chord(mods: [cmd], key: 6)) == "↶", "Undo shows ↶")
    check(chordGlyph(Chord(mods: [cmd, shift], key: 6)) == "↷", "Redo shows ↷")
    check(chordGlyph(Chord(mods: [mod(named: "rightcommand")!], key: 8)) == "📋", "right ⌘C is still copy")
    check(chordGlyph(Chord(mods: [cmd], key: 9)) == "📥", "Paste has a glyph")
    check(chordGlyph(Chord(mods: [], key: 79)) == "F18", "other keys show their name")
    check(chordGlyph(Chord(mods: [shift], key: 36)) == Chord(mods: [shift], key: 36).display, "⇧Return is not plain Return")
}

// MARK: Gesture settings

do {
    let s0 = GestureSettings(stored: nil, fallbackHold: Chord(legacy: "f18"))
    check(s0.holdChord == Chord(legacy: "f18"), "0.2 settings: the old key becomes the hold")
    check(s0.chord(for: .tap1) == Chord(legacy: "f18"), "0.2 settings: a single tap does the same as before")
    check(s0.instant, "0.2 settings: still instant, nothing changes for existing users")
    check(GestureSettings(stored: nil, fallbackHold: nil).holdChord == Chord(legacy: "rightoption"), "fresh install holds right Option")

    var s = s0
    s.actions[.tap2] = .chord(Chord(mods: [], key: 36))
    check(!s.instant && s.maxTaps == 2 && !s.swipes, "a double tap turns off instant mode")
    check(s.chord(for: .tap1) == Chord(legacy: "f18"), "a single tap still does the hold's keys")
    s.actions[.tap3] = .chord(Chord(mods: [], key: 49))
    check(s.maxTaps == 3, "a triple tap is waited for")
    s.actions[.swipeLeft] = .chord(Chord(mods: [mod(named: "leftcommand")!], key: 6))
    check(s.swipes, "a swipe action turns swipes on")
    check(GestureSettings(stored: s.stored, fallbackHold: nil) == s, "gesture settings survive being stored")

    var t = s0
    t.actions[.tap1] = Action.none
    check(t.maxTaps == 0 && !t.instant, "turning a single tap off: taps do nothing, and the hold waits")
    t.actions[.tap1] = .chord(Chord(mods: [], key: 36))
    check(t.maxTaps == 1 && !t.instant, "a single tap of other keys tells tap from hold")
    t.actions[.tap1] = .sameAsHold
    t.actions[.tap3] = .chord(Chord(mods: [], key: 49))
    check(t.maxTaps == 3, "a triple tap with no double still waits for three")

    check(Action(stored: "none") == Action.none && Action(stored: "hold") == .sameAsHold, "actions read back")
    check(Action(stored: 42) == nil, "a malformed action is rejected")
    check(Chord(stored: ["mods": ["leftcommand"], "key": "9"]) == Chord(mods: [mod(named: "leftcommand")!], key: 9), "a hand-written key code string reads")
}

// MARK: Menu order

/// The menu as plain lines: "---" for a separator, "# title" for a section header, otherwise the title.
func lines(_ menu: NSMenu) -> [String] {
    menu.items.map { $0.isSeparatorItem ? "---" : $0.isSectionHeader ? "# \($0.title)" : $0.title }
}

do {
    _ = NSApplication.shared
    let app = AppDelegate()
    app.button = ButtonView(frame: NSRect(x: 0, y: 0, width: 64, height: 64))
    app.settings = GestureSettings(stored: nil, fallbackHold: Chord(legacy: "rightoption"))
    app.settings.actions[.tap2] = .chord(Chord(mods: [], key: 36))
    let menu = NSMenu()

    app.buildMenu(menu, .init(visible: true, moving: false, permitted: true, version: "9.9"))
    let l = lines(menu)
    check(l.first == "隐藏悬浮球", "show/hide comes first, got \(l.first ?? "nothing")")
    check(l.count > 1 && l[1] == "移动悬浮球", "move comes second")
    let pos = { (prefix: String) in l.firstIndex { $0.hasPrefix(prefix) } ?? -1 }
    check(pos("# 点按") < pos("按住：") && pos("按住：") < pos("单击：") && pos("单击：") < pos("双击：") && pos("双击：") < pos("三击："),
          "taps in order under 点按")
    check(pos("三击：") < pos("# 滑动") && pos("# 滑动") < pos("上滑：") && pos("上滑：") < pos("下滑：")
          && pos("下滑：") < pos("左滑：") && pos("左滑：") < pos("右滑："), "swipes in order under 滑动")
    check(pos("右滑：") < pos("# 选项") && pos("# 选项") < pos("按下立即按键") && pos("按下立即按键") < pos("按钮图标："),
          "options come after the gestures")
    check(pos("按钮图标：") < pos("退出 FloatKey") && l.last == "版本 9.9", "quit and the version come last")
    check(!l.contains { $0.contains("未授权") }, "no permission warning when permitted")
    check(l.filter { $0 == "---" }.count == 3, "three separators: button / gestures / options / quit")
    check(zip(l, l.dropFirst()).allSatisfy { !($0 == "---" && $1 == "---") }, "no doubled separators")

    // Without the permission, the warning is the very first item.
    app.buildMenu(menu, .init(visible: true, moving: false, permitted: false, version: nil))
    let w = lines(menu)
    check(w.first?.contains("未授权") == true && w.count > 2 && w[1] == "---" && w[2] == "隐藏悬浮球", "permission warning first, then the button")
    check(w.last == "退出 FloatKey", "without a version, quit is last")

    // The labels follow the state.
    app.buildMenu(menu, .init(visible: false, moving: true, permitted: true, version: nil))
    let h = lines(menu)
    check(h.first == "显示悬浮球" && h[1] == "完成移动", "hidden: 显示悬浮球; moving: 完成移动")
    check(menu.items[1].state == .on, "move shows a check while moving")

    // With only a hold and a plain tap (instant), the press-at-once option is not shown.
    app.settings = GestureSettings(stored: nil, fallbackHold: Chord(legacy: "rightoption"))
    app.buildMenu(menu, .init(visible: true, moving: false, permitted: true, version: nil))
    check(!lines(menu).contains { $0.hasPrefix("按下立即按键") }, "press at once hidden when there is nothing to tell apart")
    check(lines(menu).contains { $0.hasPrefix("按钮图标：") }, "the icon option is always there")
}

print(failures == 0 ? "all tests passed" : "\(failures) test(s) failed")
exit(failures == 0 ? 0 : 1)
