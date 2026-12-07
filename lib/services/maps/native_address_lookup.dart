import 'package:flutter/widgets.dart';
import 'package:geocoding/geocoding.dart';

import 'address_lookup.dart';
import 'geo_point.dart';

/// Geocodificador del sistema: Google en Android y Apple en iOS. No usa
/// clave ni facturación. Algunos Android sin servicios de Google no lo
/// tienen; entonces devuelve vacío y el gerente usa el mapa o el GPS.
class NativeAddressLookup implements AddressLookup {
  NativeAddressLookup();

  final _geocoding = Geocoding();

  static Locale _locale(String? code) =>
      code == 'en' ? const Locale('en', 'US') : const Locale('es', 'CO');

  @override
  Future<List<AddressMatch>> search(
    String query, {
    String? languageCode,
  }) async {
    final text = query.trim();
    if (text.length < 3) return const [];
    try {
      final locale = _locale(languageCode);
      final found = await _geocoding.locationFromAddress(text, locale: locale);
      final out = <AddressMatch>[];
      for (final l in found.take(5)) {
        final point = GeoPoint(l.latitude, l.longitude);
        final label = await addressAt(point, languageCode: languageCode);
        out.add(AddressMatch(point: point, label: label ?? text));
      }
      return out;
    } on Object {
      return const [];
    }
  }

  @override
  Future<String?> addressAt(GeoPoint point, {String? languageCode}) async {
    try {
      final marks = await _geocoding.placemarkFromCoordinates(
        point.latitude,
        point.longitude,
        locale: _locale(languageCode),
      );
      if (marks.isEmpty) return null;
      final m = marks.first;
      final parts = <String>[
        if ((m.street ?? '').isNotEmpty)
          m.street!
        else if ((m.name ?? '').isNotEmpty)
          m.name!,
        if ((m.subLocality ?? '').isNotEmpty) m.subLocality!,
        if ((m.locality ?? '').isNotEmpty) m.locality!,
      ];
      final label = parts.toSet().join(', ');
      return label.isEmpty ? null : label;
    } on Object {
      return null;
    }
  }
}
