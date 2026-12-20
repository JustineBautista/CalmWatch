import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import '../models/models.dart';

/// CalmWatch BLE Protocol v1.1
///
/// Shared constants matching the ESP32-S3 firmware GATT server.
/// See docs/ble_protocol_spec.md for the full specification.

// ── Service & Characteristic UUIDs ──────────────────────────────────

final calmWatchServiceUuid = Uuid.parse('6e400001-b5a3-f393-e0a9-e50e24dcca9e');

/// Write characteristic — app → watch screen command (1 byte).
final screenCommandCharUuid = Uuid.parse('6e400002-b5a3-f393-e0a9-e50e24dcca9e');

/// Notify characteristic — watch → app status updates (3 bytes).
final watchStatusCharUuid = Uuid.parse('6e400003-b5a3-f393-e0a9-e50e24dcca9e');

/// Read / write / notify characteristic — the watch's look: theme, clock
/// design, 12/24 h, heart-rate chip, brightness and accent colour (6 bytes).
/// Older firmware doesn't have it; the app then hides the style controls.
final watchStyleCharUuid = Uuid.parse('6e400005-b5a3-f393-e0a9-e50e24dcca9e');

/// Read / write / notify characteristic — hardware and display options: icons,
/// mascot, screen timeout, vibration strength, status light, alert
/// sensitivity, flip screen and the name shown on the face (18 bytes).
final watchControlsCharUuid = Uuid.parse('6e400006-b5a3-f393-e0a9-e50e24dcca9e');

/// Write-only characteristic — one-shot actions: 1 test vibration,
/// 2 test light, 3 wake the screen.
final watchActionCharUuid = Uuid.parse('6e400007-b5a3-f393-e0a9-e50e24dcca9e');

/// Notify characteristic (v1.1) — watch → app live vitals (9 bytes).
/// Older watches don't have it; the app treats that as "no live vitals".
final watchVitalsCharUuid = Uuid.parse('6e400004-b5a3-f393-e0a9-e50e24dcca9e');

// ── Timeouts ────────────────────────────────────────────────────────

/// How long to wait for the watch to ACK a screen command.
const commandAckTimeout = Duration(seconds: 2);

/// How long a single connection attempt may take before it counts as
/// timed out.
const connectTimeout = Duration(seconds: 10);

/// How long to scan before giving up.
const scanTimeout = Duration(seconds: 15);

/// Max reconnection attempts before surfacing failure.
const maxReconnectAttempts = 10;

/// Device name prefix used to filter BLE scan results.
const deviceNamePrefix = 'CalmWatch';

// ── Screen Commands ─────────────────────────────────────────────────

/// The display states the watch supports. Each maps to a single-byte
/// command written to [screenCommandCharUuid].
enum WatchScreen {
  statusHome(0x00, 'Status / Home', '🏠'),
  alertGreen(0x01, 'Alert — Green', '🟢'),
  alertYellow(0x02, 'Alert — Yellow', '🟡'),
  alertOrange(0x03, 'Alert — Orange', '🟠'),
  alertRed(0x04, 'Alert — Red', '🔴'),
  calmingAnimation(0x05, 'Calming Animation', '🐻'),
  batteryStatus(0x06, 'Battery Status', '🔋');

  final int code;
  final String label;
  final String icon;
  const WatchScreen(this.code, this.label, this.icon);

  /// Look up a [WatchScreen] from a raw byte, or `null` if unknown.
  static WatchScreen? fromCode(int code) {
    for (final screen in WatchScreen.values) {
      if (screen.code == code) return screen;
    }
    return null;
  }

  /// Whether this screen is one of the four alert states.
  bool get isAlert =>
      this == alertGreen ||
      this == alertYellow ||
      this == alertOrange ||
      this == alertRed;
}

// ── Watch Status Parsing ────────────────────────────────────────────

/// Parsed payload from the watch's notify characteristic (3 bytes).
class WatchStatusPayload {
  final WatchScreen? activeScreen;
  final int batteryLevel;
  final bool isCharging;
  final bool isAutoAlert;
  final bool sensorsOk;

  const WatchStatusPayload({
    required this.activeScreen,
    required this.batteryLevel,
    required this.isCharging,
    required this.isAutoAlert,
    required this.sensorsOk,
  });

  /// Parse a raw 3-byte BLE notification payload.
  factory WatchStatusPayload.fromBytes(List<int> bytes) {
    if (bytes.length < 3) {
      return const WatchStatusPayload(
        activeScreen: null,
        batteryLevel: 0,
        isCharging: false,
        isAutoAlert: false,
        sensorsOk: false,
      );
    }
    return WatchStatusPayload(
      activeScreen: WatchScreen.fromCode(bytes[0]),
      batteryLevel: bytes[1].clamp(0, 100),
      isCharging: (bytes[2] & 0x01) != 0,
      isAutoAlert: (bytes[2] & 0x02) != 0,
      sensorsOk: (bytes[2] & 0x04) != 0,
    );
  }

