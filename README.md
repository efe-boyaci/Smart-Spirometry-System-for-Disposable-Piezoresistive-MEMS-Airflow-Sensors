# Disposable Piezoresistive MEMS Airflow Sensor & Smart Spirometry System

![Platform](https://img.shields.io/badge/Platform-ESP32%20%7C%20Flutter-teal)
![Language](https://img.shields.io/badge/Languages-C%2B%2B%20%7C%20Dart-blue)
![Cloud](https://img.shields.io/badge/Backend-Firebase%20RTDB-orange)
![CAD](https://img.shields.io/badge/CAD-Autodesk%20Fusion%20360-lightgrey)

A low-cost, point-of-care spirometry prototype developed as a Senior Design Project at **İstanbul Bilgi University** (2025–2026). The system decouples the single-use, biodegradable paper-based piezoresistive sensing element from the permanent electronics and visualization hardware to eliminate cross-contamination risks in respiratory diagnostics.

---

##  Project Scope & Validation Status

> **Current Engineering Milestone:** The end-to-end analog signal conditioning, embedded DSP pipeline (50 Hz sampling, Median & IIR filtering, trapezoidal volume integration), Firebase FIFO cloud telemetry, and real-time Flutter Flow-Volume loop visualization have been **implemented and verified under controlled mechanical actuation** in the laboratory.
>
> **Pending Phases:** Quantitative aerodynamic calibration (using a 3L calibration syringe) and human forced-expiratory blowing trials were halted due to a late-stage thermal hardware fault on the ESP32 microcontroller and remain as next-step validation tasks.

---

##  System Architecture

The system follows a four-stage hardware-to-cloud pipeline:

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

##  Key Engineering Contributions

### 1. Embedded Firmware & Digital Signal Processing (`esp32-firmware/`)
* **Multi-Stage Noise Suppression:** Configured the ESP32 ADC at **50 Hz (20 ms intervals)** with **64x hardware oversampling** to suppress Wi-Fi RF interference, followed by a **7-sample sliding window Median filter** to eliminate transient electrical spikes.
* **Signal Smoothing & Drift Isolation:** Implemented a first-order **Infinite Impulse Response (IIR)** low-pass filter ($\alpha = 0.05$) combined with a `0.015 V` deadzone threshold around a callibrated baseline zero-point to isolate ambient vibrations.
* **Real-Time Flow & Volume Integration:** Computed instantaneous respiratory flow ($Q_k = m \cdot \Delta V_k$) and cumulative Forced Expiratory Volume ($FEV$) via discrete **Trapezoidal Rule** numerical integration.
* **FIFO Cloud Archiving:** Engineered a custom First-In-First-Out (FIFO) string payload manager over Firebase RTDB that shifts historical patient trials (`Deneme_1`, `Deneme_2`, `Deneme_3`) upon hardware trigger without data loss.

### 2. Cross-Platform Mobile Application (`spirometer-app/`)
* **Zero-Dependency Custom Plotting Engine:** Built a custom `CustomPaint` rendering engine (`MatplotlibRessami`) in Dart with dynamic auto-zoom axis scaling to plot real-time **Flow-Volume (F/V)** loops and **Volume-Time (V/T)** curves.
* **Clinical Metrics & ECSC Reference Standards:** Integrated European Community for Steel and Coal (**ECSC**) predictive equations based on patient demographics (Age, Height, Weight, Gender) to compute predicted vs. measured `FVC`, `FEV1`, `PEF`, and `FEV1/FVC%` ratios.
* **Multi-Trial Overlay & Automated Status:** Implemented a visual comparison mode (`Kıyasla / Overlay`) superimposing up to three consecutive trials onto a single coordinate grid, paired with color-coded diagnostic status feedback.

### 3. 3D Mechanical Enclosure & Fluid Interface (`3D-spirometer-structure/`)
* **Modular Housing Design:** Modeled a reusable PLA+ enclosure in **Autodesk Fusion 360** featuring a 15 cm cylindrical mouthpiece for laminar airflow development, internal PCB/ESP32 mounting standoffs, and a `0.5 mm` tolerance sensor insertion slot to isolate permanent electronics from exhaled breath.

| 3D Structure |
| :---: |
| ![3D Structure](https://github.com/efe-boyaci/Disposable-Piezoresistive-Mems-Airflow-Sensor-and-Mobile-App/blob/9d2076b70e93eac1080f9f6522979fe3022b18cb/Media/3d-spirometer-structure.png)

---

##  Repository Structure

```text
├── esp32-firmware/            # C++ firmware for ADC sampling, DSP filtering & Firebase FIFO sync
├── spirometer-app/            # Flutter & Dart cross-platform mobile application source code
├── media/                     # UI screenshots, filtered vs. unfiltered plots & lab demo media
├── docs/                      # 3D stl file
└── README.md                  # Project documentation
```

---

##  Visual Overview & Signal Filtering Impact

| Unfiltered Raw Signal | Multi-Stage Filtered Output (Oversampling + Median + IIR) |
| :---: | :---: |
| ![Unfiltered](https://github.com/efe-boyaci/Disposable-Piezoresistive-Mems-Airflow-Sensor-and-Mobile-App/blob/73a620bb801198a70e93499252266d45222bf2ce/Media/unfiltered%20loop.jpg) | ![filtered](https://github.com/efe-boyaci/Disposable-Piezoresistive-Mems-Airflow-Sensor-and-Mobile-App/blob/1ad8d134fa72af5dc06358f379b38a227c6db316/Media/filtered-loop.jpg)

| Laboratory Read-Out Setup | 
| :---: | 
| ![Laboratory Read-Out Setup](https://github.com/efe-boyaci/Disposable-Piezoresistive-Mems-Airflow-Sensor-and-Mobile-App/blob/ccbf2159b04ce3fe1b7171bd17aebf4b79cae01b/Media/electronic-read-out-setup.jpeg)
Laboratory verification setup integrating the Wheatstone bridge + INA128P analog front-end PCB, ESP32 microcontroller, programmable DC power supply, digital multimeter, and piezoresistive sensor assembly for baseline voltage verification and mechanical stimulus testing.


---

##  Mobile Application

| Mobile Dashboard | Graphs Comparison & Result Table |
| :---: | :---: |
| ![Mobile App UI](https://github.com/efe-boyaci/Disposable-Piezoresistive-Mems-Airflow-Sensor-and-Mobile-App/blob/f66c12e516ed48894f074c85b054b7802b7a9b93/Media/mobile-app-UI.png) | ![Graphs Comparison](https://github.com/efe-boyaci/Disposable-Piezoresistive-Mems-Airflow-Sensor-and-Mobile-App/blob/ea71e430c4d002e26bc3a108b2849829fd875264/Media/overlay.jpg)<br><br>![Result Table](https://github.com/efe-boyaci/Disposable-Piezoresistive-Mems-Airflow-Sensor-and-Mobile-App/blob/5e0382981b0ee5e430b5bdb0eaa84782e0b78a91/Media/app%20table.png) |
> **Note:** The screenshots and displayed readings illustrate sensor data transmission, graph rendering, and UI functionality from prototype testing—not calibrated human blowing trials or clinical measurements.


##  Quick Start

### Mobile Application (Flutter)
Follow these steps to open and run the Flutter mobile application on your computer:

### 1. Prerequisites
Make sure you have the following installed:
- Flutter SDK and Dart (added to your system `PATH`)
- Visual Studio Code (with the Flutter and Dart extensions installed)
- A target device: an Android Emulator (via Android Studio), a physical Android device (with USB Debugging enabled), or a supported desktop/web target

### 2. Open the Mobile App Folder in VS Code
1. Clone or download the repository to your computer.
2. Open VS Code, go to File > Open Folder..., and select the mobile application folder (`spirometer-app` / the folder containing `pubspec.yaml` and `lib/`).
   - *Tip:* Do not open the parent/root repository folder if you want Flutter project tools to recognize the app directly.

### 3. Install Dependencies
Open the integrated terminal in VS Code (`Ctrl + ~` or `View > Terminal`) and run:
```bash
flutter pub get

### ESP32 Firmware (Arduino IDE / PlatformIO)
1. Install the `Firebase_ESP_Client` library.
2. Open the source file inside `esp32-firmware/` and enter your Wi-Fi credentials and Firebase RTDB URL/token.
3. Flash to the ESP32 board (baud rate: `115200`).

---

