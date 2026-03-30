// KeystrokeInjector.swift — Touchy
//
// Injects keystrokes and text into a target terminal process via CGEvent.
// Stateless except for the serial queue that sequences text injection.

import Foundation
import AppKit
import os
import TouchyCore

private let logger = Logger(subsystem: "com.touchy", category: "keystroke")

/// Injects keyboard events (keystrokes and unicode characters) into a terminal
/// process via CGEvent, targeted by PID.
final class KeystrokeInjector {

    /// Serial queue to ensure text characters are sent in order.
    let sendTextQueue = DispatchQueue(label: "com.touchy.sendText", qos: .userInitiated)

    /// Sends a single keystroke (key down + key up) to the terminal resolved
    /// via the provided `terminalResolver` and `claudePid`.
    func sendKeystroke(
        keyCode: CGKeyCode,
        flags: CGEventFlags,
        terminalResolver: TerminalResolver,
        claudePid: Int32
    ) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            return
        }
        keyDown.flags = flags
        keyUp.flags = flags

        guard let terminalApp = terminalResolver.resolve(fromPid: claudePid) else {
            logger.warning("No terminal app found — keystroke discarded for safety")
            return
        }
        let pid = terminalApp.processIdentifier
        keyDown.postToPid(pid)
        keyUp.postToPid(pid)
    }

    /// Sends a string of text character-by-character to the terminal, then
    /// presses Enter. Runs on the serial `sendTextQueue` to preserve ordering.
    func sendText(
        _ text: String,
        terminalResolver: TerminalResolver,
        claudePid: Int32
    ) {
        sendTextQueue.async { [self] in
            guard let terminal = terminalResolver.resolve(fromPid: claudePid) else {
                logger.warning("No terminal app found — sendText aborted for safety")
                return
            }
            let terminalPid = terminal.processIdentifier
            let source = CGEventSource(stateID: .hidSystemState)
            for char in text {
                self.sendCharacter(char, source: source, targetPid: terminalPid)
                usleep(TouchyConfig.sendTextCharacterDelay)
            }
            // Press Enter after the text
            self.sendKeystroke(
                keyCode: 36,
                flags: [],
                terminalResolver: terminalResolver,
                claudePid: claudePid
            )
        }
    }

    /// Sends a single unicode character as a keyboard event to the specified PID.
    func sendCharacter(_ char: Character, source: CGEventSource?, targetPid: pid_t) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true) else { return }
        let utf16 = Array(String(char).utf16)
        event.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)

        event.postToPid(targetPid)
        if let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) {
            up.postToPid(targetPid)
        }
    }
}
