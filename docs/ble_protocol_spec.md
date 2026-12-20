# CalmWatch BLE Protocol Specification v1.1

This document defines the Bluetooth Low Energy (BLE) communication protocol between the **CalmWatch** wearable device (ESP32-S3-LCD-1.47B hardware platform) and the **CalmWatch Companion App** (Flutter). It serves as the authoritative interface contract for both firmware engineers and mobile application developers.

---

## 1. Overview

CalmWatch uses BLE (Bluetooth 5.0 Low Energy) to provide reliable, low-latency communication between the ESP32-S3 wrist wearable and the Flutter mobile companion application.

### Roles & Topology

| Parameter | Wearable Firmware | Companion App |
|:---|:---|:---|
| **Platform** | Waveshare ESP32-S3-LCD-1.47B | Flutter (iOS & Android) |
| **BLE Role** | GATT Server (Peripheral) | GATT Client (Central) |
| **Max Concurrent Centrals** | 1 (Point-to-point connection) | 1 Active Watch |
| **Default ATT MTU** | 23 bytes (Standard LE minimum) | Negotiates up to 512 bytes |
| **Connection Security** | "Just Works" LE legacy / SC pairing | OS-managed bonding |

```mermaid
flowchart LR
    subgraph Central ["Flutter Mobile App (GATT Client)"]
        UI["User Interface"]
        SM["BLE State Manager"]
    end

    subgraph Peripheral ["ESP32-S3-LCD-1.47B (GATT Server)"]
        GATT["GATT Server"]
        Disp["ST7789 Display Controller"]
        Sensors["Biometric Sensors (GSR / PPG)"]
        PMU["Power & Battery Monitor"]
    end

    SM -- "Screen Command (Write)" --> GATT
    GATT -- "Status Notification (Notify)" --> SM
    GATT --> Disp
    Sensors --> GATT
    PMU --> GATT
```

---

## 2. Device Advertising

The watch broadcasts advertising packets when disconnected to allow the companion app to discover and pair with it.

### 2.1 Advertising Data Structure

- **Advertising Mode**: Connectable Undirected (`ADV_IND`)
- **Advertising Interval**: 100 ms (Fast connection phase during discovery) switching to 500 ms (Power-save phase after 60 seconds of disconnection)
- **TX Power**: +3 dBm nominal

#### Primary Advertising Packet (Payload <= 31 bytes)
| Field | Type Code | Length | Value / Content | Description |
|:---|:---|:---|:---|:---|
| **Flags** | `0x01` | 3 bytes | `0x06` | LE General Discoverable Mode, BR/EDR Not Supported |
| **Complete Local Name** | `0x09` | 15 bytes | `CalmWatch-XXXX` | ASCII string where `XXXX` is the uppercase last 4 hexadecimal characters of the device's factory BLE MAC address |

> **Example**: If device MAC is `E4:65:B8:4C:1A:F2`, the Local Name is `CalmWatch-1AF2`.

#### Scan Response Packet (Payload <= 31 bytes)
| Field | Type Code | Length | Value / Content | Description |
|:---|:---|:---|:---|:---|
| **128-bit Service UUIDs** | `0x07` (Complete) | 17 bytes | `6e400001-b5a3-f393-e0a9-e50e24dcca9e` | CalmWatch Primary Service UUID |
| **TX Power Level** | `0x0A` | 3 bytes | `0x03` | +3 dBm |

### 2.2 Advertising Lifecycle
- The watch **MUST** resume advertising immediately whenever an active connection terminates (abrupt disconnect, graceful disconnect, or link loss).
- While connected, the watch **MUST** stop advertising to conserve power and prevent secondary central bindings.

---

## 3. Service & Characteristics

All CalmWatch services and characteristics use 128-bit UUIDs based on the following custom base UUID:

```text
Primary Service Base UUID: 6e400001-b5a3-f393-e0a9-e50e24dcca9e
```

### Summary Table

| Entity | UUID | Properties | Payload Size | Direction |
|:---|:---|:---|:---|:---|
| **Primary Service** | `6e400001-b5a3-f393-e0a9-e50e24dcca9e` | — | — | — |
| **Screen Command** | `6e400002-b5a3-f393-e0a9-e50e24dcca9e` | Write, Write Without Response | 1 byte | App -> Watch |
| **Watch Status** | `6e400003-b5a3-f393-e0a9-e50e24dcca9e` | Notify, Read (v1.1) | 3 bytes | Watch -> App |
| **Vitals** *(v1.1)* | `6e400004-b5a3-f393-e0a9-e50e24dcca9e` | Notify, Read | 9 bytes | Watch -> App |
| **CCCD** | `00002902-0000-1000-8000-00805f9b34fb` | Read, Write | 2 bytes | App -> Watch |

