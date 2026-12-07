import '../../widgets/site_map/osm_site_map.dart';
import '../../widgets/site_map/site_map.dart';
import 'address_lookup.dart';
import 'native_address_lookup.dart';

/// Único lugar donde se elige el proveedor de mapas.
///
/// Para migrar a Google Maps:
///  1. `flutter pub add google_maps_flutter` y configurar la API key en
///     AndroidManifest / AppDelegate.
///  2. Crear `GoogleSiteMapEngine implements SiteMapEngine`.
///  3. (Opcional) `GooglePlacesLookup implements AddressLookup`.
///  4. Cambiar las dos líneas de abajo.
const SiteMapEngine siteMapEngine = OsmSiteMapEngine();

final AddressLookup addressLookup = NativeAddressLookup();
