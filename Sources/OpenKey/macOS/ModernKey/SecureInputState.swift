//
//  SecureInputState.swift
//  ViKey
//
//  macOS may report the front app instead of the process that enabled Secure Input.
//  Keep the first observation separate from the changing PID so switching apps never rewrites it.
//

import Foundation

/// Base switches on the system flag, never on the reported owner PID, which can follow focus.
/// Uses monotonic time so a wall clock adjustment cannot trigger or delay a switch.
@objc(VKAutomaticInputSwitch) final class AutomaticInputSwitch: NSObject {
    private var observed: Bool?
    private var handled = false
    private var manualOverride: Bool?
    private var eligibleAt: TimeInterval = 0
    private var failures = 0

    @objc(shouldSwitchForSecureInput:usingIMK:at:)
    func shouldSwitch(secure: Bool, usingIMK: Bool, at now: TimeInterval) -> Bool {
        if observed != secure {
            observed = secure
            handled = false
            //Enter quickly, but keep IMK through short gaps between consecutive Terminal commands.
            eligibleAt = now + (secure ? 0.2 : 2)
            failures = 0
        }
        guard !handled, now >= eligibleAt, manualOverride != secure else { return false }
        manualOverride = nil
        if secure == usingIMK {
            handled = true
            return false
        }
        //A locked session or a password field may still be in front. Don't probe it on every tick.
        eligibleAt = now + 1
        return true
    }

    /// An explicit shortcut or menu choice wins until the next stable transition.
    @objc(didSelectForSecureInput:manually:)
    func didSelect(secure: Bool, manually: Bool) {
        observed = secure
        handled = true
        manualOverride = manually ? secure : nil
        failures = 0
    }

    /// An app can force ABC even after macOS confirmed IMK. Recheck once focus has settled in the new app.
    @objc func frontApplicationChanged() {
        if observed == true && manualOverride == nil { observed = nil }
    }

    @objc(selectionFailedAt:)
    func selectionFailed(at now: TimeInterval) {
        failures += 1
        //TIS can briefly reject a source during a focus change. Stop after two retries.
        if failures >= 3 { handled = true }
        eligibleAt = now + Double(failures)
    }
}

@objc(VKSecureInputState) final class SecureInputState: NSObject {
    @objc private(set) var isEnabled = false
    @objc private(set) var reportedPID: Int32 = 0
    private var reportedName: String?
    @objc private(set) var detectedAt: Date?
    private var initialAppPID: Int32 = 0
    private var initialAppName: String?

    @objc(observeEnabled:reportedPID:reportedName:frontPID:frontName:at:)
    func observe(enabled: Bool, reportedPID: Int32, reportedName: String?,
                 frontPID: Int32, frontName: String?, at date: Date) {
        if enabled && !isEnabled {
            detectedAt = date
            initialAppPID = max(0, frontPID)
            initialAppName = frontName
        } else if !enabled {
            detectedAt = nil
            initialAppPID = 0
            initialAppName = nil
        }
        isEnabled = enabled
        self.reportedPID = enabled ? max(0, reportedPID) : 0
        self.reportedName = enabled ? reportedName : nil
    }

    @objc var reportedAppDescription: String {
        guard isEnabled else { return "" }
        guard reportedPID > 0 else { return "Chưa xác định" }
        return Self.appDescription(pid: reportedPID, name: reportedName) + " — chưa xác minh"
    }

    @objc var initialAppDescription: String {
        guard isEnabled else { return "" }
        return Self.appDescription(pid: initialAppPID, name: initialAppName)
    }

    @objc var detectionTimeDescription: String {
        guard let detectedAt else { return "" }
        return DateFormatter.localizedString(from: detectedAt, dateStyle: .medium, timeStyle: .medium)
    }

    @objc var detailsDescription: String {
        guard isEnabled else { return "" }
        return "macOS báo: \(reportedAppDescription)\n"
            + "ViKey phát hiện lúc: \(detectionTimeDescription)\n"
            + "Ứng dụng khi phát hiện: \(initialAppDescription)"
    }

    private static func appDescription(pid: Int32, name: String?) -> String {
        guard pid > 0 else { return "Chưa xác định" }
        let name = name.flatMap { $0.isEmpty ? nil : $0 }
        return name.map { "\($0) (PID \(pid))" } ?? "Chưa xác định ứng dụng (PID \(pid))"
    }
}
