import Combine
import CoreLocation
import Foundation
import MapKit
import UIKit

enum NavTransportMode: String, CaseIterable, Identifiable {
    case driving
    case walking
    case transit

    var id: String { rawValue }

    var labelID: String {
        switch self {
        case .driving: return "Kendaraan"
        case .walking: return "Jalan Kaki"
        case .transit: return "Transportasi"
        }
    }

    var sfSymbol: String {
        switch self {
        case .driving: return "car.fill"
        case .walking: return "figure.walk"
        case .transit: return "tram.fill"
        }
    }

    var mkTransportType: MKDirectionsTransportType {
        switch self {
        case .driving: return .automobile
        case .walking: return .walking
        case .transit: return .transit
        }
    }
}

struct RouteStepItem: Identifiable, Equatable {
    let id: Int
    let instructions: String
    let distanceMeters: Int
    let direction: TurnDirection
}

@MainActor
final class MapNavigationManager: NSObject, ObservableObject {
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var userLocation: CLLocation?
    @Published var searchResults: [MKMapItem] = []
    @Published var selectedDestination: MKMapItem?
    @Published var activeRoute: MKRoute?
    @Published var stepItems: [RouteStepItem] = []
    @Published var currentStepIndex: Int = 0
    @Published var isSearching: Bool = false
    @Published var isCalculatingRoute: Bool = false
    @Published var isNavigating: Bool = false
    @Published var isSimulating: Bool = false
    @Published var statusMessage: String = "Cari tujuan untuk mulai navigasi langsung ke smartband"
    @Published var transportMode: NavTransportMode = .driving

    private let locationManager = CLLocationManager()
    private let relayEngine: RelayEngine
    private var simulationTask: Task<Void, Never>?
    private var activeSteps: [MKRoute.Step] = []

    init(relayEngine: RelayEngine) {
        self.relayEngine = relayEngine
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        locationManager.distanceFilter = 5
        locationManager.activityType = .automotiveNavigation
        locationManager.pausesLocationUpdatesAutomatically = false
        authorizationStatus = locationManager.authorizationStatus
    }

    var hasLocationPermission: Bool {
        authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways
    }

    func requestLocationPermission() {
        locationManager.requestWhenInUseAuthorization()
    }

    func requestAlwaysLocationPermission() {
        locationManager.requestAlwaysAuthorization()
    }

