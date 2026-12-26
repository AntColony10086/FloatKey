// FloatKey's entry point. The logic is in FloatKey.swift, so the tests can build it with their own main.
import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
