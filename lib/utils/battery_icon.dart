import 'package:flutter/material.dart';

/// Picks a battery glyph that matches the actual level, instead of
/// always showing a full battery icon regardless of charge remaining.
/// Shared by the Dashboard header and the Control Panel so both read
/// the watch's battery the same way.
IconData batteryIconFor(int level) {
  if (level >= 95) return Icons.battery_full;
  if (level >= 80) return Icons.battery_6_bar;
  if (level >= 60) return Icons.battery_5_bar;
  if (level >= 45) return Icons.battery_4_bar;
  if (level >= 30) return Icons.battery_3_bar;
  if (level >= 15) return Icons.battery_2_bar;
  if (level > 0) return Icons.battery_1_bar;
  return Icons.battery_0_bar;
}
