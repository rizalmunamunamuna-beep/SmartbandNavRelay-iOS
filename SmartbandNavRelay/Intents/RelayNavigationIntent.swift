import AppIntents
import Foundation

struct RelayNavigationIntent: AppIntent {
    static var title: LocalizedStringResource = "Teruskan Navigasi ke Smartband"
    static var description = IntentDescription("Parse teks instruksi navigasi lalu kirim sebagai notifikasi ringkas ke smartband melalui NavRelay.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Judul / Jarak", default: "")
    var titleText: String

    @Parameter(title: "Instruksi Belokan")
    var instructionText: String

    @Parameter(title: "ETA (opsional)", default: "")
    var etaText: String

    @Parameter(title: "Nama Sumber", default: "Apple Shortcuts")
    var sourceName: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let ok = await RelayEngine.shared.relayRawText(
            sourceID: NavigationParser.sourceShortcuts,
            sourceName: sourceName,
            title: titleText.isEmpty ? nil : titleText,
            text: instructionText,
            eta: etaText.isEmpty ? nil : etaText,
            forceAlert: true
        )
        if ok {
            return .result(dialog: "Instruksi navigasi berhasil dikirim ke smartband.")
        }
        return .result(dialog: "Gagal mengirim. Pastikan izin notifikasi NavRelay aktif dan teks berisi instruksi navigasi.")
    }
}

struct ClearNavigationIntent: AppIntent {
    static var title: LocalizedStringResource = "Bersihkan Notifikasi Navigasi"
    static var description = IntentDescription("Menghapus notifikasi navigasi aktif dari NavRelay.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        RelayEngine.shared.resetSession(message: "Dibersihkan via Shortcuts")
        return .result(dialog: "Notifikasi navigasi dibersihkan.")
    }
}

struct NavRelayShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ClearNavigationIntent(),
            phrases: [
                "Bersihkan navigasi di \(.applicationName)",
                "Hentikan relay di \(.applicationName)"
            ],
            shortTitle: "Bersihkan Navigasi",
            systemImageName: "xmark.circle"
        )
    }
}
