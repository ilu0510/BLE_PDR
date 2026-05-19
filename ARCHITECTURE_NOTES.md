# ARCHITECTURE NOTES
## BLE-Ranging Spine — Indoor Wayfinding System

This document is the implementer's statement of understanding before code is written.
It is reviewed against the three blueprint documents that are the single source of truth.

---

## 0. Scoping Assumption (explicit, per task spec)

Layers 4a (trilateration) and 5 (EKF/particle-filter fusion) have NO blueprint in
this repo. This build implements:

- Layer 1: BLE acquisition + IMU ingestion with monotonic clock conversion
- Layer 2: RSSI smoothing (verbatim per Layer-2-signal-processing.md)
- Layer 2.5: Carry-mode classifier runtime (verbatim per layer2.5-implementation-blueprint-v2.md)
- Layer 3: Ranging pipeline (verbatim per Layer-3-ranging-pipeline.md)
- Layer 4a v0: Simple inverse-variance weighted centroid (NOT a full implementation)
- FusionSeam: Empty protocols for future Layer 5 and PDR attachment

Layer 5 (EKF/particle-filter fusion) and the full PDR branch are NOT implemented.
Clean interface seams are provided. If a blueprint requires something Layer 4a/5 must
provide that is undefined, implementation stops and the user is asked.

---

## 1. Clock-Domain Resolution (resolves L2.5 §4.2 and L3 §3.2.1)

**Decision:** The canonical clock for the entire app is MONOTONIC, boot-relative,
nanoseconds, derived from CoreMotion's timestamp domain (mach_absolute_time).

**Implementation:**
- A `ClockAnchor` struct is captured once at app start (and refreshed on
  suspend/resume). It stores both `mach_absolute_time()` and
  `Date().timeIntervalSince1970` at the same instant.
- At the Layer 1 BLE ingestion boundary, `CLBeacon` wall-clock timestamps are
  converted to monotonic ns using: `monotonic_ns = anchor.machNs + (wallClock - anchor.wallClock) * 1e9`
- CoreMotion samples already carry `CMDeviceMotion.timestamp` which is
  seconds since device boot — converted directly to ns via `* 1_000_000_000`.
- All timestamps entering Layers 2 / 2.5 / 3 are monotonic ns. No layer ever
  sees wall-clock time.
- This conversion lives in `Layer1Acquisition/ClockDomain.swift` with unit tests.
- This is the project's chosen answer to the deferred item in L2.5 §4.2 and L3 §3.2.1.

---

## 2. Layer Input / Output Schemas

### Layer 1 → Layer 2

```
Layer1BLESample:
  beaconId: String             // "<uuid>-<major>-<minor>"
  receiverDeviceId: String     // UIDevice.current.identifierForVendor
  rssi_dBm: Double             // raw RSSI, negative
  timestamp_ns: UInt64         // monotonic ns

Layer1IMUSample:
  ax, ay, az: Double           // m/s² including gravity
  timestamp_ns: UInt64         // monotonic ns (CMDeviceMotion.timestamp * 1e9)
```

### Layer 2 → Layer 3

```
Layer2Output:
  beaconId: String
  receiverDeviceId: String
  timestamp_ns: UInt64
  filteredRssi_dBm: Double          // Stage 2 IIR output y_k
  kalmanRssi_dBm: Double            // Stage 1 Kalman posterior x̂_k
  kalmanCovariance: Double          // Stage 1 P
  lastInnovation_dBm: Double        // Stage 1 ν (0.0 on first sample)
  rMeas_dBm2: Double                // current R_meas used
  medianPreFilterApplied: Bool      // Stage 0 flag
  filterConverged: Bool             // §6
  rawSampleCount: Int               // sampleCount
  innovationSkewness_30s: Double    // §4.9
```

### Layer 2.5 → Layer 3

