import SwiftUI
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // Show banners and trigger sound/haptic even while app is open so smartband receives updates immediately.
        return [.banner, .list, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        if response.actionIdentifier == "CLEAR_NAV_ACTION" {
            await MainActor.run {
                RelayEngine.shared.resetSession(message: "Dibersihkan dari notifikasi")
            }
        }
    }
}

@main
struct SmartbandNavRelayApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var relayEngine = RelayEngine.shared

    var body: some Scene {
        WindowGroup {
            MainView(relayEngine: relayEngine)
                .onOpenURL { url in
                    relayEngine.handleIncomingURL(url)
                }
        }
    }
}
