import Foundation

struct GeoPoint: Hashable {
    let lat: Double
    let lng: Double

    init(_ lat: Double, _ lng: Double) {
        self.lat = lat
        self.lng = lng
    }

    init(lat: Double, lng: Double) {
        self.lat = lat
        self.lng = lng
    }

    private static let earthKm = 6371.0

    static func distMeters(_ a: GeoPoint, _ b: GeoPoint) -> Double {
        let dLat = (b.lat - a.lat) * .pi / 180
        let dLng = (b.lng - a.lng) * .pi / 180
        let s = sin(dLat / 2) * sin(dLat / 2)
            + cos(a.lat * .pi / 180) * cos(b.lat * .pi / 180)
            * sin(dLng / 2) * sin(dLng / 2)
        return 2 * earthKm * 1000.0 * atan2(sqrt(s), sqrt(1 - s))
    }

    static func bearing(_ a: GeoPoint, _ b: GeoPoint) -> Double {
        let lat1 = a.lat * .pi / 180
        let lat2 = b.lat * .pi / 180
        let dLng = (b.lng - a.lng) * .pi / 180
        let y = sin(dLng) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLng)
        return (atan2(y, x) * 180 / .pi + 360.0).truncatingRemainder(dividingBy: 360.0)
    }
}
