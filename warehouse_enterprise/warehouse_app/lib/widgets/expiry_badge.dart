import 'package:flutter/material.dart';
import '../utils/date_calculator.dart';

class ExpiryBadge extends StatelessWidget {
  final String status;
  final int daysLeft;

  const ExpiryBadge({
    super.key,
    required this.status,
    required this.daysLeft,
  });

  @override
  Widget build(BuildContext context) {
    final (Color bgColor, String label) = switch (status) {
      'expired' => (const Color(0xFFE74C3C), DateCalculator.formatDaysLeft(daysLeft)),
      'near_expiry' => (const Color(0xFFF39C12), '临期($daysLeft天)'),
      _ => (const Color(0xFF27AE60), '正常'),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