  @override
  String toString() =>
      'WatchStatus(screen=${activeScreen?.label}, battery=$batteryLevel%, '
      'charging=$isCharging, autoAlert=$isAutoAlert, sensors=$sensorsOk)';
}

// ── Live Vitals Parsing (v1.1) ──────────────────────────────────────

/// Parsed payload from the watch's vitals characteristic (9 bytes):
/// version, stress 0–100, HR bpm, HRV ms, GSR µS×100 (uint16 LE), motion
/// level 0–3, flags, minutes since the current auto-alert began.
class WatchVitalsPayload {
  final int stressScore;
  final int heartRate; // bpm, 0 = no reading
  final int hrv; // ms, 0 = no reading
  final double gsr; // µS
  final MotionLevel motion;
  final bool ppgContact;
  final bool gsrValid;
  final bool motionValid;
  final int alertMinutes;

  const WatchVitalsPayload({
    required this.stressScore,
    required this.heartRate,
    required this.hrv,
    required this.gsr,
    required this.motion,
    required this.ppgContact,
    required this.gsrValid,
    required this.motionValid,
    required this.alertMinutes,
  });

  /// Returns `null` for a payload that is too short to be trusted.
  /// Extra trailing bytes (from a newer firmware) are ignored.
  static WatchVitalsPayload? tryParse(List<int> bytes) {
    if (bytes.length < 9) return null;
    final gsrCenti = bytes[4] | (bytes[5] << 8);
    final motionIndex = bytes[6].clamp(0, MotionLevel.values.length - 1);
    return WatchVitalsPayload(
      stressScore: bytes[1].clamp(0, 100),
      heartRate: bytes[2],
      hrv: bytes[3],
      gsr: gsrCenti / 100.0,
      motion: MotionLevel.values[motionIndex],
      ppgContact: (bytes[7] & 0x01) != 0,
      gsrValid: (bytes[7] & 0x02) != 0,
      motionValid: (bytes[7] & 0x04) != 0,
      alertMinutes: bytes[8],
    );
  }

  @override
  String toString() =>
      'WatchVitals(stress=$stressScore, hr=$heartRate, hrv=$hrv, '
      'gsr=$gsr, motion=${motion.name}, alertMin=$alertMinutes)';
}

// ── Watch Style (theme / clock design) ──────────────────────────────

/// How the watch face looks. Encoded as 6 bytes:
/// version(1), theme 0–5, clock style 0–2, flags (bit0 = 24 h, bit1 = show
/// heart rate), brightness 10–100 %, accent 0–7 (255 = the theme's own).
class WatchStyle {
  static const int accentThemeDefault = 255;
  static const int themeCount = 6;
  static const int clockStyleCount = 3;
  static const int accentCount = 8;

  final int theme;
  final int clockStyle;
  final bool use24h;
  final bool showHr;
  final int brightness;
  final int accent;

  const WatchStyle({
    this.theme = 0,
    this.clockStyle = 0,
    this.use24h = false,
    this.showHr = true,
    this.brightness = 50,
    this.accent = accentThemeDefault,
  });

  WatchStyle copyWith({
    int? theme,
    int? clockStyle,
    bool? use24h,
    bool? showHr,
    int? brightness,
    int? accent,
  }) =>
      WatchStyle(
        theme: theme ?? this.theme,
        clockStyle: clockStyle ?? this.clockStyle,
        use24h: use24h ?? this.use24h,
        showHr: showHr ?? this.showHr,
        brightness: brightness ?? this.brightness,
        accent: accent ?? this.accent,
      );

  List<int> encode() => [
        1,
        theme,
        clockStyle,
        (use24h ? 0x01 : 0) | (showHr ? 0x02 : 0),
        brightness.clamp(10, 100),
        accent,
      ];

