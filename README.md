# Disposable Piezoresistive MEMS Airflow Sensor & Smart Spirometry System

![Platform](https://img.shields.io/badge/Platform-ESP32%20%7C%20Flutter-teal)
![Language](https://img.shields.io/badge/Languages-C%2B%2B%20%7C%20Dart-blue)
![Cloud](https://img.shields.io/badge/Backend-Firebase%20RTDB-orange)
![CAD](https://img.shields.io/badge/CAD-Autodesk%20Fusion%20360-lightgrey)

A low-cost, point-of-care spirometry prototype developed as a Senior Design Project at İstanbul Bilgi University. Conventional multi-use hospital spirometers carry significant cross-contamination and nosocomial infection risks if not sterilized thoroughly between patients. To solve this, the system decouples a single-use, biodegradable paper-based piezoresistive sensing element from the permanent analog read-out electronics, microcontroller, and mobile visualization software—reducing both infection risk and hazardous medical electronic waste. My primary focus in this project was building the electronic read-out system.

---

## Project Scope & Validation Status

| Engineering Stage | Status | Details & Current Milestone |
| :--- | :--- | :--- |
| **Analog Front-End (AFE)** | Completed | Wheatstone bridge and INA128P instrumentation amplifier PCB integrated and verified against baseline reference voltage. |
| **Embedded DSP Pipeline** | Completed | 50 Hz sampling, 64x hardware oversampling, 7-sample median filtering, first-order IIR low-pass filtering ($\alpha = 0.05$), and trapezoidal volume integration verified on ESP32. |
| **Cloud & Mobile App** | Completed | Firebase Realtime Database FIFO archiving and Flutter real-time Flow-Volume (`F/V`), Volume-Time (`V/T`), and ECSC clinical diagnostics verified end-to-end. |
| **3D Mechanical Housing** | Completed | Modeled in Autodesk Fusion 360 and 3D printed in PLA+ with a 15 cm cylindrical mouthpiece and isolated electronics compartment. |
| **Aerodynamic Calibration & Human Trials** | Pending | Quantitative flow calibration and human breath-profile calibration were not performed and remain pending. |

---

## System Architecture

The end-to-end architecture converts mechanical airflow deflection into real-time clinical loops across four stages:

```text
[Disposable Paper Sensor (ΔR)]
       │
       ▼
[Wheatstone Bridge + INA128P AFE (G·ΔV)]
       │
       ▼
[ESP32 ADC (50 Hz) + 64x Oversampling + Median & IIR DSP]
       │
       ▼
[Firebase Realtime Database (Live Stream + FIFO Trial Archive)]
       │
       ▼
[Flutter Mobile App (CustomPaint F/V & V/T Loops + ECSC Diagnostics)]
```

---

## Detailed Engineering

### 1. Disposable Sensing Element & INA128P Analog Front-End
The sensing unit is fabricated on a biodegradable Whatman 3MM chromatography paper substrate coated with a screen-printed conductive graphite piezoresistive layer. During forced expiration, airflow exerts mechanical stress on the paper cantilever structure, inducing a proportional change in electrical resistance ($\Delta R$). Because paper undergoes permanent plastic deformation beyond high mechanical displacement and is sensitive to breath humidity, the sensing strip is designed as an ultra-low-cost, disposable consumable.

To measure micro-level resistance variations without noise degradation, the sensor ($R_{\text{PR}}$) is connected as the active arm of a Wheatstone bridge balanced with precision fixed resistors ($R_1, R_2$) and a trimming potentiometer ($R_{\text{REF}}$). This bridge converts $\Delta R$ into a differential voltage signal ($\Delta V$) while rejecting common-mode interference. The differential outputs feed directly into an INA128P instrumentation amplifier on a dedicated read-out PCB, where an external gain resistor/potentiometer ($R_G$) sets the amplification factor so the conditioned analog output ($G \cdot \Delta V$) utilizes the ESP32 ADC's dynamic range cleanly without clipping.

| Laboratory Read-Out & Hardware Integration Setup |
| :---: |
| ![Laboratory Read-Out Setup](https://github.com/efe-boyaci/Disposable-Piezoresistive-Mems-Airflow-Sensor-and-Mobile-App/blob/ccbf2159b04ce3fe1b7171bd17aebf4b79cae01b/Media/electronic-read-out-setup.jpeg) |

*Laboratory testbench integrating the Wheatstone bridge + INA128P analog front-end PCB, ESP32 development board, programmable DC power supply, digital multimeter, and the piezoresistive sensor assembly during electrical characterization and mechanical stimulus validation.*

---

### 2. Embedded DSP Filtering & Flow-Volume Conversion (`esp32-firmware/`)
Raw analog signals from piezoresistive paper sensors contain high-frequency Wi-Fi radio noise, electrical transients, and mechanical jitter. The ESP32 C++ firmware executes a sequential four-stage digital signal processing pipeline at a **50 Hz sampling rate (20 ms intervals)** on GPIO 34:

1. **64x Hardware Oversampling:** Reads 64 consecutive ADC samples per interval and averages them to suppress high-frequency RF and quantization noise.
2. **7-Sample Sliding Window Median Filter:** Sorts the most recent 7 readings and selects the median value to eliminate instantaneous electrical spikes without blurring signal edges.
3. **First-Order IIR Low-Pass Filter ($\alpha = 0.05$):** Computes $\Delta V$ relative to a calibrated baseline zero-point and applies an exponential moving average weighting 5% of the new sample against 95% of historical trend, smoothing sawtooth vibrations to match respiratory dynamics.
4. **Deadzone Isolation (0.015 V):** Clamps minor residual oscillations around zero to 0.0 during idle standby states to prevent volume integration drift.

To convert conditioned voltage into spirometric metrics, the firmware scales the stabilized voltage deviation ($\Delta V_k$) by a flow calibration multiplier ($m$) to compute instantaneous flow rate ($Q_k = m \cdot \Delta V_k$ in $\text{L/s}$), then integrates flow over discrete time intervals ($\Delta t = t_k - t_{k-1}$) using the Trapezoidal Rule:

$$V_k = V_{k-1} + \left(\frac{Q_k + Q_{k-1}}{2}\right)\Delta t$$

| Unfiltered Raw Signal | Multi-Stage Filtered Output (Oversampling + Median + IIR) |
| :---: | :---: |
| ![Unfiltered](https://github.com/efe-boyaci/Disposable-Piezoresistive-Mems-Airflow-Sensor-and-Mobile-App/blob/73a620bb801198a70e93499252266d45222bf2ce/Media/unfiltered%20loop.jpg) | ![filtered](https://github.com/efe-boyaci/Disposable-Piezoresistive-Mems-Airflow-Sensor-and-Mobile-App/blob/1ad8d134fa72af5dc06358f379b38a227c6db316/Media/filtered-loop.jpg) |

*Comparison of raw unfiltered sensor output versus multi-stage filtered Flow-Volume (F/V) loop generation under mechanical actuation, demonstrating suppression of high-frequency oscillation and closure of the diagnostic curve.*

---

### 3. Firebase Realtime Database & FIFO Cloud Archiving
To maintain low-latency wireless telemetry without exhausting microcontroller RAM or bandwidth, the ESP32 stores up to 500 samples (t, V, Q) per maneuver in local arrays and serializes them into a single `|`-delimited string payload (`"t0,v0,f0|t1,v1,f1|..."`).

When a test maneuver finishes and the physical BOOT_BUTTON is triggered, the firmware executes a First-In-First-Out (FIFO) archiving routine on Firebase Realtime Database:
- Fetches existing historical strings from `/Spirometre/Arsiv/Deneme_2` and `/Spirometre/Arsiv/Deneme_3`.
- Shifts older trials downward (`Deneme_2 -> Deneme_1` and `Deneme_3 -> Deneme_2`).
- Uploads the newly recorded maneuver into `Deneme_3` and resets local volume/time counters for the next trial.

---

### 4. 3D Prototype Housing & Core Components (`docs/`)
Designed in Autodesk Fusion 360 and 3D-printed in non-toxic PLA+, this prototype housing was developed to evaluate the sensor's response under airflow and breath conditions rather than as a finalized medical-grade enclosure. It incorporates a 15 cm cylindrical mouthpiece to promote developed laminar airflow before reaching the sensor, internal mounting standoffs for the AFE PCB and ESP32, a top cover, and a precision sensor insertion slot that isolates permanent electronics from exhaled breath and saliva.

| 3D Mechanical Structure (Autodesk Fusion 360) |
| :---: |
| ![3D Structure](https://github.com/efe-boyaci/Disposable-Piezoresistive-Mems-Airflow-Sensor-and-Mobile-App/blob/9d2076b70e93eac1080f9f6522979fe3022b18cb/Media/3d-spirometer-structure.png) |

| Subsystem | Components & Materials | Role in System |
| :--- | :--- | :--- |
| **Disposable Sensor** | Whatman 3MM chromatography paper + conductive graphite paste | Piezoresistive sensing strip ($\Delta R$ under airflow) |
| **Analog Front-End** | Wheatstone bridge resistors, trimming potentiometers (`R_REF`, `R_G`), INA128P IC | Converts $\Delta R \rightarrow \Delta V$ and amplifies differential signal |
| **Embedded MCU** | ESP32 development board (`GPIO 34` ADC, Wi-Fi module) | 50 Hz oversampling, DSP filtering, trapezoidal integration & Firebase sync |
| **Mechanical Body** | 3D-printed PLA+ housing & cylindrical mouthpiece (`STL` in `docs/`) | Airflow guidance, sensor slot alignment & electrical isolation |
| **Cloud & Client** | Firebase Realtime Database + Flutter / Dart mobile app | Real-time telemetry, FIFO trial history & ECSC clinical plotting |

---

### 5. Flutter Mobile Application (`spirometer-app/`)
Developed in **Flutter & Dart**, the cross-platform mobile client fetches live and archived telemetry streams from Firebase RTDB and provides a complete point-of-care diagnostic interface:
- **Patient Demographics & BMI Calculation:** Captures patient name, age, height (`cm`), weight (`kg`), and biological sex, automatically computing Body Mass Index (`BMI`).
- **ECSC Reference Standards & Spirometry Metrics:** Implements **European Community for Steel and Coal (ECSC)** reference equations to calculate predicted lung capacities (`FVC`, `FEV1`, `PEF`) and compares them against measured values (`% Predicted` and `FEV1/FVC %` ratio).
- **Zero-Dependency Custom Plotting Engine (`MatplotlibRessami`):** Built directly on Flutter's `CustomPaint` canvas with dynamic auto-zoom axis scaling, zero-axis crosshairs, and grid formatting to render **Flow-Volume (`F/V`)** loops and **Volume-Time (`V/T`)** curves smoothly.
- **Multi-Trial Selection & Overlay Comparison:** Enables switching across three consecutive maneuvers (`Deneme 1`, `Deneme 2`, `Deneme 3`) or activating `Kıyasla (Overlay)` to superimpose multiple curves on the same coordinate grid for repeatability inspection.
- **Automated Status Analysis & Export:** Evaluates `FEV1/FVC%` thresholds in real time with color-coded traffic light indicators (`Normal`, `Mild/Moderate Obstruction`, `Severe Obstruction`) alongside quick-action PDF/sharing tools in the app bar.

| Mobile Dashboard & F/V Loop | Multi-Trial Overlay Mode | Detailed Clinical Results Table |
| :---: | :---: | :---: |
| ![Mobile App UI](https://github.com/efe-boyaci/Disposable-Piezoresistive-Mems-Airflow-Sensor-and-Mobile-App/blob/f66c12e516ed48894f074c85b054b7802b7a9b93/Media/mobile-app-UI.png) | ![Graphs Comparison](https://github.com/efe-boyaci/Disposable-Piezoresistive-Mems-Airflow-Sensor-and-Mobile-App/blob/ea71e430c4d002e26bc3a108b2849829fd875264/Media/overlay.jpg) | ![Result Table](https://github.com/efe-boyaci/Disposable-Piezoresistive-Mems-Airflow-Sensor-and-Mobile-App/blob/5e0382981b0ee5e430b5bdb0eaa84782e0b78a91/Media/app%20table.png) |

> **Note:** The screenshots and displayed readings illustrate end-to-end sensor data transmission, digital filtering, graph rendering, and UI functionality from prototype testing—not calibrated human blowing trials or clinical measurements.

---

## Standards, Safety & Sustainability Alignment
- **Sustainability & Infection Control (UN SDG 3 & SDG 12):** Isolating patient breath contact to a biodegradable paper sensor prevents hospital-acquired cross-contamination while avoiding the electronic waste generated by solid-state disposable sensors.
- **Engineering & Privacy Frameworks:** System design principles align with diagnostic spirometry accuracy requirements (**ISO 26782**), low-voltage medical electrical isolation (**IEC 60601-1**), and health telemetry privacy regulations (**KVKK / GDPR**) for future clinical deployment.

---

## Repository Structure

```text
├── esp32-firmware/            # C++ firmware for ADC sampling, DSP filtering & Firebase FIFO sync
├── spirometer-app/            # Flutter & Dart cross-platform mobile application source code
├── Media/                     # UI screenshots, filtered vs. unfiltered plots & lab setup photos
├── docs/                      # 3D CAD / STL files & project documentation
└── README.md                  # Project documentation
```

---

## Quick Start

### Mobile Application (Flutter)
1. **Prerequisites:** Install **Flutter SDK**, **Dart**, and **VS Code** (with the official Flutter and Dart extensions), plus an Android Emulator, connected Android device (USB Debugging enabled), or desktop/web target.
2. **Open Project Folder:** In VS Code, select **File > Open Folder...** and open the `spirometer-app` directory directly (the folder containing `pubspec.yaml` and `lib/`).
3. **Install Dependencies & Run:**
```bash
flutter pub get
flutter run
```
4. **Configure Backend:** Update the Firebase RTDB endpoint inside `lib/main.dart` if connecting to your own Firebase instance.

### ESP32 Firmware (Arduino IDE / PlatformIO)
1. Install the `Firebase_ESP_Client` library.
2. Open the firmware file inside `esp32-firmware/` and configure your Wi-Fi credentials and Firebase RTDB URL/secret.
3. Flash to the ESP32 board and open Serial Monitor at `115200` baud.

---
