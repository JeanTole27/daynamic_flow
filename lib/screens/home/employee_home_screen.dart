import 'package:flutter/material.dart';

import '../../state/app_scope.dart';
import '../../i18n/formatters.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import '../../state/models.dart';
import '../../widgets/app_card.dart';
import '../../widgets/break_card.dart';
import '../../widgets/buttons.dart';
import '../../widgets/pulse_dot.dart';
import '../../widgets/section_label.dart';
import '../clock/clock_screen.dart';
import '../notifications/notifications_screen.dart';
import '../requests/request_sheets.dart';

class EmployeeHomeScreen extends StatelessWidget {
  const EmployeeHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.strings;
    final next = app.nextShift;
    final claimable = app.claimableSwaps.take(2).toList();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SectionLabel(app.todayLabel),
                      const SizedBox(height: 6),
                      Text(app.greeting, style: AppTextStyles.h1()),
                    ],
                  ),
                ),
                IconPillButton(
                  icon: Icons.notifications_none_rounded,
                  badge: app.hasUnreadNotifs,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const NotificationsScreen(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t['nextShift'].toUpperCase(),
                    style: AppTextStyles.eyebrow(
                      color: AppColors.onPrimary.withValues(alpha: 0.62),
                    ),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    next == null ? '—' : Fmt.time(next.startsAt),
                    style: AppTextStyles.mono(
                      size: 40,
                      weight: FontWeight.w700,
                      color: AppColors.onPrimary,
                      letterSpacing: -1.6,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    next == null
                        ? t['noUpcomingShift']
                        : '${t.fmt('untilTime', {'time': Fmt.time(next.endsAt)})} · '
                              '${app.me.roleFor(app.isEnglish)}',
                    style: AppTextStyles.sans(
                      size: 14.5,
                      weight: FontWeight.w600,
                      color: AppColors.onPrimary,
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.only(top: 14),
                    padding: const EdgeInsets.only(top: 13),
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: Color(0x3DFFFFFF)),
                      ),
                    ),
                    child: Row(
                      children: [
                        const PulseDot(),
                        const SizedBox(width: 7),
                        Text(
                          next == null ? '—' : app.nextShiftCountdown(next),
                          style: AppTextStyles.sans(
                            size: 12.5,
                            weight: FontWeight.w600,
                            color: AppColors.onPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            AppCard(
              radius: 22,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ClockScreen()),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          app.clockedIn ? t['clockCardOut'] : t['clockCardIn'],
                          style: AppTextStyles.sans(
                            size: 16,
                            weight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          app.clockCardSubtitle,
                          style: AppTextStyles.mono(
                            size: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.chevron_right,
                      color: AppColors.onPrimary,
                    ),
                  ),
                ],
              ),
            ),
            if (app.currentEntry case final entry?
                when entry.early != EarlyStatus.none) ...[
              const SizedBox(height: 10),
              EarlyNotice(entry: entry),
            ],
            if (app.clockedIn) ...[
              const SizedBox(height: 10),
              const BreakCard(),
            ],
            const SizedBox(height: 14),
            const _WeekSummary(),
            const SizedBox(height: 18),
            SectionLabel(t['thisWeek']),
            const SizedBox(height: 9),
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: i == 6 ? 0 : 5),
                      child: _DayPill(
                        label: app.dayLabels[i].substring(0, 2),
                        date: DateTime(
                          app.weekStart.year,
                          app.weekStart.month,
                          app.weekStart.day + i,
                        ).day,
                        active: app.myShiftWeekdays.contains(i),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: SecondaryButton(
                    label: t['requestDayOffBtn'],
                    onPressed: () => showDayOffSheet(context),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SecondaryButton(
                    label: t['notifyLateBtn'],
                    onPressed: app.lateNoticeShift == null
                        ? null
                        : () => showLateSheet(context),
                  ),
                ),
              ],
            ),
            if (app.myPendingRequests.isNotEmpty) ...[
              const SizedBox(height: 18),
              SectionLabel(t['myRequests']),
              const SizedBox(height: 8),
              for (final r in app.myPendingRequests) ...[
                _PendingCard(
                  color: AppColors.amber,
                  title: app.myRequestTitle(r),
                  subtitle: app.myRequestSubtitle(r),
                ),
                const SizedBox(height: 8),
              ],
            ],
            const SizedBox(height: 18),
            SectionLabel(t['pendingYou']),
            const SizedBox(height: 8),
            if (claimable.isEmpty)
              _PendingCard(
                color: AppColors.primary,
                title: app.loadingData ? t['loadingData'] : t['allClear'],
                subtitle: app.loadingData ? t['loadingDataSub'] : t['allClearSub'],
              )
            else
              for (final swap in claimable) ...[
                _PendingCard(
                  color: AppColors.amber,
                  title: app.swapTitle(swap),
                  subtitle: app.swapTimeLabel(swap),
                ),
                const SizedBox(height: 8),
              ],
          ],
        ),
      ),
    );
  }
}

