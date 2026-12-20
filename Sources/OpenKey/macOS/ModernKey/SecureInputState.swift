//
//  SecureInputState.swift
//  ViKey
//
//  Observation only: macOS may report the front app instead of the process that enabled Secure Input.
//  Keep the first observation separate from the changing PID so switching apps never rewrites it.
//

import Foundation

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
