import Foundation
import UIKit
import UserNotifications

final class NotificationForwarder {
    static let navNotificationID = "nav_relay_active_turn"
    static let testNotificationID = "nav_relay_test_notification"
    static let categoryID = "NAV_RELAY_CATEGORY"

    private let center = UNUserNotificationCenter.current()

    func configureCategories() {
        let clearAction = UNNotificationAction(
            identifier: "CLEAR_NAV_ACTION",
            title: "Hapus",
            options: [.destructive]
        )
        let category = UNNotificationCategory(
            identifier: Self.categoryID,
            actions: [clearAction],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        center.setNotificationCategories([category])
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        let settings = await center.notificationSettings()
        return settings.authorizationStatus
    }

    func canPostNotifications() async -> Bool {
        let status = await authorizationStatus()
        switch status {
        case .authorized, .provisional, .ephemeral:
            return true
        default:
            return false
        }
    }

    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func postNavigation(
        instruction: NavInstruction,
        settings: RelaySettings,
        shouldAlert: Bool
    ) async -> Bool {
        let permitted = await canPostNotifications()
        guard permitted else { return false }

        let content = UNMutableNotificationContent()
        let prefix = settings.useEmojiArrow ? "\(instruction.direction.symbol) " : ""
        let distanceSuffix = instruction.distanceText.isEmpty ? "" : " \(instruction.distanceText)"
        content.title = "\(prefix)\(instruction.direction.labelID)\(distanceSuffix)"
            .trimmingCharacters(in: .whitespaces)

        let bodyText: String
        if settings.useShortBandText {
            let shortened = String(instruction.instructionText.prefix(42))
            bodyText = shortened
        } else {
            bodyText = instruction.instructionText
        }

        var bodyParts: [String] = [bodyText]
        if settings.showEta, let eta = instruction.etaText, !eta.isEmpty {
            bodyParts.append("ETA \(eta)")
        }
        content.body = bodyParts.joined(separator: " · ")
        content.categoryIdentifier = Self.categoryID
        content.threadIdentifier = "smartband-nav-relay"

        if shouldAlert {
            content.sound = .default
            content.interruptionLevel = settings.useTimeSensitiveNotifications ? .timeSensitive : .active
            await triggerLocalHaptic()
        } else {
            content.sound = nil
            content.interruptionLevel = .passive
        }

        let request = UNNotificationRequest(
            identifier: Self.navNotificationID,
            content: content,
            trigger: nil
        )

        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    func postTestNotification(settings: RelaySettings) async -> Bool {
        let permitted = await canPostNotifications()
        guard permitted else { return false }

        let content = UNMutableNotificationContent()
        let prefix = settings.useEmojiArrow ? "\(TurnDirection.right.symbol) " : ""
        content.title = "\(prefix)Belok kanan 80 m"
        content.body = settings.showEta
            ? "Belok kanan ke Jl. HR Rasuna Said · ETA 12 mnt"
            : "Belok kanan ke Jl. HR Rasuna Said"
        content.sound = .default
        content.categoryIdentifier = Self.categoryID
        content.interruptionLevel = settings.useTimeSensitiveNotifications ? .timeSensitive : .active

        await triggerLocalHaptic()

        let request = UNNotificationRequest(
            identifier: Self.testNotificationID,
            content: content,
            trigger: nil
        )

        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    func clearNavigation() {
        center.removeDeliveredNotifications(withIdentifiers: [Self.navNotificationID])
        center.removePendingNotificationRequests(withIdentifiers: [Self.navNotificationID])
    }

    func openSystemNotificationSettings() {
        Task { @MainActor in
            if let url = URL(string: UIApplication.openSettingsURLString) {
                await UIApplication.shared.open(url)
            }
        }
    }

    @MainActor
    private func triggerLocalHaptic() {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.warning)
    }
}
