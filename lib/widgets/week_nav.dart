import 'package:flutter/material.dart';

import '../state/app_scope.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Rango de la semana mirada en Turnos con flechas para ir a la anterior o
/// la siguiente, y "Esta semana" para volver cuando se está en otra.
class WeekNav extends StatelessWidget {
  const WeekNav({super.key, this.size = 24});

  /// Tamaño del texto del rango.
  final double size;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.strings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _Arrow(
              icon: Icons.chevron_left,
              tooltip: t['prevWeek'],
              onTap: () => app.changeViewWeek(-1),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                app.viewWeekRangeLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.sans(
                  size: size,
                  weight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
            ),
            const SizedBox(width: 6),
            _Arrow(
              icon: Icons.chevron_right,
              tooltip: t['nextWeek'],
              onTap: () => app.changeViewWeek(1),
            ),
          ],
        ),
        if (!app.viewingCurrentWeek) ...[
          const SizedBox(height: 6),
          InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: app.goToCurrentWeek,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.today_outlined,
                    size: 14,
                    color: AppColors.primaryText,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    t['backToThisWeek'],
                    style: AppTextStyles.sans(
                      size: 12,
                      weight: FontWeight.w600,
                      color: AppColors.primaryText,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: AppColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: SizedBox(
            width: 32,
            height: 32,
            child: Icon(icon, color: AppColors.muted, size: 20),
          ),
        ),
      ),
    );
  }
}
