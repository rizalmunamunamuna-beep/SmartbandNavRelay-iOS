import MapKit
import SwiftUI

struct RouteMapView: UIViewRepresentable {
    let route: MKRoute?
    let destination: MKMapItem?
    let isFollowingUser: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.delegate = context.coordinator
        mapView.showsUserLocation = true
        mapView.showsCompass = true
        mapView.showsScale = true
        mapView.pointOfInterestFilter = .includingAll
        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        let coordinator = context.coordinator

        let targetFollow: MKUserTrackingMode = isFollowingUser ? .follow : .none
        if mapView.userTrackingMode != targetFollow {
            mapView.setUserTrackingMode(targetFollow, animated: true)
        }

        let newRouteID = route.map { ObjectIdentifier($0) }
        if coordinator.lastRouteID != newRouteID {
            coordinator.lastRouteID = newRouteID
            mapView.removeOverlays(mapView.overlays)
            if let route = route {
                mapView.addOverlay(route.polyline)
                if !isFollowingUser {
                    let padding = UIEdgeInsets(top: 56, left: 40, bottom: 56, right: 40)
                    mapView.setVisibleMapRect(route.polyline.boundingMapRect, edgePadding: padding, animated: true)
                }
            }
        }

        let newDestCoord = destination?.placemark.coordinate
        let coordChanged = coordinator.lastDestinationCoord?.latitude != newDestCoord?.latitude
            || coordinator.lastDestinationCoord?.longitude != newDestCoord?.longitude
        if coordChanged {
            coordinator.lastDestinationCoord = newDestCoord
            mapView.removeAnnotations(mapView.annotations)
            if let destination = destination {
                let annotation = MKPointAnnotation()
                annotation.coordinate = destination.placemark.coordinate
                annotation.title = destination.name ?? "Tujuan"
                mapView.addAnnotation(annotation)
                if route == nil {
                    let region = MKCoordinateRegion(
                        center: destination.placemark.coordinate,
                        latitudinalMeters: 1_500,
                        longitudinalMeters: 1_500
                    )
                    mapView.setRegion(region, animated: true)
                }
            }
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var lastRouteID: ObjectIdentifier?
        var lastDestinationCoord: CLLocationCoordinate2D?

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let polyline = overlay as? MKPolyline {
                let renderer = MKPolylineRenderer(polyline: polyline)
                renderer.strokeColor = UIColor.systemBlue
                renderer.lineWidth = 6
                renderer.lineCap = .round
                renderer.lineJoin = .round
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }
    }
}
