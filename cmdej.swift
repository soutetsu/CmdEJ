// cmdej.swift (CmdEJ)
// Background agent: a lone tap of Left Command sends Eisu, a lone tap of Right Command sends Kana.
// Input is only observed (listenOnly). Nothing typed is recorded or sent anywhere.
// Logs contain only Command down/up, switch results and cancel reasons, never other keys.
//
// To view logs: log stream --predicate 'subsystem == "local.cmdej"' --level debug --style compact

import Foundation
import CoreGraphics
import os

// ===== Settings =====
// Do not switch if Command was held longer than this (seconds)
let longPressThreshold: TimeInterval = 0.5

// ===== Constants =====
let kLeftCommand: Int64 = 55
let kRightCommand: Int64 = 54
let kEisu: CGKeyCode = 102
let kKana: CGKeyCode = 104

// Device-dependent flags that tell left and right Command apart (IOKit NX_DEVICELCMDKEYMASK / NX_DEVICERCMDKEYMASK)
let deviceLeftCmdMask: UInt64 = 0x0000_0008
let deviceRightCmdMask: UInt64 = 0x0000_0010

// Modifiers other than Command (no switch if any of these is held at the same time)
let otherModifiers: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskSecondaryFn]

let logger = Logger(subsystem: "local.cmdej", category: "main")

// ===== State =====
var eventTap: CFMachPort?
var pendingKey: Int64? = nil      // Command key that may become a lone tap (55 or 54)
var pressedAt: TimeInterval = 0   // Time that Command key went down

func now() -> TimeInterval { ProcessInfo.processInfo.systemUptime }

func keyName(_ code: Int64) -> String { code == kLeftCommand ? "Left Command" : "Right Command" }

func send(_ code: CGKeyCode) {
    let source = CGEventSource(stateID: .hidSystemState)
    for keyDown in [true, false] {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: keyDown) else { continue }
        e.flags = []   // Send without modifiers
        e.post(tap: .cghidEventTap)
    }
}

func cancel(_ reason: String) {
    if let key = pendingKey {
        logger.debug("Cancelled: \(keyName(key), privacy: .public) with \(reason, privacy: .public)")
    }
    pendingKey = nil
}

func handleFlagsChanged(_ event: CGEvent) {
    let code = event.getIntegerValueField(.keyboardEventKeycode)
    guard code == kLeftCommand || code == kRightCommand else {
        cancel("another modifier")
        return
    }

    let name = keyName(code)
    let raw = event.flags.rawValue
    let isLeft = (code == kLeftCommand)
    let sideMask = isLeft ? deviceLeftCmdMask : deviceRightCmdMask
    let otherSideMask = isLeft ? deviceRightCmdMask : deviceLeftCmdMask

    // Decide down or up per side (fall back to the Command flag on devices without side bits)
    let isDown: Bool
    if raw & (deviceLeftCmdMask | deviceRightCmdMask) != 0 {
        isDown = (raw & sideMask) != 0
    } else {
        isDown = event.flags.contains(.maskCommand)
    }

    if isDown {
        let otherCmdDown = (raw & otherSideMask) != 0
        if otherCmdDown || !event.flags.intersection(otherModifiers).isEmpty {
            cancel("another modifier")
            logger.debug("\(name, privacy: .public) down with another modifier, ignored")
        } else {
            pendingKey = code
            pressedAt = now()
            logger.debug("\(name, privacy: .public) down")
        }
    } else {
        if pendingKey == code {
            let held = now() - pressedAt
            if held <= longPressThreshold {
                send(isLeft ? kEisu : kKana)
                logger.info("\(name, privacy: .public) tapped, sent \(isLeft ? "Eisu" : "Kana", privacy: .public), held \(held, format: .fixed(precision: 2), privacy: .public) s")
            } else {
                logger.debug("\(name, privacy: .public) up, long press, no switch, held \(held, format: .fixed(precision: 2), privacy: .public) s")
            }
        } else {
            logger.debug("\(name, privacy: .public) up")
        }
        pendingKey = nil
    }
}

let callback: CGEventTapCallBack = { _, type, event, _ in
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        // Re-enable the tap if macOS disabled it
        if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: true) }
        logger.notice("Event tap was disabled by the system, re-enabled")
        pendingKey = nil
    case .flagsChanged:
        handleFlagsChanged(event)
    case .keyDown:
        cancel("key press")      // Do not record which key
    case .scrollWheel:
        cancel("scroll")
    default:
        cancel("click")
    }
    return Unmanaged.passUnretained(event)
}

// ===== Startup =====

// If permissions are missing, register in System Settings and request them
if !CGPreflightListenEventAccess() { _ = CGRequestListenEventAccess() }   // Input Monitoring
if !CGPreflightPostEventAccess() { _ = CGRequestPostEventAccess() }       // Accessibility

let types: [CGEventType] = [
    .flagsChanged, .keyDown,
    .leftMouseDown, .rightMouseDown, .otherMouseDown,
    .scrollWheel,
]
let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }

guard let tap = CGEvent.tapCreate(
    tap: .cgSessionEventTap,
    place: .headInsertEventTap,
    options: .listenOnly,
    eventsOfInterest: mask,
    callback: callback,
    userInfo: nil
) else {
    let message = "Cannot create event tap. Check Input Monitoring and Accessibility permissions."
    logger.error("\(message, privacy: .public)")
    FileHandle.standardError.write("CmdEJ: \(message)\n".data(using: .utf8)!)
    exit(1)
}
eventTap = tap

let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
CGEvent.tapEnable(tap: tap, enable: true)
logger.notice("Started, long press threshold \(longPressThreshold, format: .fixed(precision: 2), privacy: .public) s")
CFRunLoopRun()
