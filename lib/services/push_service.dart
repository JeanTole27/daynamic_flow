/// Al tocar una notificación push: qué abrir.
class PushTap {
  const PushTap({required this.type, this.threadId});

  /// 'chat' o 'notification'.
  final String type;

  /// Hilo de chat a abrir (solo para 'chat').
  final String? threadId;

  static PushTap fromData(Map<String, dynamic> data) => PushTap(
    type: data['type'] as String? ?? 'notification',
    threadId: data['thread_id'] as String?,
  );
}

/// Notificaciones push del teléfono (hoy FCM). La app nunca envía pushes:
/// solo registra el token; el envío lo hace el servidor.
abstract class PushService {
  /// 'android' o 'ios'.
  String get platform;

  /// Pide permiso (Android 13+ e iOS) y devuelve el token, o null si la
  /// persona no lo dio o el teléfono no puede recibir pushes.
  Future<String?> enable();

  /// El token puede cambiar (reinstalar, restaurar el teléfono...).
  Stream<String> get tokenRefresh;

  /// Deja de recibir pushes en este teléfono (al cerrar sesión).
  Future<void> disable();

  /// Toques en notificaciones, incluida la que abrió la app.
  Stream<PushTap> get taps;

  /// Con la app abierta, decide si se muestra un push. Sirve para no avisar
  /// de un mensaje del chat que ya se está viendo.
  set shouldShowInForeground(bool Function(Map<String, dynamic> data) test);
}
