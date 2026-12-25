import 'package:flutter/material.dart';

enum StatusBadgeTone { success, warning, danger, neutral }

Color statusBadgeColor(StatusBadgeTone tone) => switch (tone) {
  StatusBadgeTone.success => const Color(0xFF166534),
  StatusBadgeTone.warning => const Color(0xFF92400E),
  StatusBadgeTone.danger => const Color(0xFF991B1B),
  StatusBadgeTone.neutral => const Color(0xFF334155),
};

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    required this.label,
    required this.icon,
    required this.color,
    super.key,
  });

  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? Color.lerp(color, Colors.white, 0.45)! : color;
    return Semantics(
      label: 'Status: $label',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fg.withValues(alpha: isDark ? 0.16 : 0.10),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: fg.withValues(alpha: isDark ? 0.35 : 0.24)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: fg, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