  /// Returns `null` for a payload that is too short, from a different
  /// version, or out of range.
  static WatchStyle? tryParse(List<int> b) {
    if (b.length < 6 || b[0] != 1) return null;
    if (b[1] >= themeCount || b[2] >= clockStyleCount) return null;
    if (b[5] >= accentCount && b[5] != accentThemeDefault) return null;
    return WatchStyle(
      theme: b[1],
      clockStyle: b[2],
      use24h: (b[3] & 0x01) != 0,
      showHr: (b[3] & 0x02) != 0,
      brightness: b[4].clamp(10, 100),
      accent: b[5],
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WatchStyle &&
      other.theme == theme &&
      other.clockStyle == clockStyle &&
      other.use24h == use24h &&
      other.showHr == showHr &&
      other.brightness == brightness &&
      other.accent == accent;

  @override
  int get hashCode =>
      Object.hash(theme, clockStyle, use24h, showHr, brightness, accent);
}

// ── Watch Controls (icons, display, vibration, light) ───────────────

/// Hardware and display options, encoded as 18 bytes:
/// version(1), flags, battery display 0–3, mascot 0–4, screen timeout 0–3,
/// vibration strength 10–100, light brightness 5–100, alert sensitivity 0–2,
/// then the name (10 ASCII bytes, zero padded).
class WatchControls {
  static const int nameMax = 10;
  static const int mascotCount = 5;

  final bool flip;
  final bool showBle;
  final bool showDate;
  final bool vibration;
  final bool led;
  final bool wakeMotion;
  final bool showName;
  final int batteryMode;
  final int mascot;
  final int timeoutCode;
  final int vibStrength;
  final int ledBrightness;
  final int sensitivity;
  final String name;

  const WatchControls({
    this.flip = false,
    this.showBle = true,
    this.showDate = true,
    this.vibration = true,
    this.led = false,
    this.wakeMotion = false,
    this.showName = false,
    this.batteryMode = 0,
    this.mascot = 0,
    this.timeoutCode = 0,
    this.vibStrength = 70,
    this.ledBrightness = 30,
    this.sensitivity = 1,
    this.name = '',
  });

  /// Keeps only printable ASCII (the watch's font can't show anything else)
  /// and cuts the name to [nameMax] characters.
  static String cleanName(String raw) {
    final kept = raw.runes.where((r) => r >= 0x20 && r <= 0x7E);
    final text = String.fromCharCodes(kept);
    return text.length > nameMax ? text.substring(0, nameMax) : text;
  }

  WatchControls copyWith({
    bool? flip,
    bool? showBle,
    bool? showDate,
    bool? vibration,
    bool? led,
    bool? wakeMotion,
    bool? showName,
    int? batteryMode,
    int? mascot,
    int? timeoutCode,
    int? vibStrength,
    int? ledBrightness,
    int? sensitivity,
    String? name,
  }) =>
      WatchControls(
        flip: flip ?? this.flip,
        showBle: showBle ?? this.showBle,
        showDate: showDate ?? this.showDate,
        vibration: vibration ?? this.vibration,
        led: led ?? this.led,
        wakeMotion: wakeMotion ?? this.wakeMotion,
        showName: showName ?? this.showName,
        batteryMode: batteryMode ?? this.batteryMode,
        mascot: mascot ?? this.mascot,
        timeoutCode: timeoutCode ?? this.timeoutCode,
        vibStrength: vibStrength ?? this.vibStrength,
        ledBrightness: ledBrightness ?? this.ledBrightness,
        sensitivity: sensitivity ?? this.sensitivity,
        name: name == null ? this.name : cleanName(name),
      );

  List<int> encode() {
    final flags = (flip ? 0x01 : 0) |
        (showBle ? 0x02 : 0) |
        (showDate ? 0x04 : 0) |
        (vibration ? 0x08 : 0) |
        (led ? 0x10 : 0) |
        (wakeMotion ? 0x20 : 0) |
        (showName ? 0x40 : 0);
    final bytes = <int>[
      1,
      flags,
      batteryMode,
      mascot,
      timeoutCode,
      vibStrength.clamp(10, 100),
      ledBrightness.clamp(5, 100),
      sensitivity,
    ];
    final nameBytes = cleanName(name).codeUnits;
    for (int i = 0; i < nameMax; i++) {
      bytes.add(i < nameBytes.length ? nameBytes[i] : 0);
    }
    return bytes;
  }

  /// Returns `null` for a payload that is too short, from a different
  /// version, or out of range.
  static WatchControls? tryParse(List<int> b) {
    if (b.length < 18 || b[0] != 1) return null;
    if (b[2] > 3 || b[3] >= mascotCount || b[4] > 3 || b[7] > 2) return null;
    final chars = <int>[];
    for (int i = 0; i < nameMax; i++) {
      final c = b[8 + i];
      if (c == 0) break;
      if (c >= 0x20 && c <= 0x7E) chars.add(c);
    }
    final f = b[1];
    return WatchControls(
      flip: (f & 0x01) != 0,
      showBle: (f & 0x02) != 0,
      showDate: (f & 0x04) != 0,
      vibration: (f & 0x08) != 0,
      led: (f & 0x10) != 0,
      wakeMotion: (f & 0x20) != 0,
      showName: (f & 0x40) != 0,
      batteryMode: b[2],
      mascot: b[3],
      timeoutCode: b[4],
      vibStrength: b[5].clamp(10, 100),
      ledBrightness: b[6].clamp(5, 100),
      sensitivity: b[7],
      name: String.fromCharCodes(chars),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WatchControls &&
      other.flip == flip &&
      other.showBle == showBle &&
      other.showDate == showDate &&
      other.vibration == vibration &&
      other.led == led &&
      other.wakeMotion == wakeMotion &&
      other.showName == showName &&
      other.batteryMode == batteryMode &&
      other.mascot == mascot &&
      other.timeoutCode == timeoutCode &&
      other.vibStrength == vibStrength &&
      other.ledBrightness == ledBrightness &&
      other.sensitivity == sensitivity &&
      other.name == name;

  @override
  int get hashCode => Object.hash(flip, showBle, showDate, vibration, led, wakeMotion,
      showName, batteryMode, mascot, timeoutCode, vibStrength, ledBrightness,
      sensitivity, name);
}
