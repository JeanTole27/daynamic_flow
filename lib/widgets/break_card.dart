import 'dart:async';

import 'package:flutter/material.dart';

import '../i18n/formatters.dart';
import '../state/app_scope.dart';
import '../state/app_state.dart';
import '../state/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Break del turno: el empleado elige cuándo tomarlo. Muestra el botón,
/// la cuenta atrás mientras dura y el resumen cuando ya lo tomó.
class BreakCard extends StatefulWidget {
  const BreakCard({super.key});

  @override
  State<BreakCard> createState() => _BreakCardState();
}

class _BreakCardState extends State<BreakCard> {
  Timer? _ticker;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _syncTicker(bool running) {
    if (running && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!running && _ticker != null) {
      _ticker!.cancel();
      _ticker = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.strings;
    if (!app.clockedIn) {
      _syncTicker(false);
      return const SizedBox.shrink();
    }
    _syncTicker(app.onBreak);

    if (app.onBreak) {
      final left = app.breakRemaining;
      final over = left.isNegative;
      final progress =
          1 - left.inSeconds / AppState.breakLength.inSeconds;
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFBEBCB),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t['onBreak'].toUpperCase(),
              style: AppTextStyles.eyebrow(color: const Color(0xFF7A4A00)),
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  _mmss(left),
                  style: AppTextStyles.mono(
                    size: 40,
                    weight: FontWeight.w700,
                    letterSpacing: -1.2,
                    color: over ? AppColors.red : const Color(0xFF7A4A00),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    over
                        ? t['breakOverLabel']
                        : t.fmt('breakEndsAt', {
                            'time': Fmt.time(app.breakEndsAt!),
                          }),
                    style: AppTextStyles.sans(
                      size: 13,
                      color: const Color(0xFF5C3800),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: LinearProgressIndicator(
                value: progress.clamp(0.0, 1.0),
                minHeight: 6,
                color: AppColors.amber,
                backgroundColor: AppColors.amber.withValues(alpha: 0.2),
              ),
            ),
            const SizedBox(height: 12),
            _Button(
              label: t['endBreak'],
              color: AppColors.primary,
              textColor: AppColors.onPrimary,
              onPressed: app.clockBusy ? null : app.endBreak,
            ),
          ],
        ),
      );
    }

    if (app.breakUsed) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.card,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            const Icon(Icons.pause_rounded, size: 20, color: AppColors.muted),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                t.fmt('breakTakenLabel', {
                  'n': app.breakTakenToday.inMinutes,
                }),
                style: AppTextStyles.sans(size: 13.5, color: AppColors.muted),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.pause_rounded,
                  color: AppColors.primaryText,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t['breakTitle'],
                      style: AppTextStyles.sans(
                        size: 15,
                        weight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      t['breakYouChoose'],
                      style: AppTextStyles.sans(
                        size: 12.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _Button(
            label: t['startBreak'],
            icon: Icons.pause_rounded,
            color: AppColors.primary,
            textColor: AppColors.onPrimary,
            onPressed: app.clockBusy || !app.canStartBreak
                ? null
                : app.startBreak,
          ),
          const SizedBox(height: 8),
          Text(
            t['breakHint'],
            style: AppTextStyles.sans(size: 12, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  static String _mmss(Duration d) {
    final s = d.inSeconds.abs();
    final txt =
        '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
    return d.isNegative ? '+$txt' : txt;
  }
}

class _Button extends StatelessWidget {
  const _Button({
    required this.label,
    required this.color,
    required this.textColor,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final Color color;
  final Color textColor;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: icon == null
            ? const SizedBox.shrink()
            : Icon(icon, size: 18, color: textColor),
        label: Text(
          label,
          style: AppTextStyles.sans(
            size: 15,
            weight: FontWeight.w700,
            color: textColor,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          disabledBackgroundColor: AppColors.cardAlt,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }
}

/// Aviso al empleado sobre su entrada anticipada y la decisión del gerente.
class EarlyNotice extends StatelessWidget {
  const EarlyNotice({super.key, required this.entry});

  final TimeEntry entry;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.strings;
    final (Color bg, Color fg, String text) = switch (entry.early) {
      EarlyStatus.none => (Colors.transparent, AppColors.text, ''),
      EarlyStatus.pending => (
        const Color(0xFFFBEBCB),
        const Color(0xFF5C3800),
        t.fmt('earlyPendingNotice', {
          'n': app.earlyDuration(entry).inMinutes,
        }),
      ),
      EarlyStatus.approved => (
        AppColors.primarySoft,
        const Color(0xFF0B4F26),
        t.fmt('earlyApprovedNotice', {'time': Fmt.time(entry.clockInAt)}),
      ),
      EarlyStatus.kept => (
        AppColors.card,
        AppColors.muted,
        t.fmt('earlyKeptNotice', {'time': Fmt.time(app.countStart(entry))}),
      ),
      EarlyStatus.adjusted => (
        AppColors.primarySoft,
        const Color(0xFF0B4F26),
        t.fmt('earlyAdjustedNotice', {'time': Fmt.time(app.countStart(entry))}),
      ),
    };
    if (text.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        text,
        style: AppTextStyles.sans(size: 12.5, color: fg, height: 1.4),
      ),
    );
  }
}
