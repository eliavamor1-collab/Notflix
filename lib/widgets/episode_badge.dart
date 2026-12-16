import 'package:flutter/material.dart';

/// Small label shown over artwork of episodic titles ("פרק 3").
///
/// Kept in one place so cards, the billboard and the details sheet all look
/// identical and RTL-safe.
class EpisodeBadge extends StatelessWidget {
  const EpisodeBadge({super.key, required this.label, this.fontSize = 10.5});

  final String label;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: Colors.white,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          height: 1.1,
        ),
      ),
    );
  }
}
