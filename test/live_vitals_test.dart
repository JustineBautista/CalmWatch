import 'package:flutter_test/flutter_test.dart';
import 'package:calmwatch_app/models/models.dart';
import 'package:calmwatch_app/services/ble_protocol.dart';

void main() {
  watchStyleTests();
  watchControlsTests();
  group('WatchVitalsPayload.tryParse', () {
    test('parses a full 9-byte payload', () {
      // v1, stress 62, HR 96, HRV 30, GSR 1.50 uS (150 = 0x0096), motion high,
      // flags PPG+GSR+IMU, alert for 4 min.
      final p = WatchVitalsPayload.tryParse([1, 62, 96, 30, 0x96, 0x00, 2, 7, 4])!;
      expect(p.stressScore, 62);
      expect(p.heartRate, 96);
      expect(p.hrv, 30);
      expect(p.gsr, closeTo(1.5, 1e-9));
      expect(p.motion, MotionLevel.high);
      expect(p.ppgContact && p.gsrValid && p.motionValid, isTrue);
      expect(p.alertMinutes, 4);
    });

    test('reads the GSR high byte (little-endian)', () {
      final p = WatchVitalsPayload.tryParse([1, 0, 0, 0, 0x34, 0x12, 0, 0, 0])!;
      expect(p.gsr, closeTo(0x1234 / 100, 1e-9));
    });

    test('rejects short payloads and ignores extra bytes', () {
      expect(WatchVitalsPayload.tryParse([1, 2, 3]), isNull);
      expect(WatchVitalsPayload.tryParse([1, 10, 70, 40, 0, 0, 0, 0, 0, 99, 99]), isNotNull);
    });

    test('clamps out-of-range motion and stress values', () {
      final p = WatchVitalsPayload.tryParse([1, 250, 0, 0, 0, 0, 9, 0, 0])!;
      expect(p.stressScore, 100);
      expect(p.motion, MotionLevel.veryHigh);
    });
  });

  group('stressStateForScore', () {
    test('matches the firmware bands', () {
      expect(stressStateForScore(0), StressState.calm);
      expect(stressStateForScore(24), StressState.calm);
      expect(stressStateForScore(25), StressState.mild);
      expect(stressStateForScore(49), StressState.mild);
      expect(stressStateForScore(50), StressState.elevated);
      expect(stressStateForScore(74), StressState.elevated);
      expect(stressStateForScore(75), StressState.overwhelmed);
      expect(stressStateForScore(100), StressState.overwhelmed);
    });
  });
}

void watchStyleTests() {
  group('WatchStyle', () {
    test('encodes and parses back to the same style', () {
      const s = WatchStyle(
          theme: 4, clockStyle: 2, use24h: true, showHr: false, brightness: 75, accent: 6);
      expect(s.encode(), [1, 4, 2, 0x01, 75, 6]);
      expect(WatchStyle.tryParse(s.encode()), s);
    });

    test('rejects bad payloads', () {
      expect(WatchStyle.tryParse([1, 9, 0, 0, 50, 255]), isNull); // theme
      expect(WatchStyle.tryParse([1, 0, 5, 0, 50, 255]), isNull); // clock style
      expect(WatchStyle.tryParse([1, 0, 0, 0, 50, 9]), isNull); // accent
      expect(WatchStyle.tryParse([2, 0, 0, 0, 50, 255]), isNull); // version
      expect(WatchStyle.tryParse([1, 0, 0]), isNull); // too short
    });

    test('clamps brightness and keeps "theme default" accent', () {
      final s = WatchStyle.tryParse([1, 0, 0, 3, 250, 255])!;
      expect(s.brightness, 100);
      expect(s.accent, WatchStyle.accentThemeDefault);
      expect(s.use24h && s.showHr, isTrue);
    });
  });
}

void watchControlsTests() {
  group('WatchControls', () {
    test('encodes to 18 bytes and parses back', () {
      const c = WatchControls(
        flip: true,
        showBle: false,
        showDate: true,
        vibration: false,
        led: true,
        wakeMotion: true,
        showName: true,
        batteryMode: 2,
        mascot: 3,
        timeoutCode: 2,
        vibStrength: 40,
        ledBrightness: 20,
        sensitivity: 2,
        name: 'Emma',
      );
      final bytes = c.encode();
      expect(bytes.length, 18);
      expect(bytes.sublist(0, 8), [1, 0x01 | 0x04 | 0x10 | 0x20 | 0x40, 2, 3, 2, 40, 20, 2]);
      expect(bytes.sublist(8, 12), 'Emma'.codeUnits);
      expect(bytes.sublist(12), List.filled(6, 0));
      expect(WatchControls.tryParse(bytes), c);
    });

    test('keeps only printable ASCII and at most 10 characters', () {
      expect(WatchControls.cleanName('Zoë 😀 Chen-Smith!!'), 'Zo  Chen-S');
      expect(WatchControls.cleanName('Hi There!!!'), 'Hi There!!');
    });

    test('rejects bad payloads', () {
      final ok = const WatchControls().encode();
      expect(WatchControls.tryParse(ok), isNotNull);
      for (final (index, bad) in [(2, 4), (3, 5), (4, 4), (7, 3), (0, 2)]) {
        final b = [...ok]..[index] = bad;
        expect(WatchControls.tryParse(b), isNull, reason: 'byte $index = $bad');
      }
      expect(WatchControls.tryParse(ok.sublist(0, 17)), isNull);
    });

    test('clamps strength and brightness', () {
      final b = [...const WatchControls().encode()]
        ..[5] = 250
        ..[6] = 0;
      final c = WatchControls.tryParse(b)!;
      expect(c.vibStrength, 100);
      expect(c.ledBrightness, 5);
    });
  });
}
