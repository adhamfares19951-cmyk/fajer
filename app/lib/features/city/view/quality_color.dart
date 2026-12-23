import 'package:flutter/material.dart';

/// Colour of a gear or material quality, grey to red.
Color qualityColor(String quality) => switch (quality) {
      'green' => const Color(0xFF4CAF50),
      'blue' => const Color(0xFF42A5F5),
      'purple' => const Color(0xFFAB47BC),
      'gold' => const Color(0xFFFFB300),
      'red' => const Color(0xFFE53935),
      _ => const Color(0xFF90A4AE),
    };

/// Gem grades 1–5 wear the same colours.
Color gradeColor(int grade) => qualityColor(
    const ['grey', 'green', 'blue', 'purple', 'gold'][(grade - 1).clamp(0, 4)]);
