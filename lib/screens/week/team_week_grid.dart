import 'package:flutter/material.dart';

import '../../state/app_scope.dart';
import '../../state/models.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/avatar.dart';
import '../live/early_review_sheet.dart';
import '../reports/report_person_screen.dart';
import '../shift/new_shift_sheet.dart';

const _amberSoft = Color(0xFFFBEBCB);
const _amberText = Color(0xFF7A4A00);

/// La semana del equipo como calendario: una fila por persona, una columna
/// por día. Cada celda muestra el turno y, si ya fichó, su estado (break,
/// entrada anticipada por revisar).
class TeamWeekGrid extends StatelessWidget {
  const TeamWeekGrid({super.key});

  static const _nameWidth = 62.0;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.strings;
    final ws = app.viewWeekStart;
    final days = app.dayLabels;
    final people = app.assignableEmployees;

    List<Shift> shiftsOf(String? employeeId, int day) =>
        app.shifts
            .where(
              (s) =>
                  s.employeeId == employeeId &&
                  DateUtils.isSameDay(
                    s.startsAt,
                    DateTime(ws.year, ws.month, ws.day + day),
                  ),
            )
            .toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));

    Widget row({
      required Widget label,
      required List<Widget> cells,
      Color? color,
      bool top = true,
    }) => Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 4, 4),
      decoration: BoxDecoration(
        color: color,
        border: top
            ? const Border(top: BorderSide(color: AppColors.border))
            : null,
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: _nameWidth, child: label),
            for (final c in cells)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: c,
                ),
              ),
          ],
        ),
      ),
    );

    final openRow = [for (var i = 0; i < 7; i++) shiftsOf(null, i)];
    final hasOpen = openRow.any((l) => l.isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              row(
                top: false,
                color: AppColors.card,
                label: const SizedBox.shrink(),
                cells: [
                  for (var i = 0; i < 7; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: i == app.viewTodayIndex
                            ? AppColors.primarySoft
                            : null,
                        borderRadius: BorderRadius.circular(8),
                      ),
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
                          Text(
                            '${DateTime(ws.year, ws.month, ws.day + i).day}',
                            style: AppTextStyles.mono(
                              size: 13,
                              weight: FontWeight.w700,
                              color: i == app.viewTodayIndex
                                  ? AppColors.primaryText
                                  : AppColors.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              for (final p in people)
                row(
                  label: InkWell(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ReportPersonScreen(employeeId: p.id),
                      ),
                    ),
                    child: Row(
                      children: [
                        InitialsAvatar(
                          initials: p.initials,
                          paletteIndex: p.avatarIndex,
                          size: 24,
                          fontSize: 9.5,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            p.firstName,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.sans(
                              size: 11,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  cells: [
                    for (var i = 0; i < 7; i++)
                      _Cell(
                        shifts: shiftsOf(p.id, i),
                        entry: app.entryOnView(p.id, i),
                      ),
                  ],
                ),
              if (hasOpen)
                row(
                  color: AppColors.red.withValues(alpha: 0.04),
                  label: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      t['open'].toUpperCase(),
                      style: AppTextStyles.mono(
                        size: 9.5,
                        weight: FontWeight.w700,
                        color: AppColors.red,
                      ),
                    ),
                  ),
                  cells: [
                    for (var i = 0; i < 7; i++)
                      _Cell(shifts: openRow[i], entry: null, open: true),
                  ],
                ),
              row(
                color: AppColors.card,
                label: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    t['hoursShort'].toUpperCase(),
                    style: AppTextStyles.mono(size: 9, color: AppColors.muted),
                  ),
                ),
                cells: [
                  for (var i = 0; i < 7; i++)
                    Center(
                      child: Text(
                        app
                            .hoursShort(
                              app.shifts
                                  .where(
                                    (s) => DateUtils.isSameDay(
                                      s.startsAt,
                                      DateTime(ws.year, ws.month, ws.day + i),
                                    ),
                                  )
                                  .fold(Duration.zero, (a, s) => a + s.duration),
                            )
                            .replaceAll(' h', ''),
                        style: AppTextStyles.mono(size: 10),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            _legend(_amberSoft, AppColors.amber, t['legendReview']),
            _legend(AppColors.primarySoft, AppColors.amber, t['legendOnBreak']),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          t['gridHint'],
          style: AppTextStyles.sans(size: 12, color: AppColors.muted),
        ),
      ],
    );
  }

  static Widget _legend(Color fill, Color border, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: fill,
          border: Border.all(color: border, width: 1.5),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 5),
      Text(label, style: AppTextStyles.mono(size: 10, color: AppColors.muted)),
    ],
  );
}

class _Cell extends StatelessWidget {
  const _Cell({required this.shifts, required this.entry, this.open = false});

  final List<Shift> shifts;
  final TimeEntry? entry;
  final bool open;

  @override
  Widget build(BuildContext context) {
    if (shifts.isEmpty) return const SizedBox(height: 44);
    final app = AppScope.of(context);
    final t = app.strings;
    final s = shifts.first;
    final e = entry;
    final pending = e != null && e.early == EarlyStatus.pending;
    final onBreak = e != null && e.isOpen && e.onBreak;

    var startLabel = _two(s.startsAt.hour);
    String? status;
    if (pending) {
      startLabel = _two(e.clockInAt.hour);
      status = '+${app.earlyDuration(e).inMinutes}M';
    } else if (onBreak) {
      status = t['breakShort'];
    } else if (e != null &&
        (e.early == EarlyStatus.approved || e.early == EarlyStatus.adjusted)) {
      startLabel = _two(app.countStart(e).hour);
    }
    if (shifts.length > 1) status = '+${shifts.length - 1}';

    final Color bg = open
        ? AppColors.background
        : pending
        ? _amberSoft
        : AppColors.primarySoft;
    final Color? border = open
        ? AppColors.red.withValues(alpha: 0.55)
        : (pending || onBreak)
        ? AppColors.amber
        : null;
    final Color fg = open
        ? AppColors.red
        : pending
        ? _amberText
        : AppColors.text;

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(7),
        side: border == null
            ? BorderSide.none
            : BorderSide(color: border, width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: () {
          if (pending) {
            showEarlyReviewSheet(context, e);
          } else if (app.canEditShift(s)) {
            showEditShiftSheet(context, s);
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                startLabel,
                style: AppTextStyles.mono(
                  size: 10,
                  weight: FontWeight.w700,
                  color: fg,
                ),
              ),
              Text(
                _two(s.endsAt.hour),
                style: AppTextStyles.mono(size: 10, color: fg),
              ),
              if (status != null)
                Text(
                  status,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: AppTextStyles.mono(
                    size: 8,
                    weight: FontWeight.w700,
                    color: _amberText,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
}
