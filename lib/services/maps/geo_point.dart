/// Un punto en el mapa. Tipo propio de la app para que ninguna pantalla
/// dependa del paquete de mapas que se use (hoy `flutter_map`, mañana
/// quizá `google_maps_flutter`).
class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  /// Centro por defecto cuando aún no hay ubicación: Bogotá.
  static const fallback = GeoPoint(4.7110, -74.0721);

  bool get isValid =>
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;

  @override
  bool operator ==(Object other) =>
      other is GeoPoint &&
      other.latitude == latitude &&
      other.longitude == longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);
}
