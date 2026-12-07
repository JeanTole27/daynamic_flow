import '../state/models.dart';

/// Notificaciones dentro de la app, preferencias y registro del teléfono
/// para recibir push. El envío de los push lo hace el servidor
/// (`supabase/functions/send-push`) cada vez que llega un aviso o un
/// mensaje de chat.
abstract class NotificationsRepository {
  Future<List<AppNotificationItem>> fetchNotifications();

  Future<void> markRead(String id);

  Future<void> markAllRead();

  /// [shiftReminder, newMessages, forgotClockOut]
  Future<List<bool>> fetchPrefs();

  Future<void> savePrefs(List<bool> prefs);

  /// Asocia el token push de este teléfono a la persona que entró.
  /// [platform]: 'android' | 'ios'; [lang]: 'es' | 'en'.
  Future<void> registerDevice(String token, String platform, String lang);

  /// Deja de enviar push a este teléfono (al cerrar sesión).
  Future<void> unregisterDevice(String token);
}
