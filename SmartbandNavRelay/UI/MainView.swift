import MapKit
import SwiftUI

struct MainView: View {
    @ObservedObject var relayEngine: RelayEngine
    @StateObject private var mapManager: MapNavigationManager
    @Environment(\.scenePhase) private var scenePhase

    init(relayEngine: RelayEngine) {
        self.relayEngine = relayEngine
        _mapManager = StateObject(wrappedValue: MapNavigationManager(relayEngine: relayEngine))
    }

    var body: some View {
        TabView {
            RelayDashboardView(relayEngine: relayEngine, mapManager: mapManager)
                .tabItem {
                    Label("Relay", systemImage: "bell.badge")
                }

            NavigationTabView(relayEngine: relayEngine, mapManager: mapManager)
                .tabItem {
                    Label("Navigasi", systemImage: "location.north.fill")
                }

            SettingsTabView(relayEngine: relayEngine, mapManager: mapManager)
                .tabItem {
                    Label("Pengaturan", systemImage: "slider.horizontal.3")
                }
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active {
                Task {
                    await relayEngine.refreshNotificationPermission()
                }
            }
        }
    }
}

// MARK: - Tab 1: Status & Relay Dashboard

private struct RelayDashboardView: View {
    @ObservedObject var relayEngine: RelayEngine
    @ObservedObject var mapManager: MapNavigationManager