```
CarryModeState:
  carryMode: CarryMode              // HAND/POCKET/EAR/SWING/TABLE/UNKNOWN
  confidence: Double                // 0.0..1.0
  timestamp_ns: UInt64              // monotonic ns
  sampleCount: UInt8                // IMU samples in window
  modelVersion: String              // e.g. "carrymode_v1.0.0"
```

### Layer 3 → Layer 4a

```
Layer3Output:
  beaconId: String
  receiverDeviceId: String
  timestamp_ns: UInt64
  distance_m: Double
  distanceSigma_m: Double
  quality: UInt32                   // bitmask: COLD_START=1, NLOS_SUSPECTED=2, NEAR_FIELD_CLAMPED=4, SUPPRESS=8
  pathLossExponent: Double
  referenceRssi_dBm: Double
  shadowingVariance_dBm2: Double
  paramSource: UInt8                // 0=PER_BEACON, 1=ZONE_DEFAULT, 2=VENUE_DEFAULT, 3=ENGINE_DEFAULT
  rssiSourceUsed_dBm: Double
  rssiVariance_dBm2: Double
  biasCorrectionFactor: Double
  lastInnovation_dBm: Double
  filterConverged: Bool
  rMeas_dBm2: Double
  medianPreFilterApplied: Bool
  carryMode: UInt8                  // CarryMode enum value
  poseInflationApplied: Double      // 1.0 when feature disabled
  channelSeparationApplied: Bool    // always false at v1
```

### Layer 4a v0 → (future Layer 5 / display)

```
PositionEstimate:
  x_m: Double
  y_m: Double
  covarianceXX: Double
  covarianceXY: Double
  covarianceYY: Double
  timestamp_ns: UInt64
  contributingBeaconCount: Int
```

---

## 3. Locked Parameters

### Layer 2 Locked Constants

| Parameter | Value |
|---|---|
| P_0 (initial covariance) | 1.0 |
| maxIntervalsCap | 60 |
| advertisingIntervalNominal_ns (fallback) | 275_000_000 |
| innovationHistorySize | 30 |
| skewnessMinSamples | 5 |
| medianWindow | 3 |

### Layer 2 Remote-Config Defaults

| Parameter | Default |
|---|---|
| medianPreFilterEnabled | false |
| Q_proc | 0.008 |
| R_meas | 4.0 |
| alpha (IIR) | 0.85 |
| Convergence tolerance | 1.5 × P_infinity |
| Convergence sample-count guard | 5 |

### Layer 2.5 Locked Constants

| Parameter | Value |
|---|---|
| f_s | 50 Hz |
| W (window length) | 2.0 s |
| H (hop / emission) | 1.0 s |
| N (samples per window) | 100 |
| bufferCapacity | 100 samples |
| minSamplesPerWindow | 80 |
| W_v (virtual sensor window) | 15 samples |
| numChannels | 12 |
| K (PCA dims per channel) | 5 |
| featureVectorDim | 60 |
| numClasses | 5 |
| classSmoothingWindow | 3 s |
| staleThreshold_ns | 5_000_000_000 |

### Layer 3 Locked Constants

| Parameter | Value |
|---|---|
| d_min | 0.5 m |
| LN10_OVER_10 | 0.23025850929940457 |
| carryModeStalenessThreshold_ns | 5_000_000_000 |

### Layer 3 Engine Defaults (pilot-tunable)

| Parameter | Value |
|---|---|
| n_default | 1.885 |
| C0_default | -79.35 dBm |
| σ²_shadow_default | 36.0 dBm² |
| d_max | 15 m |
| conv_inflation | 2.0 |
| nlos_inflation | 3.0 |
| nlos_threshold_sigma | 3.0 |
| biasCorrectionEnabled | false |
| poseInflationEnabled | false |

---

## 4. Cross-Layer Contracts

