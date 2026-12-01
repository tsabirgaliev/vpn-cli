// touchid-gate: shows a Touch ID prompt with the given reason.
// Exit 0 = approved, 1 = denied/failed, 64 = usage.
//
// Build:  swiftc -O touchid-gate.swift -o touchid-gate
// Sign:   codesign -f -s - -o runtime touchid-gate
//
// Policy: Touch ID only when it is available (the "Enter Password" button is hidden).
// When Touch ID is unavailable (lid closed, keyboard without Touch ID, no enrolled finger,
// or locked out after failed scans), falls back to the macOS password dialog.

import Foundation
import LocalAuthentication

func fail(_ msg: String) -> Never {
    FileHandle.standardError.write("touchid-gate: \(msg)\n".data(using: .utf8)!)
    exit(1)
}

let reason = CommandLine.arguments.dropFirst().joined(separator: " ")
guard !reason.isEmpty else {
    FileHandle.standardError.write("usage: touchid-gate <reason>\n".data(using: .utf8)!)
    exit(64)
}

let ctx = LAContext()
var policy = LAPolicy.deviceOwnerAuthenticationWithBiometrics
var method = "Touch ID"

var err: NSError?
if ctx.canEvaluatePolicy(policy, error: &err) {
    // Hide "Enter Password", so a present Touch ID can't be skipped in favour of the password.
    ctx.localizedFallbackTitle = ""
} else {
    // canEvaluatePolicy never asks the user, so any error here means Touch ID can't be used
    // right now, not that someone said no. With the lid closed macOS reports systemCancel (-4)
    // rather than biometryNotAvailable, so don't filter on specific codes.
    policy = .deviceOwnerAuthentication
    method = "password"
    var err2: NSError?
    guard ctx.canEvaluatePolicy(policy, error: &err2) else {
        fail("Touch ID: \(err?.localizedDescription ?? "unavailable"); password: \(err2?.localizedDescription ?? "unavailable")")
    }
}

let sem = DispatchSemaphore(value: 0)
var ok = false
var evalErr: Error?
ctx.evaluatePolicy(policy, localizedReason: reason) { success, e in
    ok = success
    evalErr = e
    sem.signal()
}
sem.wait()
if !ok { fail("\(method): \(evalErr?.localizedDescription ?? "denied")") }
exit(0)