    @State private var manualTitle = "80 m"
    @State private var manualText = "Belok kanan ke Jl. Jend. Sudirman"
    @State private var manualEta = "10 mnt"
    @State private var feedbackBanner: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    permissionStatusCard
                    previewCard
                    quickActionsRow
                    platformInfoCard
                    manualParserCard
                    smartbandTipsCard
                }
                .padding(16)
            }
            .navigationTitle("NavRelay")
            .background(Color(.systemGroupedBackground))
        }
    }

    private var permissionStatusCard: some View {
        let ready = relayEngine.notificationGranted && mapManager.hasLocationPermission
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: ready ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .font(.title3)
                    .foregroundColor(ready ? .green : .orange)
                Text(ready ? "Siap Meneruskan Navigasi" : "Izin Belum Lengkap")
                    .font(.headline)
                Spacer()
                Text("100% Gratis")
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.green.opacity(0.18))
                    .foregroundColor(.green)
                    .clipShape(Capsule())
            }

            Text(relayEngine.uiState.lastEventMessage)
                .font(.subheadline)
                .foregroundColor(.secondary)

            HStack(spacing: 10) {
                if !relayEngine.notificationGranted {
                    Button("Izinkan Notifikasi") {
                        Task {
                            let granted = await relayEngine.requestNotificationPermission()
                            if !granted {
                                relayEngine.forwarder.openSystemNotificationSettings()
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }

                if !mapManager.hasLocationPermission {
                    Button("Izinkan Lokasi") {
                        mapManager.requestLocationPermission()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if relayEngine.notificationGranted && mapManager.hasLocationPermission {
                    Button("Pengaturan iOS") {
                        relayEngine.forwarder.openSystemNotificationSettings()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            if let banner = feedbackBanner {
                Text(banner)
                    .font(.caption)
                    .foregroundColor(.blue)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Pratinjau Terakhir")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.secondary)
                Spacer()
                if relayEngine.uiState.totalRelayedCount > 0 {
                    Text("\(relayEngine.uiState.totalRelayedCount) terkirim")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            if let preview = relayEngine.uiState.lastInstruction {
                HStack(spacing: 12) {
                    Image(systemName: preview.direction.sfSymbol)
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(.accentColor)
                        .frame(width: 48, height: 48)
                        .background(Color.accentColor.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        let arrow = relayEngine.settings.useEmojiArrow ? "\(preview.direction.symbol) " : ""
                        let dist = preview.distanceText.isEmpty ? "" : " \(preview.distanceText)"
                        Text("\(arrow)\(preview.direction.labelID)\(dist)")
                            .font(.title3.bold())
                        Text(preview.instructionText)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .lineLimit(2)
                        HStack(spacing: 8) {
                            Text(preview.sourceName)
                            if let eta = preview.etaText, !eta.isEmpty, relayEngine.settings.showEta {
                                Text("· ETA \(eta)")
                            }
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)
                    }
                }
            } else {
                Text("Belum ada instruksi navigasi yang diteruskan.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var quickActionsRow: some View {
        HStack(spacing: 10) {
            Button {
                Task {
                    let ok = await relayEngine.sendTestNotification()
                    showBanner(ok ? "Notifikasi tes terkirim" : "Aktifkan izin notifikasi dulu")
                }
            } label: {
                Label("Tes Notifikasi", systemImage: "applewatch.radiowaves.left.and.right")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)

            Button {
                Task {
                    let ok = await relayEngine.sendSimulationTurn()
                    showBanner(ok ? "Simulasi belok terkirim" : "Aktifkan izin notifikasi dulu")
                }
            } label: {
                Label("Simulasi Belok", systemImage: "arrow.turn.up.left")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
        }
    }

    private var platformInfoCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Catatan Platform iOS", systemImage: "info.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.blue)
            Text("Di iOS, Apple tidak mengizinkan aplikasi pihak ketiga membaca notifikasi dari Google Maps atau Waze secara otomatis. Sebagai gantinya, gunakan tab **Navigasi** (MapKit bawaan dengan GPS background) atau **Apple Shortcuts / URL Scheme** (`navrelay://relay`) — seluruh fitur terbuka gratis tanpa pembatasan premium.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.blue.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var manualParserCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Uji Parser & Relay Manual")
                .font(.subheadline.weight(.semibold))

            TextField("Judul / jarak (contoh: 120 m)", text: $manualTitle)
                .textFieldStyle(.roundedBorder)

            TextField("Instruksi (contoh: Belok kanan ke Jl. Sudirman)", text: $manualText)
                .textFieldStyle(.roundedBorder)

            HStack {
                TextField("ETA (contoh: 10 mnt)", text: $manualEta)
                    .textFieldStyle(.roundedBorder)

                Button("Kirim") {
                    Task {
                        let ok = await relayEngine.relayRawText(
                            sourceID: NavigationParser.sourceShortcuts,
                            sourceName: "Relay Manual",
                            title: manualTitle,
                            text: manualText,
                            eta: manualEta,
                            forceAlert: true
                        )
                        showBanner(ok ? "Teks diparse & dikirim ke jam" : "Pastikan izin aktif & format benar")
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var smartbandTipsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tips Smartband")
                .font(.subheadline.weight(.semibold))
            Text("Di aplikasi jam Anda (Huawei Health, Mi Fitness, Zepp, Galaxy Wearable, atau Apple Watch), nyalakan notifikasi untuk **NavRelay**. Jika memakai navigasi bawaan NavRelay, matikan notifikasi Maps/Waze agar tidak masuk ganda.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func showBanner(_ text: String) {
        feedbackBanner = text
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if feedbackBanner == text {
                feedbackBanner = nil
            }
        }
    }
}

// MARK: - Tab 2: Built-in MapKit Navigation

private struct NavigationTabView: View {
    @ObservedObject var relayEngine: RelayEngine
    @ObservedObject var mapManager: MapNavigationManager

    @State private var searchQuery = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    HStack {
                        TextField("Cari tujuan (mis. Monas, Sudirman...)", text: $searchQuery)
                            .textFieldStyle(.roundedBorder)
                            .submitLabel(.search)
                            .onSubmit {
                                Task { await mapManager.searchDestination(query: searchQuery) }
                            }

                        Button {
                            Task { await mapManager.searchDestination(query: searchQuery) }
                        } label: {
                            Image(systemName: "magnifyingglass")
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(mapManager.isSearching)
                    }

                    Picker("Mode", selection: $mapManager.transportMode) {
                        ForEach(NavTransportMode.allCases) { mode in
                            Label(mode.labelID, systemImage: mode.sfSymbol).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: mapManager.transportMode) { _ in
                        if let dest = mapManager.selectedDestination {
                            Task { await mapManager.calculateRoute(to: dest) }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(.systemBackground))

                if !mapManager.searchResults.isEmpty {
                    List(mapManager.searchResults, id: \.self) { item in
                        Button {
                            searchQuery = item.name ?? searchQuery
                            Task { await mapManager.selectDestination(item) }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name ?? "Lokasi")
                                    .font(.body.weight(.medium))
                                    .foregroundColor(.primary)
                                if let title = item.placemark.title {
                                    Text(title)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .frame(maxHeight: 220)
                }

                RouteMapView(
                    route: mapManager.activeRoute,
                    destination: mapManager.selectedDestination,
                    isFollowingUser: mapManager.isNavigating && !mapManager.isSimulating
                )
                .frame(minHeight: 240)

                VStack(alignment: .leading, spacing: 10) {
                    Text(mapManager.statusMessage)
                        .font(.caption)
                        .foregroundColor(.secondary)

                    if let remaining = relayEngine.uiState.remainingDistanceText,
                       let eta = relayEngine.uiState.remainingEtaText,
                       mapManager.isNavigating {
                        HStack {
                            Label(remaining, systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                            Spacer()
                            Label("ETA \(eta)", systemImage: "clock")
                        }
                        .font(.subheadline.weight(.semibold))
                    }

                    HStack(spacing: 8) {
                        if mapManager.isNavigating {
                            Button(role: .destructive) {
                                mapManager.stopNavigation()
                            } label: {
                                Label("Hentikan Navigasi", systemImage: "stop.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                        } else {
                            Button {
                                mapManager.startLiveNavigation()
                            } label: {
                                Label("Mulai Navigasi", systemImage: "play.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(mapManager.activeRoute == nil)

                            Button {
                                mapManager.startRouteSimulation()
                            } label: {
                                Label("Simulasi Rute", systemImage: "sparkles")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }
                    }

                    if mapManager.selectedDestination != nil {
                        HStack(spacing: 8) {
                            Button("Buka Google Maps") {
                                mapManager.openInGoogleMaps()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button("Buka Waze") {
                                mapManager.openInWaze()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }

                    if !mapManager.stepItems.isEmpty {
                        Divider()
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 8) {
                                ForEach(mapManager.stepItems) { step in
                                    HStack(spacing: 10) {
                                        Image(systemName: step.direction.sfSymbol)
                                            .foregroundColor(step.id == mapManager.currentStepIndex && mapManager.isNavigating ? .accentColor : .secondary)
                                            .frame(width: 24)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(step.instructions)
                                                .font(.caption.weight(step.id == mapManager.currentStepIndex && mapManager.isNavigating ? .bold : .regular))
                                            Text(NavigationParser.formatDistance(meters: step.distanceMeters))
                                                .font(.caption2)
                                                .foregroundColor(.secondary)
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxHeight: 140)
                    }
                }
                .padding(14)
                .background(Color(.secondarySystemGroupedBackground))
            }
            .navigationTitle("Navigasi")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Tab 3: Settings (All Free, Zero Paywalls)

private struct SettingsTabView: View {
    @ObservedObject var relayEngine: RelayEngine
    @ObservedObject var mapManager: MapNavigationManager

    private let thresholdOptions = [50, 100, 150, 200, 300]

    var body: some View {
        NavigationStack {
            Form {
                Section("Penerusan Notifikasi") {
                    Toggle("Aktifkan penerusan", isOn: $relayEngine.settings.enabled)
                    Toggle("Getar ulang mendekati belokan", isOn: $relayEngine.settings.vibrateOnApproachingTurn)

                    if relayEngine.settings.vibrateOnApproachingTurn {
                        Picker("Jarak peringatan belokan", selection: $relayEngine.settings.vibrateThresholdMeters) {
                            ForEach(thresholdOptions, id: \.self) { meters in
                                Text("\(meters) m").tag(meters)
                            }
                        }
                    }

                    Toggle("Tampilkan ETA", isOn: $relayEngine.settings.showEta)
                    Toggle("Gunakan ikon panah emoji", isOn: $relayEngine.settings.useEmojiArrow)
                    Toggle("Mode teks ringkas smartband", isOn: $relayEngine.settings.useShortBandText)
                    Toggle("Prioritas Time-Sensitive*", isOn: $relayEngine.settings.useTimeSensitiveNotifications)
                }

                Section("Navigasi & Suara") {
                    Toggle("Suara panduan belokan (id-ID)", isOn: $relayEngine.settings.speakTurnVoice)
                    Toggle("Biarkan layar menyala saat navigasi", isOn: $relayEngine.settings.keepScreenAwakeWhileNavigating)

                    if mapManager.authorizationStatus != .authorizedAlways {
                        Button("Izinkan Lokasi Selalu (Background GPS)") {
                            mapManager.requestAlwaysLocationPermission()
                        }
                    } else {
                        Label("Lokasi background aktif", systemImage: "checkmark.circle.fill")
                            .foregroundColor(.green)
                    }
                }

                Section("Integrasi Apple Shortcuts / URL") {
                    Toggle("Terima relay dari navrelay://", isOn: $relayEngine.settings.allowShortcutsRelay)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Contoh URL Scheme:")
                            .font(.caption.weight(.semibold))
                        Text("navrelay://relay?title=80m&text=Belok%20kanan&eta=5%20mnt")
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                            .textSelection(.enabled)
                        Text("navrelay://test  ·  navrelay://clear")
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                            .textSelection(.enabled)
                    }
                }

                Section("Tentang") {
                    HStack {
                        Text("Versi")
                        Spacer()
                        Text("1.0.0 (Bebas Premium)")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("Status Fitur")
                        Spacer()
                        Text("Semua Terbuka Gratis")
                            .foregroundColor(.green)
                    }
                    Button("Reset Pengaturan ke Bawaan", role: .destructive) {
                        relayEngine.resetSettings()
                    }
                }

                Section {
                    Text("*Mode Time-Sensitive membutuhkan capability 'Time Sensitive Notifications' aktif di Xcode (Signing & Capabilities) bila ingin menembus mode Fokus/DND.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle("Pengaturan")
        }
    }
}