---

### 3.1 Screen Command Characteristic (Write)

- **UUID**: `6e400002-b5a3-f393-e0a9-e50e24dcca9e`
- **Properties**: `WRITE`, `WRITE WITHOUT RESPONSE`
- **Payload**: Exactly 1 byte representing the screen ID to display.

#### Command Byte Definition Table

| Byte (Hex) | Byte (Dec) | Screen Identifier | Display Description & Visual Behavior |
|:---:|:---:|:---|:---|
| `0x00` | 0 | **Status / Home** | Default watchface showing current time, heart rate, skin conductance, battery gauge, and link status. |
| `0x01` | 1 | **Alert GREEN** | Full-screen calm indicator. Soft green palette (#4CAF50), baseline metrics, reassuring checkmark or badge. |
| `0x02` | 2 | **Alert YELLOW** | Mild stress / elevation indicator. Soft amber palette (#FFC107), prompts awareness and gentle breathing. |
| `0x03` | 3 | **Alert ORANGE** | Moderate-to-high stress alert. Orange palette (#FF9800), prompt for quiet room or sensory break. |
| `0x04` | 4 | **Alert RED** | High stress / crisis / sensory overload indicator. Red palette (#F44336), immediate intervention cue. |
| `0x05` | 5 | **Calming Animation** | Full-screen calming intervention. Animated breathing bear mascot for the "Quiet Signal" biofeedback pacing. |
| `0x06` | 6 | **Battery Status** | Diagnostic screen displaying accurate battery %, charging state, estimated run-time, and firmware build. |

> **Firmware Rule**: If the watch receives an unknown or out-of-range byte (e.g., `0x07` - `0xFF`), it **MUST** reject the command, maintain its current screen, and emit a status notification reflecting the unchanged state.

---

### 3.2 Watch Status Characteristic (Notify)

- **UUID**: `6e400003-b5a3-f393-e0a9-e50e24dcca9e`
- **Properties**: `NOTIFY`
- **CCCD UUID**: `00002902-0000-1000-8000-00805f9b34fb` (Client Characteristic Configuration Descriptor)
- **Payload Size**: Exactly 3 bytes.

#### Payload Structure

```text
 Byte 0             Byte 1             Byte 2
+------------------+------------------+------------------+
|  Active Screen   |  Battery Level   |   Status Flags   |
|   (0x00 - 0x06)  |    (0 - 100%)    |    (Bitfield)    |
+------------------+------------------+------------------+
```

#### Byte 0: Active Screen
Indicates the screen currently rendered on the LCD panel. Uses the exact screen identifiers listed in the Screen Command table (`0x00` through `0x06`).

#### Byte 1: Battery Level
Unsigned 8-bit integer representing remaining battery capacity:
- Range: `0x00` (0%) to `0x64` (100%).
- Values greater than `100` (`0x64`) are invalid and should be clamped by the companion app.

#### Byte 2: Status Flags Bitfield

```text
Bit 7       Bit 6       Bit 5       Bit 4       Bit 3       Bit 2       Bit 1       Bit 0
+-----------+-----------+-----------+-----------+-----------+-----------+-----------+-----------+
| Reserved  | Reserved  | Reserved  | Reserved  | Reserved  | SensorsOK | AutoAlert | Charging  |
+-----------+-----------+-----------+-----------+-----------+-----------+-----------+-----------+
```

| Bit Position | Mask | Flag Name | Logic '0' | Logic '1' |
|:---:|:---:|:---|:---|:---|
| **Bit 0** | `0x01` | `CHARGING` | Running on battery power | Device plugged into USB / charging active |
| **Bit 1** | `0x02` | `AUTO_ALERT_ACTIVE` | Manual screen mode (app-commanded or default) | Watch firmware autonomously triggered current alert |
| **Bit 2** | `0x04` | `SENSORS_OK` | Sensor read error / lead-off / I2C bus fault | All sensors (PPG, GSR, IMU) operating nominally |
| **Bits 3–7** | `0xF8` | `RESERVED` | Always set to `0` by firmware | Reserved for future protocol versions |

#### Notification Emission Triggers
The watch emits a 3-byte notification packet under any of the following conditions:
1. **Command ACK**: Immediately upon completing a screen switch requested by the app via `Screen Command`.
2. **Autonomous Alert Transition**: When the internal stress engine activates or clears an auto-alert.
3. **Hardware State Change**:
   - Charger connected or disconnected (`Bit 0` toggled).
   - Sensor fault or recovery detected (`Bit 2` toggled).
   - Battery level changes by 1% or more.
4. **Heartbeat**: Every **30 seconds** continuously, ensuring connection liveness and synchronizing battery/sensor metrics even when idle.

---

### 3.3 Vitals Characteristic (Notify + Read) — added in v1.1

Streams the watch's live sensor-fusion result so the companion app can show
real readings. It is **optional for the app**: a v1.0 app that never
subscribes keeps working unchanged, and a v1.1 app must tolerate a v1.0
watch that lacks this characteristic (treat "not found" as "no live vitals").

**Cadence:** every 2 s while the app is subscribed, plus one immediate push
when the app subscribes.

| Byte | Field | Format | Semantics |
|:---:|:---|:---|:---|
| **0** | Payload version | `uint8` | `1` |
| **1** | Stress score | `uint8` | `0`–`100`. 0–24 calm, 25–49 mild, 50–74 elevated, 75+ overwhelmed |
| **2** | Heart rate | `uint8` | bpm; `0` = no reading |
| **3** | HRV (SDNN) | `uint8` | ms, clamped to 255; `0` = no reading |
| **4–5** | GSR | `uint16` LE | micro-siemens x 100 (e.g. `150` = 1.50 µS) |
| **6** | Motion level | `uint8` | `0` low, `1` moderate, `2` high, `3` very high |
| **7** | Flags | `uint8` | Bit 0: PPG skin contact · Bit 1: GSR valid · Bit 2: IMU responding |
| **8** | Alert minutes | `uint8` | Minutes since the current auto-alert began (`0` = none), max 255 |

Bytes beyond index 8 may be appended in later versions; parsers must ignore them.

### 3.4 Instant Resync on Subscribe — added in v1.1

When the app enables notifications on the Watch Status or Vitals
characteristic, the watch immediately pushes the current Watch Status and
Vitals values (it no longer waits for a change or the 30 s heartbeat). Both
characteristics are also **Readable**, so the app can fetch state on demand.

---

## 4. Command-ACK Protocol

To guarantee reliable operation without requiring heavy multi-packet transaction overhead, the protocol uses an asynchronous notification ACK pattern.

### 4.1 Protocol Flow

```mermaid
sequenceDiagram
    autonumber
    participant App as Flutter Companion App
    participant Watch as ESP32-S3 Watch Firmware

    Note over App,Watch: Connection established, CCCD enabled for 6e400003
    App->>Watch: WRITE 0x05 to Screen Command (Request Calming Animation)
    Watch->>Watch: Render Calming Animation on ST7789 LCD
    Watch-->>App: NOTIFY [0x05, 0x58, 0x04] via Watch Status (ACK)
    Note over App: App confirms screen switch to 0x05 within 2s deadline
```

### 4.2 Timing Rules & Timeout Semantics

1. **Acknowledge Window ($T_{ack}$)**:
   - When the app writes to `Screen Command`, it starts a **2.0-second countdown timer**.
   - The watch **MUST** process the command and send a `Watch Status` notification containing `Byte 0 == RequestedScreenCode` within $T_{ack} \le 2.0\text{ s}$.
2. **Success Criterion**:
   - The command is confirmed successful when a notification arrives within 2.0 seconds with `Byte 0` matching the sent byte.
3. **Failure Criterion & Recovery**:
   - If the 2.0-second timer expires before a matching notification is received, the app marks the command as **FAILED**.
   - The app UI surfaces a transient warning (e.g. "Device did not respond") and refreshes its displayed state against the last known confirmed status.
   - The app may retry the write once after a 250 ms backoff.
4. **Unsolicited Notifications**:
   - Notifications received outside an active command window are processed as status updates or autonomous alert changes.

---

## 5. Auto-Alert Priority & Arbitration

The watch houses on-device real-time stress detection algorithms based on Galvanic Skin Response (GSR) and Photoplethysmography (PPG) heart-rate variability.

### 5.1 Priority Hierarchy

Autonomous watch-detected stress events supersede app-initiated screen commands to safeguard the wearer.

$$\textbf{Auto-Alert Screen} \quad \succ \quad \textbf{App Manual Selection} \quad \succ \quad \textbf{Default Home Screen}$$

### 5.2 Auto-Alert Lifecycle & Sequence

```mermaid
sequenceDiagram
    autonumber
    participant App as Flutter Companion App
    participant Watch as ESP32-S3 Watch Firmware

    Note over App,Watch: Wearer is currently on Manual Alert GREEN (0x01)
    App->>Watch: WRITE 0x01
    Watch-->>App: NOTIFY [0x01, 0x55, 0x04] (auto-alert bit = 0)

    Note over Watch: On-device sensor algorithm detects acute stress spike
    Watch->>Watch: Override display to Alert RED (0x04)
    Watch-->>App: NOTIFY [0x04, 0x55, 0x06] (auto-alert bit = 1)
    Note over App: App detects Bit 1 = 1. Stores 0x01 as cached manual screen.
    Note over App: App locks manual screen switcher, displays crisis intervention.

    Note over Watch: Biometric readings return to baseline after 3 minutes
    Watch->>Watch: Clear auto-alert condition
    Watch-->>App: NOTIFY [0x00, 0x54, 0x04] (auto-alert bit = 0, default home)
    Note over App: App detects Bit 1 cleared. Restores cached manual screen.
    App->>Watch: WRITE 0x01 (Restore previous manual selection)
    Watch-->>App: NOTIFY [0x01, 0x54, 0x04] (Confirmed)
```

### 5.3 Behavior Specification

1. **Autonomous Activation**:
   - When stress metrics exceed designated thresholds, the firmware immediately changes the display to the appropriate alert screen (`0x01` through `0x04`).
   - The watch sends a notification with `Bit 1 (AUTO_ALERT_ACTIVE) = 1`.
2. **App Handling of Auto-Alerts**:
   - The app caches the user's previously selected manual screen (if any).
   - The app displays the active crisis state, updates the guardian dashboard, and prevents manual overrides until the crisis subsides or a caregiver explicitly overrides.
3. **Clearing Auto-Alerts**:
   - When the firmware stress engine determines the stress spike has resolved, it sets `Bit 1 = 0` in the status bitfield and reverts to the default screen (`0x00`).
   - Upon receiving a notification with `Bit 1` transitioning from `1` to `0`, the companion app **MUST** verify whether a prior manual screen selection was cached, and if so, write that screen code back to the watch.

---

## 6. Connection Lifecycle & Reconnection Strategy

### 6.1 Preferred Connection Parameters

To balance low latency during interventions with acceptable watch battery life, the central and peripheral negotiate the following parameters upon connection:

| Parameter | Recommended Value | BLE Specification Bounds |
|:---|:---|:---|
| **Min Connection Interval** | 30 ms (24 units) | 7.5 ms – 4.0 s |
| **Max Connection Interval** | 50 ms (40 units) | 7.5 ms – 4.0 s |
| **Slave Latency** | 4 connection events | 0 – 499 |
| **Supervision Timeout** | 4000 ms (400 units) | 100 ms – 32.0 s |

### 6.2 App Persistence
- Upon first successful pairing and service discovery, the app persists the BLE device identifier:
  - **Android**: Bluetooth MAC address (e.g., `E4:65:B8:4C:1A:F2`).
  - **iOS**: CoreBluetooth Peripheral UUID (e.g., `9B5C85A3-98D1-4E65-B5E3-7CD3E1D4A001`).
- The persisted ID is reused across app restarts and background wakeups.

### 6.3 Reconnection Backoff Schedule

On unexpected disconnection, app resume, or cold launch with a persisted device, the app executes an exponential backoff reconnection loop up to a maximum of **10 attempts**:

```text
Attempt 1:   Immediate / 1s delay
Attempt 2:   2s delay
Attempt 3:   4s delay
Attempt 4:   8s delay
Attempt 5:   16s delay
Attempt 6:   30s delay (capped)
Attempt 7:   30s delay
Attempt 8:   30s delay
Attempt 9:   30s delay
Attempt 10:  30s delay
Total Time:  ~2.5 minutes before transitioning to 'Disconnected/Idle'
```

```mermaid
flowchart TD
    Start([Disconnection Detected]) --> ResetCounter[attempts = 0]
    ResetCounter --> CheckAttempts{attempts < 10?}
    
    CheckAttempts -- Yes --> CalcDelay["Delay = min(2^attempts, 30s)"]
    CalcDelay --> Wait["Wait Delay"]
    Wait --> Connect["Scan & Connect (Timeout 5s)"]
    Connect --> Success{Connected?}
    
    Success -- Yes --> Discover[Discover Services & Subscribe CCCD]
    Discover --> ConnectedState([State: Connected & Synchronized])
    
    Success -- No --> IncCounter[attempts++]
    IncCounter --> CheckAttempts
    
    CheckAttempts -- No --> Abort([State: Disconnected / Manual Action Required])
```

- If all 10 attempts fail, the app sets its state to **Disconnected**, halts automatic reconnection loops, and prompts the user to verify that the watch is powered on and within Bluetooth range.
- A user tap on **"Reconnect"** in the app immediately resets the attempt counter and restarts the sequence.

---

## 7. Reference Implementations

### 7.1 ESP32-S3 Firmware (C++ / NimBLE) Reference

Below is the reference configuration for the ESP32-S3 peripheral GATT server using the `NimBLE-Arduino` library.

```cpp
#include <NimBLEDevice.h>

#define SERVICE_UUID           "6e400001-b5a3-f393-e0a9-e50e24dcca9e"
#define CHAR_SCREEN_CMD_UUID   "6e400002-b5a3-f393-e0a9-e50e24dcca9e"
#define CHAR_WATCH_STATUS_UUID "6e400003-b5a3-f393-e0a9-e50e24dcca9e"

NimBLECharacteristic* pStatusChar = nullptr;
uint8_t currentScreen = 0x00;
uint8_t batteryPct    = 85;
uint8_t statusFlags   = 0x04; // Sensors OK (Bit 2 = 1)

void sendStatusNotification() {
    if (pStatusChar && pStatusChar->getSubscribedCount() > 0) {
        uint8_t payload[3] = { currentScreen, batteryPct, statusFlags };
        pStatusChar->setValue(payload, sizeof(payload));
        pStatusChar->notify();
    }
}

class ScreenCommandCallbacks : public NimBLECharacteristicCallbacks {
    void onWrite(NimBLECharacteristic* pCharacteristic) override {
        std::string val = pCharacteristic->getValue();
        if (val.length() == 1) {
            uint8_t newScreen = (uint8_t)val[0];
            if (newScreen <= 0x06) {
                currentScreen = newScreen;
                // Switch display buffer on ST7789 display controller
                applyScreenChange(currentScreen);
                // Send immediate ACK via status notification
                sendStatusNotification();
            }
        }
    }
};

void initBLE() {
    uint8_t mac[6];
    esp_read_mac(mac, ESP_MAC_BT);
    char deviceName[16];
    snprintf(deviceName, sizeof(deviceName), "CalmWatch-%02X%02X", mac[4], mac[5]);

    NimBLEDevice::init(deviceName);
    NimBLEServer* pServer = NimBLEDevice::createServer();

    NimBLEService* pService = pServer->createService(SERVICE_UUID);

    NimBLECharacteristic* pCmdChar = pService->createCharacteristic(
        CHAR_SCREEN_CMD_UUID,
        NIMBLE_PROPERTY::WRITE | NIMBLE_PROPERTY::WRITE_NR
    );
    pCmdChar->setCallbacks(new ScreenCommandCallbacks());

    pStatusChar = pService->createCharacteristic(
        CHAR_WATCH_STATUS_UUID,
        NIMBLE_PROPERTY::NOTIFY
    );

    pService->start();

    NimBLEAdvertising* pAdv = NimBLEDevice::getAdvertising();
    pAdv->setName(deviceName);
    pAdv->addServiceUUID(SERVICE_UUID);
    pAdv->start();
}
```

### 7.2 Flutter Companion App Reference

Below is the reference pattern for managing the protocol using `flutter_blue_plus`.

```dart
import 'dart:async';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

class CalmWatchBleManager {
  static const String serviceUuid = "6e400001-b5a3-f393-e0a9-e50e24dcca9e";
  static const String screenCmdUuid = "6e400002-b5a3-f393-e0a9-e50e24dcca9e";
  static const String watchStatusUuid = "6e400003-b5a3-f393-e0a9-e50e24dcca9e";

  BluetoothCharacteristic? _cmdChar;
  BluetoothCharacteristic? _statusChar;
  StreamSubscription? _notifySub;

  int _activeScreen = 0x00;
  int _batteryLevel = 0;
  bool _isCharging = false;
  bool _isAutoAlert = false;
  bool _sensorsOk = true;
  int? _cachedManualScreen;

  /// Writes screen command and waits for 2-second notification ACK
  Future<bool> setScreen(int screenCode) async {
    if (_cmdChar == null) return false;

    final completer = Completer<bool>();

    // Listen for matching notification ACK
    late StreamSubscription tempSub;
    final timer = Timer(const Duration(seconds: 2), () {
      if (!completer.isCompleted) {
        tempSub.cancel();
        completer.complete(false); // ACK timed out
      }
    });

    tempSub = _statusChar!.lastValueStream.listen((data) {
      if (data.length >= 3 && data[0] == screenCode) {
        timer.cancel();
        tempSub.cancel();
        if (!completer.isCompleted) completer.complete(true);
      }
    });

    try {
      await _cmdChar!.write([screenCode], withoutResponse: false);
      return await completer.future;
    } catch (_) {
      timer.cancel();
      tempSub.cancel();
      return false;
    }
  }

  void _onStatusNotificationReceived(List<int> bytes) {
    if (bytes.length < 3) return;

    final screen = bytes[0];
    final battery = bytes[1];
    final flags = bytes[2];

    _activeScreen = screen;
    _batteryLevel = battery;
    _isCharging = (flags & 0x01) != 0;
    final autoAlert = (flags & 0x02) != 0;
    _sensorsOk = (flags & 0x04) != 0;

    // Handle auto-alert transitions
    if (autoAlert && !_isAutoAlert) {
      // Auto-alert just fired: cache last manual screen
      _cachedManualScreen = _activeScreen;
    } else if (!autoAlert && _isAutoAlert) {
      // Auto-alert just cleared: restore prior manual screen if present
      if (_cachedManualScreen != null) {
        setScreen(_cachedManualScreen!);
        _cachedManualScreen = null;
      }
    }
    _isAutoAlert = autoAlert;
  }
}
```

---

## 8. Packet Summary & Quick Reference

### Screen Command Byte Codes (`6e400002-...`)
| Value | Identifier | UI Action |
|:---:|:---|:---|
| `0x00` | Status / Home | Display default dashboard |
| `0x01` | Alert GREEN | Green baseline indicator |
| `0x02` | Alert YELLOW | Amber elevated stress alert |
| `0x03` | Alert ORANGE | Orange high stress alert |
| `0x04` | Alert RED | Red sensory crisis alert |
| `0x05` | Calming Animation | Breathing bear biofeedback pacing |
| `0x06` | Battery Status | Hardware battery & status display |

### Vitals Notification Layout (`6e400004-...`, v1.1)
| Byte | Field | Format |
|:---:|:---|:---|
| **0** | Payload version (`1`) | `uint8` |
| **1** | Stress score `0`–`100` | `uint8` |
| **2** | Heart rate bpm (`0` = none) | `uint8` |
| **3** | HRV SDNN ms (`0` = none) | `uint8` |
| **4–5** | GSR µS x 100 | `uint16` LE |
| **6** | Motion level `0`–`3` | `uint8` |
| **7** | Flags: `0x01` PPG contact, `0x02` GSR valid, `0x04` IMU ok | `uint8` |
| **8** | Alert minutes | `uint8` |

### Watch Status Notification Layout (`6e400003-...`)
| Byte | Field | Format | Range / Semantics |
|:---:|:---|:---|:---|
| **0** | Active Screen | `uint8` | `0x00` – `0x06` |
| **1** | Battery Level | `uint8` | `0` – `100` (%) |
| **2** | Status Bitfield | `uint8` | Bit 0: Charging (`0x01`)<br>Bit 1: Auto-Alert Active (`0x02`)<br>Bit 2: Sensors OK (`0x04`)<br>Bits 3–7: Reserved (`0x00`) |

---

## 9. Revision History

| Version | Date | Author | Description of Changes |
|:---|:---|:---|:---|
| **v1.0** | 2026-09-22 | CalmWatch Core Team | Initial ratified specification for ESP32-S3 firmware and Flutter companion app. |
| **v1.1** | 2026-09-30 | CalmWatch Core Team | Added Vitals characteristic (§3.3), instant resync on subscribe + Read on Watch Status (§3.4). Fully backwards compatible with v1.0. |
