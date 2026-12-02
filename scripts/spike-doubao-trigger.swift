#!/usr/bin/env swift
import Cocoa
import CoreGraphics

/// Standalone spike script to verify whether DoubaoIme responds to synthetic CGEvent
/// modifier chords (`Right Command + Right Option`).
///
/// Usage:
///   1. Focus any text input (e.g., Notes or Spotlight) with Doubao Input Method active.
///   2. Run: `swift scripts/spike-doubao-trigger.swift`
///   3. Within 2 seconds, focus the target text box. The script will hold Right⌘+Right⌥ for 2.5s.
///   4. Observe whether Doubao's voice recording indicator appears.

let rightCommandKeyCode: CGKeyCode = 54
let rightOptionKeyCode: CGKeyCode = 61
let holdSeconds: UInt32 = 3

print("Checking Accessibility permission...")
if !AXIsProcessTrusted() {
    print("WARNING: Terminal does not have Accessibility permission yet.")
    print("Grant it in: System Settings -> Privacy & Security -> Accessibility")
}

print("Switch to a text box using Doubao Input Method. Triggering in 2 seconds...")
sleep(2)

guard let source = CGEventSource(stateID: .hidSystemState) else {
    fputs("Failed to create CGEventSource\n", stderr)
    exit(1)
}

func postModifier(_ keyCode: CGKeyCode, flags: CGEventFlags) {
    guard let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
        return
    }
    event.type = .flagsChanged
    event.flags = flags
    event.post(tap: .cghidEventTap)
}

print("Pressing Right Command + Right Option...")
postModifier(rightCommandKeyCode, flags: [.maskCommand])
usleep(20_000)
postModifier(rightOptionKeyCode, flags: [.maskCommand, .maskAlternate])

print("Holding for \(holdSeconds)s — speak now if Doubao's voice UI appeared...")
sleep(holdSeconds)

print("Releasing Right Option + Right Command...")
postModifier(rightOptionKeyCode, flags: [.maskCommand])
usleep(20_000)
postModifier(rightCommandKeyCode, flags: [])

print("Done. Did Doubao start and stop voice input?")
