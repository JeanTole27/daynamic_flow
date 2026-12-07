import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../config/env.dart';
import '../../services/maps/geo_point.dart';
import '../../theme/app_colors.dart';
import 'site_map.dart';

/// Mapa con `flutter_map` y teselas de OpenStreetMap (o del proveedor que
/// indique `MAP_TILE_URL`). Sin clave ni facturación.
///
/// Las teselas públicas de OSM exigen identificar la app y mostrar el
/// crédito; sirven para el uso de esta pantalla (solo gerentes, al editar
/// un sitio). Si el uso crece, cambiar `MAP_TILE_URL` a un proveedor con
/// plan gratuito (MapTiler, Stadia, Carto).
class OsmSiteMapEngine extends SiteMapEngine {
  const OsmSiteMapEngine();

  @override
  Widget build(BuildContext context, SiteMapConfig config) =>
      _OsmSiteMap(config: config);
}

class _OsmSiteMap extends StatefulWidget {
  const _OsmSiteMap({required this.config});

  final SiteMapConfig config;

  @override
  State<_OsmSiteMap> createState() => _OsmSiteMapState();
}

class _OsmSiteMapState extends State<_OsmSiteMap> {
  final _controller = MapController();
  bool _ready = false;

  static const _pinZoom = 17.0;
  static const _overviewZoom = 11.0;

  static LatLng _ll(GeoPoint p) => LatLng(p.latitude, p.longitude);

  @override
  void didUpdateWidget(_OsmSiteMap old) {
    super.didUpdateWidget(old);
    final pin = widget.config.pin;
    if (!_ready || pin == null || pin == old.config.pin) return;
    // Si el pin nuevo (búsqueda, GPS) queda fuera de la vista o muy lejos,
    // se lleva la cámara; si se tocó dentro de la vista, se deja quieta.
    final camera = _controller.camera;
    if (!camera.visibleBounds.contains(_ll(pin)) || camera.zoom < 14) {
      _controller.move(_ll(pin), _pinZoom);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.config;
    final pin = c.pin;
    return FlutterMap(
      mapController: _controller,
      options: MapOptions(
        initialCenter: _ll(pin ?? c.fallbackCenter),
        initialZoom: pin == null ? _overviewZoom : _pinZoom,
        minZoom: 3,
        maxZoom: 19,
        onMapReady: () => _ready = true,
        interactionOptions: InteractionOptions(
          flags: c.interactive
              ? InteractiveFlag.all & ~InteractiveFlag.rotate
              : InteractiveFlag.none,
        ),
        onTap: c.onTap == null
            ? null
            : (_, ll) => c.onTap!(GeoPoint(ll.latitude, ll.longitude)),
      ),
      children: [
        TileLayer(
          urlTemplate: Env.mapTileUrl,
          userAgentPackageName: Env.appPackageName,
          maxZoom: 19,
        ),
        if (pin != null) ...[
          CircleLayer(
            circles: [
              CircleMarker(
                point: _ll(pin),
                radius: c.radiusMeters.toDouble(),
                useRadiusInMeter: true,
                color: AppColors.primary.withValues(alpha: 0.18),
                borderColor: AppColors.primary,
                borderStrokeWidth: 2,
              ),
            ],
          ),
          MarkerLayer(
            markers: [
              Marker(
                point: _ll(pin),
                width: 44,
                height: 44,
                alignment: Alignment.topCenter,
                child: const Icon(
                  Icons.location_on,
                  size: 44,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ],
        SimpleAttributionLayer.singleLink(
          text: Env.mapAttribution,
          backgroundColor: Colors.white70,
        ),
      ],
    );
  }
}
