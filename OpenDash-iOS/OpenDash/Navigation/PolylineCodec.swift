import Foundation

/// Google/OSRM encoded-polyline codec. Byte-for-byte compatible with the Android
/// implementation so ride tracks sync between the two builds unchanged.
enum PolylineCodec {

    static func decode(_ encoded: String, precision: Int = 5) -> [GeoPoint] {
        let factor = pow(10.0, Double(precision))
        var points: [GeoPoint] = []
        let chars = Array(encoded.utf8)
        var index = 0
        var lat = 0
        var lng = 0
        let len = chars.count

        while index < len {
            var shift = 0
            var result = 0
            var byte: Int
            repeat {
                byte = Int(chars[index]) - 63
                index += 1
                result |= (byte & 0x1f) << shift
                shift += 5
            } while byte >= 0x20 && index < len
            lat += (result & 1) != 0 ? ~(result >> 1) : (result >> 1)
            if index >= len { break }

            shift = 0
            result = 0
            repeat {
                byte = Int(chars[index]) - 63
                index += 1
                result |= (byte & 0x1f) << shift
                shift += 5
            } while byte >= 0x20 && index < len
            lng += (result & 1) != 0 ? ~(result >> 1) : (result >> 1)

            points.append(GeoPoint(Double(lat) / factor, Double(lng) / factor))
        }
        return points
    }

    static func encode(_ points: [GeoPoint], precision: Int = 5) -> String {
        let factor = pow(10.0, Double(precision))
        var output = ""
        var lastLat: Int64 = 0
        var lastLng: Int64 = 0
        for point in points {
            let lat = Int64((point.lat * factor).rounded())
            let lng = Int64((point.lng * factor).rounded())
            encodeDelta(lat - lastLat, into: &output)
            encodeDelta(lng - lastLng, into: &output)
            lastLat = lat
            lastLng = lng
        }
        return output
    }

    private static func encodeDelta(_ delta: Int64, into output: inout String) {
        var value = delta < 0 ? ~(delta << 1) : (delta << 1)
        while value >= 0x20 {
            let chunk = UInt8((0x20 | Int(value & 0x1f)) + 63)
            output.append(Character(UnicodeScalar(chunk)))
            value >>= 5
        }
        output.append(Character(UnicodeScalar(UInt8(Int(value) + 63))))
    }
}