### L2 → L3 RSSI source
Layer 3 inverts `kalmanRssi_dBm` (Kalman posterior x̂_k), NOT `filteredRssi_dBm`
(IIR output). Reason: Kalman posterior has known covariance P_k that feeds Σ
propagation directly. See L3 §6.1.

### L2.5 → L3 pose inflation
- L2.5 runs continuously and emits CarryModeState at 1 Hz.
- Layer 3 reads the most-recent state; if timestamp_ns is >5 s older than the
  Layer 2 sample timestamp, treats carryMode = UNKNOWN.
- At v1, poseInflationEnabled = false → Layer 3 uses the state for telemetry only.
- Both clocks are monotonic ns (per §1 above), making the staleness check valid.

### L2.5 launch posture (v1 shadow mode)
- No trained model artifact exists.
- Model loader finds no valid artifact → emits carryMode = UNKNOWN, confidence = 0.0
  continuously, exactly per L2.5 §9.5 (version-mismatch) and §11.2.
- Layer 3 reads this for telemetry. poseInflationApplied is always 1.0.

### L3 → L4a quality filtering
- Layer 4a must check SUPPRESS bit before consuming distance_m / distanceSigma_m.
- Layer 4a must NOT add a σ_d cap or auto-reject for high σ_d from gate composition
  (L3 §8.6 explicitly forbids it).
- Inverse-variance weighting (w_i = 1/σ_d²) is the mechanism that down-weights
  uncertain measurements.

### L3 → (future) Layer 5 χ² gate
- L3's NLOS gate (§8.3) is level-1 per-beacon outlier rejection.
- Layer 5 is responsible for level-2 χ² innovation gate per Hou et al. (2016) Eq. 29.
- FusionSeam protocol documents this obligation.

---

## 5. Decisions Where the Spec Was Silent

These are gaps filled with the simplest correct choice.

| # | Gap | Decision Made |
|---|---|---|
| 1 | Layer 4a covariance approximation | Weighted spread of beacon positions: C ≈ Σ w_i (p_i - p̄)(p_i - p̄)ᵀ / Σ w_i. Simple, no nonlinear solver. |
| 2 | Layer 4a minimum beacon count | 1 beacon allowed (point estimate only; covariance is a single-point degenerate). 2+ beacons for meaningful covariance. |
| 3 | receiverDeviceId source | UIDevice.current.identifierForVendor?.uuidString ?? "unknown" |
| 4 | BLE ranging API | CoreBluetooth CLBeaconRegion + CLLocationManager ranging (iBeacon protocol). Requires beacon UUID. |
| 5 | Sample venue bundle | 4 beacons in a 10 m × 10 m square. UUIDs generated deterministically. |
| 6 | Layer 2.5 no-model behaviour | SVM/PCA matrices absent → immediate UNKNOWN/0.0 emission per L2.5 §9.5 / §11.2. No inference attempted. |
| 7 | L2 advertising interval Tier 2 | Tracked as a per-beacon median inter-arrival over last 20 samples; if <20 samples, fall through to Tier 3 fallback. |
| 8 | Thread model | Each layer runs on its own serial DispatchQueue. Cross-layer hand-off via delegate callbacks on the receiver's queue. |
| 9 | DebugApp beacon color | Distinct fixed colors per beaconId. |
| 10 | 1σ ellipse rendering | SVD of 2×2 covariance → semi-axes. Drawn as CGPath ellipse. |

---

## 6. Layer 4a v0 — Design Notes

This is explicitly NOT a full implementation. It is a clearly-labelled placeholder.

**Algorithm:** Inverse-variance weighted centroid.
- For each Layer 3 output where (quality & SUPPRESS == 0) and distanceSigma_m is finite:
  - weight w_i = 1 / σ_d_i²
- Position = Σ(w_i · beacon_xy_i) / Σ w_i
- Covariance ≈ Σ w_i (p_i - p̄)(p_i - p̄)ᵀ / Σ w_i (weighted sample covariance)

