import 'package:flutter/material.dart';

/// Colour themes for the watch face. These mirror the table in the firmware
/// (THEMES / ACCENTS in CalmWatch_Firmware.ino) so the phone preview matches
/// what the watch shows. Alert colours (green/yellow/orange/coral) are fixed
/// on the watch and are not part of a theme.
class WatchThemeDef {
  final String name;
  final Color bg;
  final Color chip;
  final Color muted;
  final Color time;
  final Color accent;
  const WatchThemeDef(this.name, this.bg, this.chip, this.muted, this.time, this.accent);
}

const List<WatchThemeDef> watchThemes = [
  WatchThemeDef('Night', Color.fromARGB(255, 15, 22, 38), Color.fromARGB(255, 27, 39, 64),
      Color.fromARGB(255, 141, 151, 173), Color.fromARGB(255, 255, 255, 255), Color.fromARGB(255, 95, 208, 138)),
  WatchThemeDef('Ocean', Color.fromARGB(255, 8, 28, 43), Color.fromARGB(255, 16, 52, 74),
      Color.fromARGB(255, 128, 170, 194), Color.fromARGB(255, 224, 247, 255), Color.fromARGB(255, 64, 201, 224)),
  WatchThemeDef('Sunset', Color.fromARGB(255, 38, 18, 30), Color.fromARGB(255, 66, 32, 48),
      Color.fromARGB(255, 196, 150, 160), Color.fromARGB(255, 255, 240, 226), Color.fromARGB(255, 255, 170, 120)),
  WatchThemeDef('Forest', Color.fromARGB(255, 12, 32, 24), Color.fromARGB(255, 22, 56, 42),
      Color.fromARGB(255, 140, 176, 156), Color.fromARGB(255, 236, 250, 238), Color.fromARGB(255, 128, 210, 120)),
  WatchThemeDef('Lavender', Color.fromARGB(255, 28, 22, 48), Color.fromARGB(255, 48, 38, 82),
      Color.fromARGB(255, 166, 156, 200), Color.fromARGB(255, 246, 240, 255), Color.fromARGB(255, 176, 150, 255)),
  WatchThemeDef('Mono', Color.fromARGB(255, 18, 18, 20), Color.fromARGB(255, 36, 36, 40),
      Color.fromARGB(255, 150, 150, 156), Color.fromARGB(255, 235, 235, 235), Color.fromARGB(255, 170, 170, 176)),
];

class WatchAccentDef {
  final String name;
  final Color color;
  const WatchAccentDef(this.name, this.color);
}

/// Accent choices. No red / yellow / orange on purpose: those mean "alert".
const List<WatchAccentDef> watchAccents = [
  WatchAccentDef('Mint', Color.fromARGB(255, 95, 208, 138)),
  WatchAccentDef('Sky', Color.fromARGB(255, 64, 201, 224)),
  WatchAccentDef('Blue', Color.fromARGB(255, 109, 182, 255)),
  WatchAccentDef('Lavender', Color.fromARGB(255, 176, 150, 255)),
  WatchAccentDef('Pink', Color.fromARGB(255, 244, 140, 190)),
  WatchAccentDef('Peach', Color.fromARGB(255, 255, 190, 150)),
  WatchAccentDef('Lime', Color.fromARGB(255, 190, 225, 100)),
  WatchAccentDef('Silver', Color.fromARGB(255, 200, 205, 215)),
];

const List<String> watchClockStyles = ['Classic', 'Stacked', 'Mascot'];

const List<String> watchMascots = ['Bear', 'Cat', 'Bunny', 'Star', 'Moon'];
const List<String> watchBatteryModes = ['Icon + %', 'Icon', 'Percent', 'Hidden'];
const List<String> watchTimeouts = ['Never', '15 s', '30 s', '60 s'];
const List<String> watchSensitivities = ['Low', 'Normal', 'High'];
