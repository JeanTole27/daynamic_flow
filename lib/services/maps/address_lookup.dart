import 'geo_point.dart';

/// Un resultado de búsqueda de dirección.
class AddressMatch {
  const AddressMatch({required this.point, required this.label});

  final GeoPoint point;

  /// Texto legible ("Calle 1 #2-3, Bogotá").
  final String label;
}

/// Convierte direcciones en coordenadas y al revés.
///
/// Hoy: [NativeAddressLookup] (geocodificador del teléfono, gratis y sin
/// clave). Para usar Google Places, implementar esta interfaz y cambiarla en
/// `maps_config.dart`.
abstract class AddressLookup {
  /// Lista vacía si no hay resultados o el servicio falla.
  Future<List<AddressMatch>> search(String query, {String? languageCode});

  /// null si no se encuentra o el servicio falla.
  Future<String?> addressAt(GeoPoint point, {String? languageCode});
}