**What this does NOT do:**
- No nonlinear least-squares multilateration (that is the correct Layer 4a)
- No particle filter / EKF (that is Layer 5)
- No χ² innovation gate (that is Layer 5)

All of the above are documented as TODO in the source code.

---

## 7. Launch Posture Summary

| Feature flag | v1 default | Changeable at runtime |
|---|---|---|
| medianPreFilterEnabled | false | Yes (remote-config) |
| biasCorrectionEnabled | false | Yes (remote-config) |
| poseInflationEnabled | false | Yes (remote-config) |
| Layer 2.5 active | true (shadow) | No (lifecycle tied to Layer 2) |
| Pose inflation applied | false | Follows poseInflationEnabled |

Layer 2.5 runs and classifies, but its output does not affect Layer 3's σ_d until
poseInflationEnabled is flipped to true (planned for v1.1 after pilot validation).

---

## 8. File Layout

```
WayfindingCore/
  Package.swift
  Sources/
    Layer1Acquisition/
      ClockDomain.swift             # Monotonic clock anchor + BLE timestamp conversion
      BLEAcquisitionManager.swift   # CLLocationManager, beacon ranging
      IMUAcquisitionManager.swift   # CMMotionManager, 50 Hz accelerometer
    Layer2RSSI/
      Layer2Config.swift            # Remote-config parameters (read fresh per sample)
      BeaconFilterState.swift       # Per-beacon mutable state
      MedianPreFilter.swift         # Stage 0
      KalmanFilter1D.swift          # Stage 1
      IIRLowPassFilter.swift        # Stage 2
      ConvergenceFlag.swift         # §6
      InnovationSkewness.swift      # §4.9
      Layer2Processor.swift         # Orchestrates per-beacon pipeline
    Layer25CarryMode/
      CarryModeTypes.swift          # CarryMode enum, CarryModeState struct
      Layer25Config.swift           # Remote-config parameters
      VirtualSensors.swift          # Stage 1: magnitude, stddev, RMS, inclination
      WindowExtractor.swift         # Stage 2: window extraction + resampling
      ClassifierModel.swift         # Model loading + inference stub (always UNKNOWN in v1)
      CarryModeClassifier.swift     # Full 1Hz pipeline orchestrator
    Layer3Ranging/
      Layer3Config.swift            # Remote-config parameters (read fresh per sample)
      VenueBundle.swift             # Path-loss parameter lookup
      DistanceInversion.swift       # Stage 1: MLE inversion + bias correction
      UncertaintyPropagation.swift  # Stage 2: delta method + pose inflation
      QualityGates.swift            # Stage 3: range, cold-start, NLOS, near-field
      Layer3Processor.swift         # Orchestrates per-sample pipeline
    Layer4aTrilateration/
      PositionEstimatorProtocol.swift  # Protocol definition
      InverseVarianceCentroid.swift    # v0 implementation
    VenueBundle/
      VenueBundleLoader.swift       # JSON loader
      VenueBundleModel.swift        # Codable structs
      SampleVenueBundle.json        # 4-beacon 10×10 m test bundle
    FusionSeam/
      MotionModelProtocol.swift     # Future PDR protocol
      FusionProtocol.swift          # Future Layer 5 protocol
  Tests/
    Layer2Tests/
      Layer2Tests.swift             # §11.1–11.20 verbatim
    Layer3Tests/
      Layer3Tests.swift             # §14.1–14.20 verbatim
    Layer25Tests/
      Layer25Tests.swift            # §18 model-free tests
    ClockTests/
      ClockTests.swift              # Monotonic conversion correctness
  DebugApp/
    WayfindingDebugApp.swift        # @main SwiftUI entry point
    DebugViewModel.swift            # ObservableObject aggregating all layers
    BeaconTableView.swift           # Beacon table
    PositionPlotView.swift          # 2D plot with 1σ ellipse
    CarryModeView.swift             # Carry-mode status line
```
