import 'package:flutter/material.dart';

import '../../i18n/app_strings.dart';
import '../../services/maps/address_lookup.dart';
import '../../services/maps/geo_point.dart';
import '../../services/maps/maps_config.dart';
import '../../state/app_scope.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/buttons.dart';
import '../../widgets/site_map/site_map.dart';

/// Lo que devuelve [SiteLocationPickerScreen].
class SiteLocationPick {
  const SiteLocationPick({required this.point, this.address});

  final GeoPoint point;

  /// Dirección encontrada para el punto, si el geocodificador la dio.
  final String? address;
}

/// Mapa a pantalla completa para ubicar un sitio: buscar la dirección,
/// usar el GPS o tocar el punto exacto (la puerta). Muestra el radio de
/// fichaje para ver qué área queda cubierta.
class SiteLocationPickerScreen extends StatefulWidget {
  const SiteLocationPickerScreen({
    super.key,
    required this.initial,
    required this.radiusMeters,
    this.center = GeoPoint.fallback,
    this.initialQuery,
  });

  final GeoPoint? initial;

  /// Dónde abrir el mapa si aún no hay punto.
  final GeoPoint center;
  final int radiusMeters;

  /// Dirección ya escrita en el formulario, para buscarla de una vez.
  final String? initialQuery;

  @override
  State<SiteLocationPickerScreen> createState() =>
      _SiteLocationPickerScreenState();
}

class _SiteLocationPickerScreenState extends State<SiteLocationPickerScreen> {
  late GeoPoint? _pin = widget.initial;
  late final _query = TextEditingController(text: widget.initialQuery);
  List<AddressMatch> _results = const [];
  String? _address;
  bool _searching = false;
  bool _locating = false;

  /// Para ignorar respuestas viejas del geocodificador.
  int _lookupSeq = 0;

  @override
  void initState() {
    super.initState();
    // AppScope (idioma) no se puede leer en initState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pin = _pin;
      if (pin != null) {
        _lookupAddress(pin);
      } else if (_query.text.trim().length >= 3) {
        // Ya escribió la dirección en el formulario: buscarla de una vez.
        _search();
      }
    });
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  String get _lang => AppScope.of(context).lang.name;

  void _setPin(GeoPoint p) {
    setState(() {
      _pin = p;
      _results = const [];
    });
    _lookupAddress(p);
  }

  Future<void> _lookupAddress(GeoPoint p) async {
    final seq = ++_lookupSeq;
    setState(() => _address = null);
    final label = await addressLookup.addressAt(p, languageCode: _lang);
    if (!mounted || seq != _lookupSeq) return;
    setState(() => _address = label);
  }

  Future<void> _search() async {
    FocusScope.of(context).unfocus();
    final text = _query.text.trim();
    if (text.isEmpty) return;
    setState(() => _searching = true);
    final found = await addressLookup.search(text, languageCode: _lang);
    if (!mounted) return;
    setState(() {
      _searching = false;
      _results = found;
    });
    if (found.isEmpty) {
      AppScope.of(context)
          .flash(AppScope.of(context).strings['addressNotFound']);
    } else if (found.length == 1) {
      _pick(found.first);
    }
  }

  void _pick(AddressMatch m) {
    setState(() {
      _pin = m.point;
      _results = const [];
      _address = m.label;
    });
  }

  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    final fix = await AppScope.of(context).currentLocation();
    if (!mounted) return;
    setState(() => _locating = false);
    if (fix != null) _setPin(GeoPoint(fix.latitude, fix.longitude));
  }

  void _confirm() {
    final pin = _pin;
    if (pin == null) return;
    Navigator.of(context).pop(SiteLocationPick(point: pin, address: _address));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppScope.of(context).strings;
    final pin = _pin;
    // El panel va debajo del mapa (no encima) para no tapar el crédito del
    // mapa, que el proveedor exige visible.
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: SiteMap(
                    pin: pin,
                    radiusMeters: widget.radiusMeters,
                    fallbackCenter: widget.center,
                    onTap: _setPin,
                  ),
                ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const BackPill(),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _searchField(t['searchAddressHint']),
                            ),
                          ],
                        ),
                        if (_results.length > 1) ...[
                          const SizedBox(height: 8),
                          _resultsList(),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          _bottomPanel(t),
        ],
      ),
    );
  }

  Widget _searchField(String hint) {
    return Material(
      color: Colors.white,
      elevation: 2,
      borderRadius: BorderRadius.circular(12),
      child: TextField(
        controller: _query,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _search(),
        style: AppTextStyles.sans(size: 15),
        decoration: InputDecoration(
          hintText: hint,
          isDense: true,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          suffixIcon: _searching
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : IconButton(
                  icon: const Icon(Icons.search, color: AppColors.muted),
                  onPressed: _search,
                ),
        ),
      ),
    );
  }

  Widget _resultsList() {
    return Material(
      color: Colors.white,
      elevation: 2,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final r in _results)
            ListTile(
              dense: true,
              leading: const Icon(Icons.place_outlined, color: AppColors.muted),
              title: Text(r.label, style: AppTextStyles.sans(size: 14)),
              onTap: () => _pick(r),
            ),
        ],
      ),
    );
  }

  Widget _bottomPanel(AppStrings t) {
    final pin = _pin;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [BoxShadow(color: Color(0x22000000), blurRadius: 12)],
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        16 + MediaQuery.of(context).padding.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            pin == null ? t['mapPickHint'] : (_address ?? t['mapPickHint']),
            style: AppTextStyles.sans(size: 14, weight: FontWeight.w600),
          ),
          if (pin != null) ...[
            const SizedBox(height: 4),
            Text(
              '${pin.latitude.toStringAsFixed(6)}, '
              '${pin.longitude.toStringAsFixed(6)} · '
              '${t.fmt('radiusShort', {'m': widget.radiusMeters})}',
              style: AppTextStyles.mono(size: 12.5, color: AppColors.muted),
            ),
          ],
          const SizedBox(height: 14),
          SecondaryButton(
            label: _locating ? t['locating'] : t['useMyLocation'],
            onPressed: _locating ? null : _useMyLocation,
          ),
          const SizedBox(height: 8),
          PrimaryButton(
            label: t['useThisLocation'],
            onPressed: pin == null ? null : _confirm,
          ),
        ],
      ),
    );
  }
}
