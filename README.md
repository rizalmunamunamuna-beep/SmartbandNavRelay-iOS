# SmartbandNavRelay (iOS / SwiftUI — 100% Gratis)

Porting native iOS (Swift 5.9 + SwiftUI, iOS 16+) dari proyek Android **SmartbandNavRelay**, dengan seluruh fitur terbuka penuh tanpa paywall, iklan, atau pembatasan premium.

> **Status Pembatasan Premium:**  
> Pada kode Android asli (`SmartbandNavRelay-Android.zip`) **tidak ditemukan** sistem billing, langganan, ataupun pembatasan premium. Versi iOS ini juga dibangun 100% gratis dengan semua pengaturan terbuka (ambang getar 50–300 m, suara panduan bahasa Indonesia, mode teks ringkas smartband, simulasi rute, dan integrasi Apple Shortcuts).

## Perbedaan Penting Android vs iOS

Di Android, aplikasi membaca notifikasi dari **Google Maps** & **Waze** melalui `NotificationListenerService`. Di iOS, kebijakan sandbox Apple **tidak mengizinkan** aplikasi pihak ketiga membaca notifikasi milik aplikasi lain.

Oleh karena itu, versi iOS ini menyediakan 3 cara kerja yang sepenuhnya sah dan native:
1. **Navigasi MapKit Bawaan (Tab `Navigasi`)**: Cari tujuan, hitung rute gratis dengan Apple MapKit (tanpa API key), pantau GPS secara live (mendukung background bila izin Lokasi disetel ke *Always*), lalu kirim setiap instruksi belokan ringkas ke smartband via notifikasi lokal.
2. **Simulasi Rute & Tes Cepat**: Uji getaran dan tampilan teks di layar jam lewat **Tes Notifikasi**, **Simulasi Belok**, dan **Simulasi Rute** tanpa harus keluar rumah.
3. **Apple Shortcuts & URL Scheme (`navrelay://`)**: Otomatisasi atau kirim teks navigasi langsung ke parser `NavigationParser.swift` menggunakan aksi Shortcut `Teruskan Navigasi ke Smartband` atau URL:
   - `navrelay://relay?title=80%20m&text=Belok%20kanan%20ke%20Jl.%20Sudirman&eta=5%20mnt`
   - `navrelay://test`
   - `navrelay://clear`

## Struktur Proyek

```
SmartbandNavRelay-iOS/
├── SmartbandNavRelay.xcodeproj/     # Proyek Xcode siap buka (iOS 16+)
├── project.yml                      # Konfigurasi alternatif XcodeGen
├── .github/workflows/build-ios.yml  # Build .ipa unsigned otomatis di macOS runner
└── SmartbandNavRelay/
    ├── SmartbandNavRelayApp.swift   # Entry point @main, delegate notifikasi foreground, onOpenURL
    ├── Info.plist                   # Izin lokasi background, URL scheme navrelay://, Google Maps/Waze
    ├── Models/NavModels.swift       # TurnDirection, NavInstruction, RelaySettings, RelayUiState
    ├── Core/
    │   ├── PrefsManager.swift       # Penyimpanan UserDefaults
    │   ├── NavigationParser.swift   # Regex parser ID/EN + formatter jarak & ETA
    │   ├── NotificationForwarder.swift # Pengirim UNUserNotificationCenter + haptik
    │   ├── VoiceAnnouncer.swift     # Suara panduan belokan offline (id-ID)
    │   └── RelayEngine.swift        # Deduplikasi, ambang getar, handler URL scheme
    ├── Navigation/
    │   └── MapNavigationManager.swift # CoreLocation + MKDirections + Simulasi Rute
    ├── Intents/
    │   └── RelayNavigationIntent.swift # AppIntents untuk Apple Shortcuts
    ├── UI/
    │   ├── MainView.swift           # Tab Relay, Navigasi, Pengaturan
    │   └── RouteMapView.swift       # Wrapper MKMapView kompatibel iOS 16+
    └── Resources/Assets.xcassets/   # AppIcon (1024x1024 RGB) & AccentColor
```

## Cara Build & Install

### Opsi 1: Melalui Xcode di macOS
1. Ekstrak ZIP ini lalu buka `SmartbandNavRelay.xcodeproj` di Xcode 15 atau 16.
2. Pilih target **SmartbandNavRelay** → tab **Signing & Capabilities** → pilih **Team** Apple ID Anda. (Ganti `Bundle Identifier` jika `com.example.navrelay` sudah terpakai.)
3. Sambungkan iPhone, lalu tekan **Run (⌘R)**.

*(Opsional jika Anda menggunakan XcodeGen: jalankan `xcodegen generate` dari root folder.)*

### Opsi 2: Build File `.ipa` Unsigned Tanpa Mac (GitHub Actions)
1. Upload isi folder ini ke repositori GitHub Anda.
2. Buka tab **Actions** → pilih workflow **Build iOS IPA (Unsigned)** → klik **Run workflow**.
3. Setelah selesai, unduh artifact **`SmartbandNavRelay-unsigned-ipa`** (`SmartbandNavRelay-unsigned.ipa`) lalu sideload menggunakan AltStore / Sideloadly / TrollStore (sesuaikan signing Apple ID Anda).

## Pengaturan di iPhone & Smartband
1. Buka **NavRelay** → tekan **Izinkan Notifikasi** dan **Izinkan Lokasi**.
2. Untuk navigasi saat layar terkunci, buka tab **Pengaturan** → ketuk **Izinkan Lokasi Selalu (Background GPS)**.
3. Di aplikasi pendamping smartband Anda (**Huawei Health**, **Mi Fitness**, **Zepp**, **Galaxy Wearable**, atau **Apple Watch**):
   - **Nyalakan** notifikasi untuk **NavRelay**.
   - Jika menggunakan navigasi bawaan NavRelay, **matikan** notifikasi Apple Maps / Google Maps / Waze agar tidak masuk ganda.
4. Tekan **Tes Notifikasi** di tab **Relay** untuk memastikan getaran dan panah teks muncul di layar smartband.

## Catatan Tentang Mode Time-Sensitive
Secara default opsi **Prioritas Time-Sensitive** dimatikan agar build menggunakan Apple ID gratis / unsigned CI langsung berhasil tanpa konfigurasi entitlement tambahan. Jika Anda ingin notifikasi menembus mode Fokus/DND, aktifkan capability **Time Sensitive Notifications** di Xcode (*Signing & Capabilities*) lalu nyalakan toggle-nya di tab **Pengaturan**.
