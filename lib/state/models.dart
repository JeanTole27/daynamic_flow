import 'dart:typed_data';

enum UserRole { manager, employee }

enum EmployeeStatus { active, invited, inactive }

class Employee {
  Employee({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.roleEs,
    required this.roleEn,
    required this.hourlyRate,
    required this.status,
    required this.avatarIndex,
    this.hoursWorked = 0,
  });

  final String id;
  final String name;
  final String email;
  final UserRole role;

  /// Cargo (mesera, cocinero, limpieza…) en cada idioma.
  final String roleEs;
  final String roleEn;
  final double hourlyRate;
  EmployeeStatus status;
  final int avatarIndex;

  /// Horas en el periodo de pago actual — se usa para marcar horas extra.
  double hoursWorked;

  String get firstName => name.split(' ').first;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  String get hoursLabel {
    final totalMinutes = (hoursWorked * 60).round();
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    return '${h}h ${m.toString().padLeft(2, '0')}m';
  }

  String roleFor(bool english) => english ? roleEn : roleEs;
}

/// Oficina, local o sitio donde se trabaja o se limpia. El fichaje solo se
/// acepta dentro de [radiusMeters] alrededor de estas coordenadas.
class Site {
  const Site({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.radiusMeters,
    this.address,
    this.active = true,
  });

  /// Radio de fichaje permitido por la base de datos, en metros.
  static const minRadius = 20;
  static const maxRadius = 1000;

  final String id;
  final String name;
  final String? address;
  final double latitude;
  final double longitude;
  final int radiusMeters;

  /// Un sitio inactivo no acepta fichajes ni turnos nuevos, pero se
  /// conserva para el historial.
  final bool active;
}

/// Turno real con fecha. `employeeId == null` es un turno sin cubrir.
class Shift {
  Shift({
    required this.id,
    required this.siteId,
    required this.startsAt,
    required this.endsAt,
    this.employeeId,
  });

  final String id;
  final String siteId;
  String? employeeId;
  final DateTime startsAt;
  final DateTime endsAt;

  Duration get duration => endsAt.difference(startsAt);
}

enum RequestKind { off, swap, late }

class ShiftRequest {
  ShiftRequest({
    required this.id,
    required this.kind,
    required this.employeeId,
    required this.date,
    this.shiftId,
    this.reason,
    this.resolved = false,
  });

  final String id;
  final RequestKind kind;
  final String employeeId;
  final String? shiftId;
  final DateTime date;
  final String? reason;
  bool resolved;
}

enum SwapStatus { open, offered, pending }

class SwapOffer {
  SwapOffer({
    required this.id,
    required this.employeeId,
    required this.shiftId,
    required this.status,
    this.claimedBy,
    this.requestId,
  });

  final String id;

  /// Quien ofreció el turno.
  final String employeeId;
  final String shiftId;
  SwapStatus status;
  String? claimedBy;

  /// Solicitud que el gerente aprueba para cerrar el cambio.
  final String? requestId;
}

/// Vista de un día para el calendario del gerente (derivada de [Shift]).
class ShiftSlot {
  const ShiftSlot({
    required this.shiftId,
    required this.employeeId,
    required this.timeLabel,
  });

  final String shiftId;

  /// null = turno sin cubrir.
  final String? employeeId;
  final String timeLabel;
}

class WeekDay {
  WeekDay({
    required this.date,
    required List<ShiftSlot> slots,
    required this.openCount,
  }) : slots = List.of(slots);

  final DateTime date;
  List<ShiftSlot> slots;
  int openCount;

  int get weekdayIndex => date.weekday - 1; // 0 = Mon .. 6 = Sun
  int get dayNumber => date.day;
}

/// Revisión de una entrada antes del turno (más de 5 min antes).
enum EarlyStatus {
  /// No fue anticipada, o no aplica.
  none,

  /// El gerente aún no decide: ese tiempo no cuenta todavía.
  pending,

  /// Cuenta desde que fichó.
  approved,

  /// Se mantiene el horario: cuenta desde el inicio del turno.
  kept,

