# WayfindingCore — BLE Ranging Spine

Indoor wayfinding BLE ranging spine: Layer 1 → Layer 2 → Layer 2.5 → Layer 3 → Layer 4a v0.

---

## Prerequisites

- **Mac with Apple Silicon or Intel** (required for Xcode)
- **Xcode 15.0+** (required for Swift 5.9 package tools, iOS 16 target)
- **iPhone 12 or later** (required for BLE ranging and CoreMotion; Simulator cannot range BLE beacons)
- **Apple Developer account** (free or paid; required for device deployment)

---

## Repository structure

```
WayfindingCore/
  Package.swift                 Swift Package manifest
  Sources/
    Layer1Acquisition/          BLE + IMU with monotonic clock
    Layer2RSSI/                 RSSI Kalman + IIR smoother (L2 §11)
    Layer25CarryMode/           Carry-mode classifier runtime (L2.5 §18)
    Layer3Ranging/              Distance inversion + uncertainty propagation (L3 §14)
    Layer4aTrilateration/       v0 inverse-variance centroid placeholder
    VenueBundle/                JSON venue bundle loader
    FusionSeam/                 Future Layer 5 + PDR seams (protocols only)
  Tests/
    Layer2Tests/                All §11 test vectors (11.1–11.20)
    Layer3Tests/                All §14 test vectors (14.1–14.20)
    Layer25Tests/               Model-free §18 structural tests
    ClockTests/                 Monotonic clock conversion tests
  DebugApp/
    WayfindingDebugApp/         SwiftUI iOS debug app
```

---

## Venue bundle schema

`Sources/VenueBundle/SampleVenueBundle.json` ships with 4 beacons in a 10 m × 10 m square.

```json
{
  "venueDefaults": { "n": 1.885, "C0_dBm": -79.35, "sigma2_shadow": 36.0 },
  "zones": { "<zoneId>": { "n": ..., "C0_dBm": ..., "sigma2_shadow": ... } },
  "beacons": [
    {
      "beaconId": "<uuid>-<major>-<minor>",
      "x_m": 0.0, "y_m": 0.0,
      "zone": null,
      "n": null, "C0_dBm": null, "sigma2_shadow": null,
      "advertisingIntervalNominal_ns": 275000000
    }
  ]
}
```

`null` fields fall through the 4-level hierarchy:
**PER_BEACON → ZONE_DEFAULT → VENUE_DEFAULT → ENGINE_DEFAULT**
(L3 §5.2 / §5.2.1; engine defaults: n=1.885, C0=-79.35, σ²=36.0)

---

## Running tests (on Mac)

```bash
cd WayfindingCore
swift test
```

Tests run on macOS (no device needed). CoreLocation and CoreMotion are
conditionally compiled out on macOS; the algorithmic tests (Layer 2, Layer 3,
Layer 2.5 model-free, clock) run fully on macOS.

Expected: all tests pass. Every blueprint test vector (L2 §11, L3 §14) is a
unit test. A failure means the implementation is wrong, not the vector.

---

## Building and deploying the DebugApp to iPhone 12

The DebugApp is a standalone Xcode project that references the WayfindingCore
Swift Package as a local dependency.

### Step 1 — Open in Xcode

1. Open Xcode.
2. `File → Open…` → navigate to `WayfindingCore/DebugApp/` → open the
   `WayfindingDebugApp.xcodeproj` file.
   *(If no .xcodeproj exists yet, use `File → New → Project`, choose
   "App", Swift, SwiftUI, name it "WayfindingDebugApp", then add the
   WayfindingCore package as a local dependency via
   `File → Add Package Dependencies → Add Local…`.)*

### Step 2 — Add the Swift Package

In Xcode: **File → Add Package Dependencies → Add Local…**
→ navigate to the `WayfindingCore/` directory → click **Add Package**.

In the target's "Frameworks, Libraries, and Embedded Content", add all
product libraries:
`Layer1Acquisition`, `Layer2RSSI`, `Layer25CarryMode`, `Layer3Ranging`,
`Layer4aTrilateration`, `VenueBundle`, `FusionSeam`.

### Step 3 — Configure signing

1. Select the `WayfindingDebugApp` target → **Signing & Capabilities**.
2. Set **Team** to your Apple Developer account.
3. Set **Bundle Identifier** to something unique (e.g., `com.yourname.wayfinding.debug`).

### Step 4 — Add capabilities

In **Signing & Capabilities**:
- **Background Modes**: check "Uses Bluetooth LE accessories" and "Location updates"
- These must match the `UIBackgroundModes` keys in `Info.plist`.

### Step 5 — Deploy

1. Connect iPhone 12 via USB or set up wireless development.
2. In the scheme selector, choose your iPhone 12 as the run destination.
3. Press `⌘+R` to build and run.
4. On first launch, iOS will prompt for:
   - Bluetooth permission → **Allow**
   - Location permission → **Allow Always** (required for background BLE ranging)
   - Motion & Fitness permission → **Allow** (CoreMotion for Layer 2.5)

### Step 6 — Use the debug app

The app shows:
- **Carry-mode line**: "shadow mode, no model — UNKNOWN (0.00)" (expected at v1)
- **2D plot**: beacon positions (from venue bundle) + live Layer 4a centroid
- **Beacon table**: per-beacon RSSI, Kalman state, distance, quality flags
- **Freeze/Resume**: captures a snapshot for analysis
- **Copy JSON**: copies telemetry JSON to clipboard

---

## Info.plist keys (all required)

| Key | Reason |
|---|---|
| `NSBluetoothAlwaysUsageDescription` | BLE scanning (Layer 1) |
| `NSLocationAlwaysAndWhenInUseUsageDescription` | iBeacon ranging requires location permission on iOS |
| `NSLocationWhenInUseUsageDescription` | Fallback for users who grant "When in Use" only |
| `NSMotionUsageDescription` | CoreMotion accelerometer (Layer 2.5) |
| `UIBackgroundModes: bluetooth-central` | Keeps BLE scanning alive in background |
| `UIBackgroundModes: location` | Keeps CLLocationManager ranging active in background |

---

## v1 launch posture

| Feature | Default | Notes |
|---|---|---|
| `medianPreFilterEnabled` | `false` | Layer 2 §3.1 |
| `biasCorrectionEnabled` | `false` | Layer 3 §6.3 |
| `poseInflationEnabled` | `false` | Layer 3 §7.4 — shadow mode |
| Layer 2.5 model | none | No artifact; always emits UNKNOWN/0.0 |

All flags are runtime-tunable (read fresh per sample). Flip in `Layer2Config`,
`Layer3Config`, or `Layer25Config` shared instances.

---

## Architecture summary

See `ARCHITECTURE_NOTES.md` for:
- Clock-domain decision (resolves L2.5 §4.2 / L3 §3.2.1)
- Full input/output schemas for each layer
- Cross-layer contracts
- Decisions where the blueprint was silent
- Layer 4a v0 design rationale
- Future Layer 5 / PDR seam documentation

---

## Known limitations (v1)

- No trained model artifact → Layer 2.5 always emits UNKNOWN. Pose inflation
  will be enabled in v1.1 after pilot validation.
- Layer 4a v0 is an inverse-variance weighted centroid, not multilateration.
  Replace `InverseVarianceCentroid` with a nonlinear least-squares solver.
- Layer 5 EKF/particle filter and PDR branch are not implemented
  (see `FusionSeam/` for interface contracts).
- iOS background IMU delivery depends on `bluetooth-central` entitlement
  (per L2.5 §14.4 verification requirement). Run test §18.27 before
  production deployment.
