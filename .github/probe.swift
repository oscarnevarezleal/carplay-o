import MapKit
let r = MKDirections.Request()
r.source = MKMapItem(placemark: MKPlacemark(coordinate: .init(latitude: 37.3349, longitude: -122.0090)))
r.destination = MKMapItem(placemark: MKPlacemark(coordinate: .init(latitude: 37.3230, longitude: -122.0322)))
r.transportType = .automobile
let res = try await MKDirections(request: r).calculate()
for s in res.routes[0].steps {
  var c = [CLLocationCoordinate2D](repeating: .init(), count: s.polyline.pointCount)
  s.polyline.getCoordinates(&c, range: NSRange(location: 0, length: c.count))
  print(Int(s.distance), s.instructions, "|", c.count, c.first!.latitude, c.first!.longitude, "->", c.last!.latitude, c.last!.longitude)
}