  /// El gerente eligió otra hora de inicio.
  adjusted;

  static EarlyStatus parse(String? v) => EarlyStatus.values.firstWhere(
    (e) => e.name == v,
    orElse: () => EarlyStatus.none,
  );
}

class TimeEntry {
  TimeEntry({
    required this.id,
    required this.employeeId,
    required this.siteId,
    required this.clockInAt,
    this.shiftId,
    this.clockOutAt,
    this.clockOutOutside = false,
    this.breakStartedAt,
    this.breakTaken = Duration.zero,
    this.breakUsed = false,
    this.early = EarlyStatus.none,
    this.countedFrom,
  });

  final String id;
  final String employeeId;
  final String siteId;
  final String? shiftId;
  final DateTime clockInAt;
  DateTime? clockOutAt;
  bool clockOutOutside;

  /// Break en curso (null si no está en break).
  DateTime? breakStartedAt;

  /// Tiempo de breaks ya cerrados.
  Duration breakTaken;

  /// Solo hay un break por fichaje.
  bool breakUsed;

  EarlyStatus early;

  /// Desde cuándo cuenta, si el gerente revisó la entrada anticipada.
  DateTime? countedFrom;

  bool get isOpen => clockOutAt == null;
  bool get onBreak => breakStartedAt != null;

  /// Break total hasta [now], incluido el que está en curso.
  Duration breakTime(DateTime now) {
    final running = breakStartedAt;
    return running == null ? breakTaken : breakTaken + now.difference(running);
  }

  /// Tiempo fichado sin el break (sin contar revisiones).
  Duration worked(DateTime now) {
    final total = (clockOutAt ?? now).difference(clockInAt) - breakTime(now);
    return total.isNegative ? Duration.zero : total;
  }
}

/// Fichaje visto desde los reportes del gerente.
class ReportEntry {
  const ReportEntry({
    required this.id,
    required this.employeeId,
    required this.siteId,
    required this.clockInAt,
    this.clockOutAt,
    this.clockOutOutside = false,
    this.photoCount = 0,
    this.correctionNote,
    this.countFrom,
    this.breakTime = Duration.zero,
    this.earlyPending = false,
  });

  final String id;
  final String employeeId;
  final String siteId;
  final DateTime clockInAt;

  /// Desde cuándo cuenta: la hora que decidió el gerente o, si la entrada
  /// anticipada sigue pendiente, el inicio del turno. null = desde la
  /// entrada.
  final DateTime? countFrom;

  /// Break del fichaje: no se paga ni se factura.
  final Duration breakTime;

  /// Entró antes de su turno y el gerente aún no revisa.
  final bool earlyPending;

  /// Motivo si el gerente corrigió el fichaje; null si no.
  final String? correctionNote;
  bool get corrected => correctionNote != null;

  /// null = sigue en turno.
  final DateTime? clockOutAt;
  final bool clockOutOutside;
  final int photoCount;

  bool get isOpen => clockOutAt == null;

  /// Tiempo trabajado dentro de [from, to). Un fichaje abierto cuenta hasta
  /// [now]. Misma regla que `period_hours` en el servidor.
  ///
  /// Cuenta desde [countFrom] y resta el break, como `period_hours`.
  Duration workedWithin(DateTime from, DateTime to, DateTime now) {
    final out = clockOutAt ?? now;
    final begin = countFrom != null && countFrom!.isAfter(clockInAt)
        ? countFrom!
        : clockInAt;
    final start = begin.isAfter(from) ? begin : from;
    final end = out.isBefore(to) ? out : to;
    if (!end.isAfter(start)) return Duration.zero;
    final worked = end.difference(start) - breakTime;
    return worked.isNegative ? Duration.zero : worked;
  }
}

/// Periodos que se pueden consultar en Reportes.
enum ReportPeriod {
  currentFortnight,
  previousFortnight,
  currentMonth,
  previousMonth;

