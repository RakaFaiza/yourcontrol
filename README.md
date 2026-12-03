# Your Control 🧠📱

> **100% Offline-First Personal Life Management & Local AI Assistant for Android**

**Your Control** is a modular, privacy-first personal assistant and life-management mobile application built with **Flutter**. Designed to run completely on-device without internet or cloud dependencies, it integrates personal finance tracking, reason-driven habit logging, AES-256 encrypted notes, task management, and an embedded local LLM assistant named **Eka**.

---

## ✨ Key Features (v1.0.1)

- **💰 Multi-Wallet Finance Tracker:** Create multiple savings accounts (*Tabungan*), record balance additions or deductions with mandatory reason logs, and toggle between a compact (latest 5 items) or full mutation history view.
- **🌱 Reason-Driven Habit Tracker:** Track both positive habits (**Green**, higher effort = better) and negative habits (**Red**, lower effort = better) with mandatory reflection logs on every check-in.
- **🔐 AES-256 Encrypted Vault:** Store confidential personal notes protected by individual per-file PIN/password encryption and a 3-step secure deletion protocol.
- **✅ Smart To-Do List:** Create date-indexed tasks, search pending items, and review completed task history.
- **❄️ Eka — Local Offline AI Assistant:** Powered by on-device GGUF models (`llama.cpp`) with a warm, professional executive persona. Accessible via an external floating overlay button to query personal data and assist with daily tasks.
- **👤 Dual-Identity Architecture:** Separates immutable creator attribution (**Raka Faiza Billah**) from customizable active user profiles injected dynamically into Eka's context.
- **💾 Local Backup & Export:** One-click manual SQLite database export (`.db`) for full offline data portability.

---

## 🛠️ Tech Stack & Architecture

- **Framework:** Flutter (Dart) — Feature-First Modular Architecture
- **Local Database:** SQLite (`sqflite`)
- **Cryptography:** AES-256 Encryption & Secure PIN Hashing
- **On-Device AI Engine:** Embedded `llama.cpp` (GGUF Quantized Models)
- **Tested Hardware Benchmark:** MediaTek Helio G99, 8 GB RAM (Tecno Pova 4)

### Project Structure
```text
lib/
├── core/                  # Shared theme, SQLite database helper, AES-256 security, formatters
└── features/
    ├── 0_onboarding/      # Splash, Loading & Dashboard
    ├── 1_todo/            # Task management & history
    ├── 2_finance/         # Multi-wallet savings & reason-logged mutations
    ├── 3_habit/           # Positive/Negative habit tracking
    ├── 4_secret_notes/    # Per-file PIN-locked encrypted notes
    ├── 5_settings/        # System toggles & manual .db backup export
    ├── 6_ai_assistant/    # Local LLM engine, floating button & query router
    └── 8_user_identity/   # Creator patent badge & active user profile
```

---

## 📋 Version History

- **v1.0.0 — Core Foundation:** Initial offline-first release featuring Multi-Wallet Finance, Green/Red Habit Tracker, AES-256 Encrypted Vault with 3-step deletion, To-Do List, Manual `.db` Backup, and Eka local AI with an external floating button.
- **v1.0.1 — Dual-Identity & UX Refinement:** Added creator/user dual-identity profile system (`pengguna.png`), recalibrated Eka into a warm and professional executive assistant persona, and streamlined finance mutation history with a collapsible view (showing up to 5 latest entries when collapsed).

---

## 🚀 Getting Started

### Prerequisites
- Flutter SDK (`>=3.x`)
- Android Studio / VS Code with Android SDK & NDK configured
- Physical Android device (recommended for testing local LLM inference and overlay permissions)

### Installation
1. Clone this repository:
   ```bash
   git clone https://github.com
   cd your_control
   ```
2. Install dependencies:
   ```bash
   flutter pub get
   ```
3. Place your quantized `.gguf` model into the designated device storage directory or download it via the in-app setup.
4. Build and run in release mode for optimal on-device AI performance:
   ```bash
   flutter run --release
   ```

---

## 👨‍💻 Author & Creator

**Raka Faiza Billah**  
*Creator & System Architect of Your Control*
---
