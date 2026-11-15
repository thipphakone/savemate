import 'package:flutter/material.dart';

enum StatusBadgeTone { success, warning, danger, neutral }

Color statusBadgeColor(StatusBadgeTone tone) => switch (tone) {
  StatusBadgeTone.success => const Color(0xFF1B5E20),
  StatusBadgeTone.warning => const Color(0xFF7A4B00),
  StatusBadgeTone.danger => const Color(0xFFB71C1C),
  StatusBadgeTone.neutral => const Color(0xFF424242),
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
    return Semantics(
      label: 'Status: $label',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.30)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 5),
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: color, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