    func searchDestination(query: String) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchResults = []
            return
        }

        isSearching = true
        defer { isSearching = false }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed
        if let location = userLocation {
            request.region = MKCoordinateRegion(
                center: location.coordinate,
                latitudinalMeters: 25_000,
                longitudinalMeters: 25_000
            )
        }

        do {
            let search = MKLocalSearch(request: request)
            let response = try await search.start()
            searchResults = Array(response.mapItems.prefix(8))
            statusMessage = searchResults.isEmpty
                ? "Lokasi tidak ditemukan"
                : "Ditemukan \(searchResults.count) lokasi"
        } catch {
            searchResults = []
            statusMessage = "Gagal mencari lokasi: \(error.localizedDescription)"
        }
    }

    func selectDestination(_ item: MKMapItem) async {
        selectedDestination = item
        searchResults = []
        await calculateRoute(to: item)
    }

    func calculateRoute(to destination: MKMapItem) async {
        isCalculatingRoute = true
        defer { isCalculatingRoute = false }

        let request = MKDirections.Request()
        if let userLocation = userLocation {
            request.source = MKMapItem(placemark: MKPlacemark(coordinate: userLocation.coordinate))
        } else {
            request.source = MKMapItem.forCurrentLocation()
        }
        request.destination = destination
        request.transportType = transportMode.mkTransportType
        request.requestsAlternateRoutes = false

        do {
            let response = try await MKDirections(request: request).calculate()
            guard let route = response.routes.first else {
                statusMessage = "Rute tidak tersedia"
                return
            }
            activeRoute = route
            let filteredSteps = route.steps.filter {
                !$0.instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            activeSteps = filteredSteps
            stepItems = filteredSteps.enumerated().map { idx, step in
                RouteStepItem(
                    id: idx,
                    instructions: step.instructions,
                    distanceMeters: Int(step.distance),
                    direction: NavigationParser.detectDirection(in: step.instructions)
                )
            }
            let dist = NavigationParser.formatDistance(meters: Int(route.distance))
            let eta = NavigationParser.formatEta(seconds: route.expectedTravelTime)
            statusMessage = "Rute siap: \(dist) · \(eta)"
        } catch {
            statusMessage = "Gagal menghitung rute (pastikan izin lokasi aktif)"
        }
    }

    func startLiveNavigation() {
        guard let route = activeRoute, !activeSteps.isEmpty else {
            statusMessage = "Pilih tujuan dan hitung rute dulu"
            return
        }
        stopNavigation(clearRelay: false)

        if !hasLocationPermission {
            requestLocationPermission()
        }

        locationManager.allowsBackgroundLocationUpdates = (authorizationStatus == .authorizedAlways)
        locationManager.startUpdatingLocation()

        isNavigating = true
        isSimulating = false
        currentStepIndex = 0
        statusMessage = "Navigasi aktif menuju \(selectedDestination?.name ?? "Tujuan")"

        let totalDist = NavigationParser.formatDistance(meters: Int(route.distance))
        let totalEta = NavigationParser.formatEta(seconds: route.expectedTravelTime)
        relayEngine.updateRouteMetrics(
            destinationName: selectedDestination?.name ?? "Tujuan",
            remainingDistanceText: totalDist,
            remainingEtaText: totalEta,
            isNavigating: true,
            isSimulating: false
        )

        Task {
            await pushStep(index: 0, distanceMeters: Int(activeSteps[0].distance), forceAlert: true)
        }
    }

    func startRouteSimulation() {
        stopNavigation(clearRelay: false)
        isNavigating = true
        isSimulating = true
        statusMessage = "Simulasi rute berjalan — pantau notifikasi di smartband"

        let demoSteps: [(String, Int, String)] = [
            ("Lurus terus di Jl. MH Thamrin", 350, "9 mnt"),
            ("Agak kanan menuju Bundaran HI", 120, "8 mnt"),
            ("Di bundaran, ambil jalan keluar ke Jl. Jend. Sudirman", 90, "7 mnt"),
            ("Belok kiri ke Jl. Jend. Sudirman", 240, "5 mnt"),
            ("Belok kiri ke Jl. Jend. Sudirman", 80, "4 mnt"),
            ("Belok kanan ke Jl. HR Rasuna Said", 160, "2 mnt"),
            ("Tiba di tujuan Anda", 0, "0 mnt")
        ]

        relayEngine.updateRouteMetrics(
            destinationName: "Simulasi Jakarta",
            remainingDistanceText: "1,0 km",
            remainingEtaText: "9 mnt",
            isNavigating: true,
            isSimulating: true
        )

        simulationTask = Task {
            for (idx, step) in demoSteps.enumerated() {
                if Task.isCancelled { break }
                let instruction = NavigationParser.fromRouteStep(
                    instructionText: step.0,
                    distanceMeters: step.1,
                    etaText: step.2,
                    sourceID: NavigationParser.sourceSimulation,
                    sourceName: "Simulasi Rute"
                )
                relayEngine.updateRouteMetrics(
                    destinationName: "Simulasi Jakarta",
                    remainingDistanceText: NavigationParser.formatDistance(meters: step.1),
                    remainingEtaText: step.2,
                    isNavigating: true,
                    isSimulating: true
                )
                _ = await relayEngine.relay(instruction: instruction, forceAlert: idx == 0)
                if idx < demoSteps.count - 1 {
                    try? await Task.sleep(nanoseconds: 3_500_000_000)
                }
            }
            if !Task.isCancelled {
                isNavigating = false
                isSimulating = false
                statusMessage = "Simulasi rute selesai"
                relayEngine.updateRouteMetrics(
                    destinationName: nil,
                    remainingDistanceText: nil,
                    remainingEtaText: nil,
                    isNavigating: false,
                    isSimulating: false
                )
            }
        }
    }

    func stopNavigation(clearRelay: Bool = true) {
        simulationTask?.cancel()
        simulationTask = nil
        locationManager.stopUpdatingLocation()
        locationManager.allowsBackgroundLocationUpdates = false
        isNavigating = false
        isSimulating = false
        statusMessage = "Navigasi dihentikan"
        if clearRelay {
            relayEngine.resetSession(message: "Navigasi dihentikan")
        }
    }

    func openInGoogleMaps() {
        guard let coord = selectedDestination?.placemark.coordinate else { return }
        let urlString = "comgooglemaps://?daddr=\(coord.latitude),\(coord.longitude)&directionsmode=driving"
        let fallback = "https://www.google.com/maps/dir/?api=1&destination=\(coord.latitude),\(coord.longitude)"
        if let url = URL(string: urlString), UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else if let webURL = URL(string: fallback) {
            UIApplication.shared.open(webURL)
        }
    }

    func openInWaze() {
        guard let coord = selectedDestination?.placemark.coordinate else { return }
        let urlString = "waze://?ll=\(coord.latitude),\(coord.longitude)&navigate=yes"
        let fallback = "https://waze.com/ul?ll=\(coord.latitude),\(coord.longitude)&navigate=yes"
        if let url = URL(string: urlString), UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else if let webURL = URL(string: fallback) {
            UIApplication.shared.open(webURL)
        }
    }

    private func handleLocationUpdate(_ location: CLLocation) {
        guard isNavigating, !isSimulating, !activeSteps.isEmpty else { return }

        let targetIdx = min(currentStepIndex, activeSteps.count - 1)
        let step = activeSteps[targetIdx]
        let stepEndCoordinate = lastCoordinate(of: step.polyline)
        let stepEndLocation = CLLocation(latitude: stepEndCoordinate.latitude, longitude: stepEndCoordinate.longitude)
        let distanceToStepEnd = location.distance(from: stepEndLocation)

        // Advance to next step when within 30 meters of current maneuver
        if distanceToStepEnd <= 30 && targetIdx < activeSteps.count - 1 {
            currentStepIndex = targetIdx + 1
        }

        let updatedIdx = min(currentStepIndex, activeSteps.count - 1)
        let updatedStep = activeSteps[updatedIdx]
        let updatedEnd = lastCoordinate(of: updatedStep.polyline)
        let distToManeuver = Int(location.distance(from: CLLocation(latitude: updatedEnd.latitude, longitude: updatedEnd.longitude)))

        var remainingMeters = max(0, distToManeuver)
        if updatedIdx + 1 < activeSteps.count {
            for i in (updatedIdx + 1)..<activeSteps.count {
                remainingMeters += Int(activeSteps[i].distance)
            }
        }

        let estimatedSpeedMps: Double = {
            if location.speed > 2 { return location.speed }
            switch transportMode {
            case .driving: return 10.0
            case .walking: return 1.3
            case .transit: return 8.0
            }
        }()
        let etaSeconds = Double(remainingMeters) / estimatedSpeedMps
        let etaText = NavigationParser.formatEta(seconds: etaSeconds)

        relayEngine.updateRouteMetrics(
            destinationName: selectedDestination?.name ?? "Tujuan",
            remainingDistanceText: NavigationParser.formatDistance(meters: remainingMeters),
            remainingEtaText: etaText,
            isNavigating: true,
            isSimulating: false
        )

        Task {
            await pushStep(index: updatedIdx, distanceMeters: distToManeuver, etaText: etaText, forceAlert: false)
        }
    }

    private func pushStep(
        index: Int,
        distanceMeters: Int,
        etaText: String? = nil,
        forceAlert: Bool
    ) async {
        guard index >= 0 && index < activeSteps.count else { return }
        let step = activeSteps[index]
        let resolvedEta = etaText ?? activeRoute.map { NavigationParser.formatEta(seconds: $0.expectedTravelTime) }
        let instruction = NavigationParser.fromRouteStep(
            instructionText: step.instructions,
            distanceMeters: distanceMeters,
            etaText: resolvedEta
        )
        _ = await relayEngine.relay(instruction: instruction, forceAlert: forceAlert)
    }

    private func lastCoordinate(of polyline: MKPolyline) -> CLLocationCoordinate2D {
        let count = polyline.pointCount
        guard count > 0 else { return CLLocationCoordinate2D() }
        return polyline.points()[count - 1].coordinate
    }
}

extension MapNavigationManager: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if self.hasLocationPermission {
                manager.startUpdatingLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor in
            self.userLocation = latest
            self.handleLocationUpdate(latest)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.statusMessage = "GPS belum tersedia: \(error.localizedDescription)"
        }
    }
}
