import 'package:flutter/material.dart';

import '../../i18n/formatters.dart';
import '../../state/app_scope.dart';
import '../../state/app_state.dart';
import '../../state/models.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/avatar.dart';
import '../../widgets/buttons.dart';

/// El gerente decide desde cuándo cuenta una entrada anticipada.
Future<void> showEarlyReviewSheet(BuildContext context, TimeEntry entry) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (_) => _EarlyReviewSheet(entry: entry),
  );
}

class _EarlyReviewSheet extends StatefulWidget {
  const _EarlyReviewSheet({required this.entry});

  final TimeEntry entry;

  @override
  State<_EarlyReviewSheet> createState() => _EarlyReviewSheetState();
}

class _EarlyReviewSheetState extends State<_EarlyReviewSheet> {
  EarlyStatus _decision = EarlyStatus.approved;
  DateTime? _custom;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.strings;
    final entry = widget.entry;
    final emp = app.employeeById(entry.employeeId);
    final shift = entry.shiftId == null ? null : app.shiftById(entry.shiftId!);
    final shiftStart = app.countStart(entry);
    final early = app.earlyDuration(entry);

    // Opciones cada 15 min entre la entrada y el inicio del turno.
    final steps = <DateTime>[];
    var step = DateTime(
      entry.clockInAt.year,
      entry.clockInAt.month,
      entry.clockInAt.day,
      entry.clockInAt.hour,
      (entry.clockInAt.minute ~/ 15 + 1) * 15,
    );
    while (step.isBefore(shiftStart)) {
      steps.add(step);
      step = step.add(const Duration(minutes: 15));
    }
    final custom = _custom ?? (steps.isEmpty ? shiftStart : steps.first);

    final from = switch (_decision) {
      EarlyStatus.approved => entry.clockInAt,
      EarlyStatus.kept => shiftStart,
      _ => custom,
    };
    final shiftEnd = shift?.endsAt;
    final recorded = shiftEnd == null
        ? null
        : shiftEnd.difference(from) - AppState.breakLength;

    Widget option(EarlyStatus value, String title, Widget sub) {
      final on = _decision == value;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: on ? AppColors.primarySoft : AppColors.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: on ? AppColors.primary : AppColors.borderStrong,
              width: on ? 1.5 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _decision = value),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Radio<EarlyStatus>(
                    value: value,
                    activeColor: AppColors.primary,
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: AppTextStyles.sans(
                              size: 14,
                              weight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          sub,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Text muted(String s) =>
        Text(s, style: AppTextStyles.sans(size: 12.5, color: AppColors.muted));

    return RadioGroup<EarlyStatus>(
      groupValue: _decision,
      onChanged: (v) => setState(() => _decision = v ?? _decision),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.inactive,
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                InitialsAvatar(
                  initials: emp.initials,
                  paletteIndex: emp.avatarIndex,
                  size: 40,
                  fontSize: 14,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.fmt('reviewHoursTitle', {'name': emp.firstName}),
                        style: AppTextStyles.sans(
                          size: 19,
                          weight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${Fmt.longDate(entry.clockInAt, app.lang)} · '
                        '${app.siteById(entry.siteId)?.name ?? ''}',
                        style: AppTextStyles.mono(
                          size: 11,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.card,
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  _kv(
                    t['scheduled'],
                    shift == null
                        ? '—'
                        : Fmt.timeRange(shift.startsAt, shift.endsAt),
                  ),
                  const SizedBox(height: 5),
                  _kv(
                    t['clockedAt'],
                    '${Fmt.time(entry.clockInAt)} · '
                    '${t.fmt('minEarly', {'n': early.inMinutes})}',
                    color: const Color(0xFF7A4A00),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(t['whichSchedule'].toUpperCase(), style: AppTextStyles.eyebrow()),
            const SizedBox(height: 8),
            option(
              EarlyStatus.approved,
              t.fmt('approveFrom', {'time': Fmt.time(entry.clockInAt)}),
              muted(t['approveFromSub']),
            ),
            option(
              EarlyStatus.kept,
              t.fmt('keepFrom', {'time': Fmt.time(shiftStart)}),
              muted(t['keepFromSub']),
            ),
            option(
              EarlyStatus.adjusted,
              t['otherTime'],
              _decision == EarlyStatus.adjusted && steps.isNotEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final s in steps)
                            ChoiceChip(
                              label: Text(
                                Fmt.time(s),
                                style: AppTextStyles.mono(size: 12),
                              ),
                              selected: s == custom,
                              selectedColor: AppColors.primarySoft,
                              onSelected: (_) => setState(() => _custom = s),
                            ),
                        ],
                      ),
                    )
                  : muted(t['otherTimeSub']),
            ),
            if (recorded != null) ...[
              const SizedBox(height: 4),
              Text(
                t.fmt('recordedHours', {
                  'h': app.hoursShort(recorded.isNegative ? Duration.zero : recorded),
                }),
                style: AppTextStyles.mono(size: 12, weight: FontWeight.w700),
              ),
            ],
            const SizedBox(height: 14),
            PrimaryButton(
              label: _saving ? '…' : t['confirmHours'],
              onPressed: _saving
                  ? null
                  : () async {
                      setState(() => _saving = true);
                      final ok = await app.reviewEarlyEntry(
                        entry.id,
                        _decision,
                        countedFrom: from,
                      );
                      if (!context.mounted) return;
                      if (ok) {
                        Navigator.of(context).pop();
                      } else {
                        setState(() => _saving = false);
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }

  Widget _kv(String k, String v, {Color color = AppColors.text}) => Row(
    children: [
      Expanded(
        child: Text(k, style: AppTextStyles.sans(size: 12.5, color: AppColors.muted)),
      ),
      Text(
        v,
        style: AppTextStyles.mono(size: 12.5, weight: FontWeight.w700, color: color),
      ),
    ],
  );
}
