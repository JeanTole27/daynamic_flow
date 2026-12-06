import 'dart:typed_data';

import '../state/models.dart';

/// Fichaje. El cliente solo envía la lectura del GPS: el servidor
/// (`clock_in` en `supabase/migrations`) elige el turno, calcula la
/// distancia al sitio y rechaza el fichaje si está fuera del radio, si la
/// ubicación es falsa o si la precisión es mala. Así nadie puede fichar con
/// una ubicación simulada o desde otro sitio modificando la app.
abstract class TimeClockService {
  Future<TimeEntry?> currentEntry();

  Future<TimeEntry> clockIn(LocationFix fix);

  Future<TimeEntry> clockOut(LocationFix fix);

  /// Fichajes que se cruzan con el rango (para "quién trabaja hoy").
  Future<List<TimeEntry>> fetchEntries(DateTime from, DateTime to);

  Future<List<WorkPhoto>> fetchWorkPhotos(String timeEntryId);

  /// El gerente corrige la entrada y la salida de un fichaje, con motivo.
  /// El servidor valida las horas, guarda quién corrigió y avisa al
  /// empleado.
  Future<void> fixEntry({
    required String entryId,
    required DateTime clockIn,
    required DateTime clockOut,
    required String note,
  });

  /// Empieza el break (uno por fichaje) del fichaje abierto.
  Future<TimeEntry> startBreak();

  /// Termina el break en curso.
  Future<TimeEntry> endBreak();

  /// El break pasó del tiempo: el servidor lo comprueba y avisa a los
  /// gerentes una sola vez.
  Future<void> reportBreakOverrun();

  /// El gerente decide desde cuándo cuenta una entrada anticipada:
  /// [EarlyStatus.approved], [EarlyStatus.kept] o [EarlyStatus.adjusted]
  /// con [countedFrom].
  Future<TimeEntry> reviewEarlyEntry({
    required String entryId,
    required EarlyStatus decision,
    DateTime? countedFrom,
  });

  /// Sube una foto de evidencia al fichaje abierto.
  Future<WorkPhoto> uploadWorkPhoto({
    required String timeEntryId,
    required Uint8List jpegBytes,
    LocationFix? fix,
  });
}