class _DayPill extends StatelessWidget {
  const _DayPill({
    required this.label,
    required this.date,
    required this.active,
  });

  final String label;
  final int date;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: AppTextStyles.mono(
            size: 9,
            weight: FontWeight.w500,
            color: AppColors.muted,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 5),
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? AppColors.primary : Colors.transparent,
            border: active
                ? null
                : Border.all(
                    color: AppColors.borderStrong,
                    style: BorderStyle.solid,
                  ),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            '$date',
            style: AppTextStyles.mono(
              size: 11,
              weight: FontWeight.w700,
              color: active ? AppColors.onPrimary : AppColors.mutedDim,
            ),
          ),
        ),
      ],
    );
  }
}

class _PendingCard extends StatelessWidget {
  const _PendingCard({
    required this.color,
    required this.title,
    required this.subtitle,
  });

  final Color color;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      radius: 16,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 5,
            height: 32,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyles.sans(size: 13.5, weight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTextStyles.sans(size: 11.5, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Cómo va la semana: horas que cuentan, por aprobar y las que faltan.
class _WeekSummary extends StatelessWidget {
  const _WeekSummary();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.strings;
    final id = app.me.id;
    final scheduled = app.weekScheduledFor(id);
    final counted = app.weekCountedFor(id);
    final pending = app.weekPendingFor(id);
    final left = scheduled - counted;
    final ratio = scheduled.inMinutes == 0
        ? 0.0
        : (counted.inMinutes / scheduled.inMinutes).clamp(0.0, 1.0);

    Widget line(String label, String value, {Color color = AppColors.text}) =>
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: AppTextStyles.sans(size: 12.5, color: AppColors.muted),
                ),
              ),
              Text(
                value,
                style: AppTextStyles.mono(
                  size: 12.5,
                  weight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        );

    return AppCard(
      radius: 20,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          SizedBox(
            width: 84,
            height: 84,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: ratio,
                    strokeWidth: 9,
                    strokeCap: StrokeCap.round,
                    color: AppColors.primary,
                    backgroundColor: AppColors.cardAlt,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      app.hoursShort(counted).replaceAll(' h', ''),
                      style: AppTextStyles.mono(
                        size: 16,
                        weight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      t.fmt('ofHours', {'h': app.hoursShort(scheduled)}),
                      style: AppTextStyles.mono(
                        size: 9.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t['weekSummary'],
                  style: AppTextStyles.sans(size: 15, weight: FontWeight.w700),
                ),
                line(t['hoursCounted'], app.hoursShort(counted)),
                line(
                  t['hoursPending'],
                  app.hoursShort(pending),
                  color: pending > Duration.zero
                      ? const Color(0xFF7A4A00)
                      : AppColors.text,
                ),
                line(
                  t['hoursLeft'],
                  app.hoursShort(left.isNegative ? Duration.zero : left),
                ),
                line(t['periodHours'], app.me.hoursLabel),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
