import Combine
import Foundation
import UIKit

@MainActor
final class RelayEngine: ObservableObject {
    static let shared = RelayEngine()

    @Published var settings: RelaySettings {
        didSet {
            prefsManager.saveSettings(settings)
            updateIdleTimer()
        }
    }
    @Published var uiState = RelayUiState()
    @Published var notificationGranted: Bool = false

    let forwarder = NotificationForwarder()
    private let prefsManager = PrefsManager()
    private let voiceAnnouncer = VoiceAnnouncer()

    private var lastTurnKey: String?
    private var lastApproachAlertTurnKey: String?
    private var lastPostedSignature: String?

    init() {
        self.settings = prefsManager.loadSettings()
        forwarder.configureCategories()
        Task {
            await refreshNotificationPermission()
        }
    }

    func refreshNotificationPermission() async {
        notificationGranted = await forwarder.canPostNotifications()
    }

    func requestNotificationPermission() async -> Bool {
        let granted = await forwarder.requestAuthorization()
        notificationGranted = granted
        uiState.lastEventMessage = granted
            ? "Izin notifikasi aktif — siap kirim ke smartband"
            : "Izin notifikasi ditolak — aktifkan di Pengaturan iOS"
        return granted
    }

    func sendTestNotification() async -> Bool {
        let ok = await forwarder.postTestNotification(settings: settings)
        notificationGranted = await forwarder.canPostNotifications()
        uiState.lastEventMessage = ok
            ? "Notifikasi tes terkirim ke jam"
            : "Aktifkan izin notifikasi dulu"
        return ok
    }

    func sendSimulationTurn() async -> Bool {
        let sample = NavInstruction(
            sourceID: NavigationParser.sourceSimulation,
            sourceName: "Simulasi",
            direction: .left,
            distanceText: "200 m",
            distanceMeters: 200,
            instructionText: "Belok kiri ke Jl. Jend. Sudirman",
            etaText: "8 mnt"
        )
        return await relay(instruction: sample, forceAlert: true)
    }

    @discardableResult
    func relayRawText(
        sourceID: String = NavigationParser.sourceShortcuts,
        sourceName: String? = nil,
        title: String?,
        text: String?,
        eta: String? = nil,
        forceAlert: Bool = false
    ) async -> Bool {
        guard settings.enabled else {
            uiState.lastEventMessage = "Penerusan sedang dimatikan"
            return false
        }
        guard let parsed = NavigationParser.parse(
            sourceID: sourceID,
            sourceName: sourceName,
            title: title,
            text: text,
            subText: eta
        ) else {
            uiState.lastEventMessage = "Teks tidak dikenali sebagai instruksi navigasi"
            return false
        }
        return await relay(instruction: parsed, forceAlert: forceAlert)
    }

    @discardableResult
    func relay(instruction: NavInstruction, forceAlert: Bool = false) async -> Bool {
        guard settings.enabled else { return false }

        let dedupeSignature = "\(instruction.turnKey)|\(instruction.distanceText)|\(instruction.etaText ?? "")"
        if !forceAlert && dedupeSignature == lastPostedSignature {
            return false
        }
        lastPostedSignature = dedupeSignature

        let isNewTurn = instruction.turnKey != lastTurnKey
        let shouldVibrateApproach: Bool
        if settings.vibrateOnApproachingTurn,
           let meters = instruction.distanceMeters,
           meters <= settings.vibrateThresholdMeters,
           lastApproachAlertTurnKey != instruction.turnKey {
            shouldVibrateApproach = true
        } else {
            shouldVibrateApproach = false
        }

        let shouldAlert = forceAlert || isNewTurn || shouldVibrateApproach
        if isNewTurn {
            lastTurnKey = instruction.turnKey
        }
        if shouldVibrateApproach {
            lastApproachAlertTurnKey = instruction.turnKey
        }

        let posted = await forwarder.postNavigation(
            instruction: instruction,
            settings: settings,
            shouldAlert: shouldAlert
        )
        notificationGranted = await forwarder.canPostNotifications()

        if posted && shouldAlert && settings.speakTurnVoice {
            voiceAnnouncer.speak(instruction: instruction)
        }

        uiState.lastInstruction = instruction
        uiState.isNavigating = uiState.isNavigating || instruction.sourceID == NavigationParser.sourceMapKit
        if posted {
            uiState.totalRelayedCount += 1
            let alertTag = shouldAlert ? " (getar)" : " (senyap)"
            uiState.lastEventMessage = "Diteruskan dari \(instruction.sourceName)\(alertTag)"
        } else {
            uiState.lastEventMessage = "Gagal kirim: aktifkan izin notifikasi"
        }
        return posted
    }

    func updateRouteMetrics(
        destinationName: String?,
        remainingDistanceText: String?,
        remainingEtaText: String?,
        isNavigating: Bool,
        isSimulating: Bool
    ) {
        uiState.activeDestinationName = destinationName
        uiState.remainingDistanceText = remainingDistanceText
        uiState.remainingEtaText = remainingEtaText
        uiState.isNavigating = isNavigating
        uiState.isSimulatingRoute = isSimulating
        updateIdleTimer()
    }

    func resetSession(message: String = "Navigasi selesai") {
        lastTurnKey = nil
        lastApproachAlertTurnKey = nil
        lastPostedSignature = nil
        voiceAnnouncer.stop()
        forwarder.clearNavigation()
        uiState.isNavigating = false
        uiState.isSimulatingRoute = false
        uiState.activeDestinationName = nil
        uiState.remainingDistanceText = nil
        uiState.remainingEtaText = nil
        uiState.lastEventMessage = message
        updateIdleTimer()
    }

    func resetSettings() {
        prefsManager.resetToDefaults()
        settings = RelaySettings()
        uiState.lastEventMessage = "Pengaturan dikembalikan ke bawaan"
    }

    func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "navrelay" else { return }
        guard settings.allowShortcutsRelay else {
            uiState.lastEventMessage = "Relay dari Shortcuts/URL sedang dinonaktifkan"
            return
        }

        let host = url.host?.lowercased() ?? ""
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let queryItems = components?.queryItems ?? []
        func value(_ name: String) -> String? {
            queryItems.first { $0.name.lowercased() == name.lowercased() }?.value
        }

        Task {
            switch host {
            case "test":
                _ = await sendTestNotification()
            case "clear", "stop":
                resetSession(message: "Notifikasi navigasi dibersihkan")
            case "relay", "":
                let title = value("title")
                let text = value("text") ?? value("instruction")
                let eta = value("eta")
                let source = value("source") ?? "Apple Shortcuts"
                _ = await relayRawText(
                    sourceID: NavigationParser.sourceShortcuts,
                    sourceName: source,
                    title: title,
                    text: text,
                    eta: eta
                )
            default:
                uiState.lastEventMessage = "URL navrelay://\(host) tidak dikenali"
            }
        }
    }

    private func updateIdleTimer() {
        let shouldStayAwake = uiState.isNavigating && settings.keepScreenAwakeWhileNavigating
        UIApplication.shared.isIdleTimerDisabled = shouldStayAwake
    }
}
