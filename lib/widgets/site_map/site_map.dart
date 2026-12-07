import 'package:flutter/widgets.dart';

import '../../services/maps/geo_point.dart';
import '../../services/maps/maps_config.dart';

/// Lo que una pantalla le pide a un mapa de sitio: dónde está el pin, qué
/// radio de fichaje dibujar y qué hacer al tocar el mapa.
class SiteMapConfig {
  const SiteMapConfig({
    required this.pin,
    required this.radiusMeters,
    required this.interactive,
    required this.fallbackCenter,
    this.onTap,
  });

  /// null = todavía no hay ubicación: se centra en [fallbackCenter].
  final GeoPoint? pin;
  final int radiusMeters;

  /// false = vista previa fija (sin gestos).
  final bool interactive;
  final GeoPoint fallbackCenter;
  final ValueChanged<GeoPoint>? onTap;
}

/// Un proveedor de mapas. Hoy [OsmSiteMapEngine] (flutter_map +
/// OpenStreetMap). Para pasar a Google Maps basta con escribir otra
/// implementación con `google_maps_flutter` y cambiarla en
/// `services/maps/maps_config.dart`; las pantallas no cambian.
abstract class SiteMapEngine {
  const SiteMapEngine();

  Widget build(BuildContext context, SiteMapConfig config);
}

/// Mapa de un sitio con su radio de fichaje, dibujado con el proveedor
/// configurado.
class SiteMap extends StatelessWidget {
  const SiteMap({
    super.key,
    required this.pin,
    required this.radiusMeters,
    this.interactive = true,
    this.fallbackCenter = GeoPoint.fallback,
    this.onTap,
  });

  final GeoPoint? pin;
  final int radiusMeters;
  final bool interactive;
  final GeoPoint fallbackCenter;
  final ValueChanged<GeoPoint>? onTap;

  @override
  Widget build(BuildContext context) => siteMapEngine.build(
    context,
    SiteMapConfig(
      pin: pin,
      radiusMeters: radiusMeters,
      interactive: interactive,
      fallbackCenter: fallbackCenter,
      onTap: onTap,
    ),
  );
}
