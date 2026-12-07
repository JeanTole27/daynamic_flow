/// Configuración inyectada al compilar, nunca escrita en el código:
///
///   flutter run --dart-define-from-file=env.json
///
/// (ver `env.example.json`). Solo va aquí la clave *publishable/anon* de
/// Supabase, que es pública por diseño: la seguridad real la ponen las
/// políticas RLS de `supabase/migrations`. La `service_role` jamás debe
/// estar en la app — solo en Edge Functions.
///
/// Sin estas variables la app arranca en modo demo, con datos en memoria.
class Env {
  const Env._();

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  /// Deep link al que vuelven los correos de Supabase (invitación y
  /// confirmación de registro). Debe estar en Authentication → URL
  /// Configuration → Redirect URLs, y coincide con el AndroidManifest y el
  /// Info.plist.
  static const authRedirectUrl = 'daynamicflow://login-callback';

  static bool get hasSupabase =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;

  // -------------------------------------------------------------------
  // Firebase (solo notificaciones push). Valores de google-services.json y
  // GoogleService-Info.plist; no son secretos, identifican la app. Sin
  // ellos la app funciona igual, sin push. Ver docs/guias-locales.
  // -------------------------------------------------------------------

  static const firebaseProjectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
  );
  static const firebaseSenderId = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
  );
  static const firebaseAndroidApiKey = String.fromEnvironment(
    'FIREBASE_ANDROID_API_KEY',
  );
  static const firebaseAndroidAppId = String.fromEnvironment(
    'FIREBASE_ANDROID_APP_ID',
  );
  static const firebaseIosApiKey = String.fromEnvironment(
    'FIREBASE_IOS_API_KEY',
  );
  static const firebaseIosAppId = String.fromEnvironment('FIREBASE_IOS_APP_ID');
  static const firebaseIosBundleId = String.fromEnvironment(
    'FIREBASE_IOS_BUNDLE_ID',
  );

  // -------------------------------------------------------------------
  // Mapa de sitios (flutter_map). Por defecto, teselas públicas de OSM.
  // -------------------------------------------------------------------

  static const mapTileUrl = String.fromEnvironment(
    'MAP_TILE_URL',
    defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  );
  static const mapAttribution = String.fromEnvironment(
    'MAP_ATTRIBUTION',
    defaultValue: '© OpenStreetMap',
  );

  /// Identifica la app ante el servidor de teselas (política de OSM).
  /// Coincide con el applicationId de Android.
  static const appPackageName = 'au.com.daynamic.flow';
}