  /// [desde, hasta) para el día [today].
  (DateTime, DateTime) range(DateTime today) {
    final y = today.year, m = today.month;
    final firstHalf = today.day <= 15;
    return switch (this) {
      ReportPeriod.currentFortnight =>
        firstHalf
            ? (DateTime(y, m, 1), DateTime(y, m, 16))
            : (DateTime(y, m, 16), DateTime(y, m + 1, 1)),
      ReportPeriod.previousFortnight =>
        firstHalf
            ? (DateTime(y, m - 1, 16), DateTime(y, m, 1))
            : (DateTime(y, m, 1), DateTime(y, m, 16)),
      ReportPeriod.currentMonth => (DateTime(y, m, 1), DateTime(y, m + 1, 1)),
      ReportPeriod.previousMonth => (DateTime(y, m - 1, 1), DateTime(y, m, 1)),
    };
  }

  /// Umbral de horas extra: 65 h por quincena, el doble por mes.
  double get overtimeHours => switch (this) {
    ReportPeriod.currentFortnight || ReportPeriod.previousFortnight => 65,
    ReportPeriod.currentMonth || ReportPeriod.previousMonth => 130,
  };
}

/// Resumen de una persona en el periodo del reporte.
class ReportRow {
  const ReportRow({
    required this.employee,
    required this.hours,
    required this.cost,
    required this.entries,
    required this.overtime,
  });

  final Employee employee;
  final double hours;
  final double cost;

  /// Sus fichajes del periodo, del más reciente al más antiguo.
  final List<ReportEntry> entries;
  final bool overtime;

  int get outsideCount => entries.where((e) => e.clockOutOutside).length;
}

/// Foto de evidencia del trabajo, ligada a un fichaje.
class WorkPhoto {
  WorkPhoto({
    required this.id,
    required this.timeEntryId,
    required this.takenAt,
    this.url,
    this.bytes,
  });

  final String id;
  final String timeEntryId;
  final DateTime takenAt;

  /// URL firmada y temporal (Supabase Storage es privado).
  final String? url;

  /// Solo en modo demo: la foto se queda en memoria.
  final Uint8List? bytes;
}

class ChatThread {
  ChatThread({
    required this.id,
    required this.name,
    required this.isGeneral,
    this.otherEmployeeId,
    this.lastMessage = '',
    this.unread = 0,
  });

  final String id;
  final String name;
  final bool isGeneral;
  final String? otherEmployeeId;
  String lastMessage;
  int unread;
}

class ChatMessage {
  ChatMessage({
    required this.from,
    required this.text,
    required this.fromMe,
    this.senderId,
    DateTime? sentAt,
  }) : sentAt = sentAt ?? DateTime.now();

  final String from;
  final String? senderId;
  final String text;
  final bool fromMe;
  final DateTime sentAt;
}

class AppNotificationItem {
  AppNotificationItem({
    required this.id,
    required this.textEs,
    required this.textEn,
    required this.createdAt,
    this.read = false,
    this.audience,
  });

  final String id;

  /// Solo en modo demo, donde los dos roles comparten datos: a quién va.
  /// null = a cualquiera.
  final UserRole? audience;
  final String textEs;
  final String textEn;
  final DateTime createdAt;
  bool read;

  String textFor(bool english) => english ? textEn : textEs;
}

/// Lectura del GPS del dispositivo en el momento de fichar.
class LocationFix {
  const LocationFix({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.isMocked,
  });

  final double latitude;
  final double longitude;
  final double accuracyMeters;

  /// Android marca las ubicaciones de apps de "ubicación falsa".
  final bool isMocked;
}

/// Resultado de comprobar si la persona está en el sitio de su turno.
enum LocationStatus {
  unknown,
  checking,
  inside,
  outside,
  lowAccuracy,
  denied,
  servicesOff,
  mocked,
  noShift,
}

/// Un usuario autenticado con su perfil y su organización.
class SessionUser {
  const SessionUser({required this.profile, required this.orgName});

  final Employee profile;
  final String orgName;
}

/// Error de negocio con un código que la UI traduce (ver `errorMessage`).
class AppException implements Exception {
  const AppException(this.code, {this.detail});

  final String code;
  final String? detail;

  @override
  String toString() => 'AppException($code${detail == null ? '' : ', $detail'})';
}
