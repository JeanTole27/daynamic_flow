import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../state/app_scope.dart';
import '../state/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Selector pequeño de vista (LISTA / SEMANA, DÍAS / CALENDARIO).
class ViewToggle extends StatelessWidget {
  const ViewToggle({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.cardAlt,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < labels.length; i++)
            Semantics(
              button: true,
              selected: i == selected,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onChanged(i),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 34),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: i == selected ? AppColors.background : null,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    labels[i].toUpperCase(),
                    style: AppTextStyles.mono(
                      size: 10.5,
                      weight: i == selected ? FontWeight.w700 : FontWeight.w500,
                      color: i == selected
                          ? AppColors.primaryText
                          : AppColors.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

const _amberSoft = Color(0xFFFBEBCB);

/// La semana del empleado como calendario: una columna por día, los turnos
/// como bloques, el tiempo anticipado (por aprobar o aprobado), el break
/// en curso y la hora actual.
class MyWeekCalendar extends StatefulWidget {
  const MyWeekCalendar({super.key});

  @override
  State<MyWeekCalendar> createState() => _MyWeekCalendarState();
}

class _MyWeekCalendarState extends State<MyWeekCalendar> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // La línea de "ahora" y el break avanzan solos.
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  static const _pxPerHour = 24.0;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.strings;
    final me = app.me.id;
    final now = app.now;
    final ws = app.viewWeekStart;

    final shiftByDay = [for (var i = 0; i < 7; i++) app.myShiftOnView(i)];
    final entryByDay = [for (var i = 0; i < 7; i++) app.entryOnView(me, i)];

    // Horas visibles: de 07 a 22 como mínimo, más si algún turno lo pide.
    var first = 7, last = 22;
    for (var i = 0; i < 7; i++) {
      final s = shiftByDay[i];
      final e = entryByDay[i];
      if (s != null) {
        first = math.min(first, s.startsAt.hour);
        last = math.max(
          last,
          DateUtils.isSameDay(s.startsAt, s.endsAt)
              ? s.endsAt.hour + (s.endsAt.minute > 0 ? 1 : 0)
              : 24,
        );
      }
      if (e != null) first = math.min(first, e.clockInAt.hour);
    }
    final height = (last - first) * _pxPerHour;

    double y(DateTime d, DateTime day) {
      final h = d.difference(DateTime(day.year, day.month, day.day)).inMinutes / 60;
      return ((h - first) * _pxPerHour).clamp(0.0, height);
    }

    Widget column(int i) {
      final day = DateTime(ws.year, ws.month, ws.day + i);
      final isToday = i == app.viewTodayIndex;
      final shift = shiftByDay[i];
      final entry = entryByDay[i];
      final children = <Widget>[];

      if (shift != null) {
        var start = shift.startsAt;
        if (entry != null &&
            (entry.early == EarlyStatus.approved ||
                entry.early == EarlyStatus.adjusted)) {
          final from = app.countStart(entry);
          if (from.isBefore(start)) start = from;
        }
        if (entry != null && entry.early == EarlyStatus.pending) {
          children.add(
            Positioned(
              top: y(entry.clockInAt, day),
              height: y(shift.startsAt, day) - y(entry.clockInAt, day),
              left: 2,
              right: 2,
              child: Container(
                decoration: BoxDecoration(
                  color: _amberSoft,
                  border: Border.all(color: AppColors.amber, width: 1.5),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(8),
                  ),
                ),
              ),
            ),
          );
        }
        if (entry != null && entry.early == EarlyStatus.kept) {
          children.add(
            Positioned(
              top: y(entry.clockInAt, day),
              height: y(shift.startsAt, day) - y(entry.clockInAt, day),
              left: 2,
              right: 2,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.cardAlt,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(8),
                  ),
                ),
              ),
            ),
          );
        }
        final top = y(start, day);
        final bottom = DateUtils.isSameDay(shift.startsAt, shift.endsAt)
            ? y(shift.endsAt, day)
            : height;
        final running = entry?.breakStartedAt;
        children.add(
          Positioned(
            top: top,
            height: math.max(18, bottom - top),
            left: 2,
            right: 2,
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(8),
                border: isToday
                    ? Border.all(color: AppColors.primaryLight, width: 2)
                    : null,
              ),
              child: Stack(
                children: [
                  Positioned(
                    top: 3,
                    left: 3,
                    right: 1,
                    child: Text(
                      _hm(start),
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: AppTextStyles.mono(
                        size: 9.5,
                        weight: FontWeight.w700,
                        color: AppColors.onPrimary,
                      ),
                    ),
                  ),
                  if (running != null)
                    Positioned(
                      top: y(running, day) - top,
                      height: math.max(
                        3,
                        y(now, day) - y(running, day),
                      ),
                      left: 0,
                      right: 0,
                      child: Container(
                        color: AppColors.onPrimary.withValues(alpha: 0.55),
                      ),
                    ),
                  if (entry != null && entry.breakTaken > Duration.zero)
                    Positioned(
                      bottom: 18,
                      left: 3,
                      child: Text(
                        'B${entry.breakTaken.inMinutes}',
                        style: AppTextStyles.mono(
                          size: 8.5,
                          color: AppColors.onPrimary,
                        ),
                      ),
                    ),
                  Positioned(
                    bottom: 3,
                    left: 3,
                    right: 1,
                    child: Text(
                      _hm(shift.endsAt),
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: AppTextStyles.mono(
                        size: 9.5,
                        color: AppColors.onPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      } else {
        children.add(
          Positioned(
            top: height / 2 - 6,
            left: 0,
            right: 0,
            child: Text(
              t['free'].toUpperCase(),
              textAlign: TextAlign.center,
              style: AppTextStyles.mono(size: 8.5, color: AppColors.mutedDim),
            ),
          ),
        );
      }

      if (isToday) {
        final ny = y(now, day);
        if (ny > 0 && ny < height) {
          children.add(
            Positioned(
              top: ny - 1,
              left: 0,
              right: 0,
              height: 2,
              child: Container(color: AppColors.red),
            ),
          );
        }
      }

      return Expanded(
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: isToday ? AppColors.card : null,
            border: const Border(left: BorderSide(color: AppColors.border)),
          ),
          child: Stack(clipBehavior: Clip.none, children: children),
        ),
      );
    }

    final days = app.dayLabels;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const SizedBox(width: 26),
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Column(
                  children: [
                    Text(
                      days[i].toUpperCase(),
                      style: AppTextStyles.mono(
                        size: 9,
                        color: i == app.viewTodayIndex
                            ? AppColors.primaryText
                            : AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      width: 26,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i == app.viewTodayIndex ? AppColors.primary : null,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '${DateTime(ws.year, ws.month, ws.day + i).day}',
                        style: AppTextStyles.mono(
                          size: 13,
                          weight: FontWeight.w700,
                          color: i == app.viewTodayIndex
                              ? AppColors.onPrimary
                              : AppColors.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          decoration: const BoxDecoration(
            border: Border.symmetric(
              horizontal: BorderSide(color: AppColors.border),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 26,
                height: height,
                child: Stack(
                  children: [
                    for (var h = first; h < last; h += 2)
                      Positioned(
                        top: (h - first) * _pxPerHour + 2,
                        child: Text(
                          h.toString().padLeft(2, '0'),
                          style: AppTextStyles.mono(
                            size: 9,
                            color: AppColors.mutedDim,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              for (var i = 0; i < 7; i++) column(i),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            _Legend(color: AppColors.primary, label: t['legendShift']),
            _Legend(
              color: AppColors.onPrimary.withValues(alpha: 0.55),
              border: AppColors.primary,
              label: t['legendBreak'],
            ),
            _Legend(
              color: _amberSoft,
              border: AppColors.amber,
              label: t['legendPending'],
            ),
          ],
        ),
      ],
    );
  }

  static String _hm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label, this.border});

  final Color color;
  final Color? border;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            border: border == null
                ? null
                : Border.all(color: border!, width: 1.5),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: AppTextStyles.mono(size: 10, color: AppColors.muted),
        ),
      ],
    );
  }
}
