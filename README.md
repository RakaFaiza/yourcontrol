# Your Control

A 100% offline personal life-management and local AI assistant app for Android, built with Flutter. 

**Your Control** dirancang untuk memberikan kendali penuh (100% kontrol pribadi) kepada pengguna atas data, kebiasaan, keuangan, dan asisten AI-nya sendiri—tanpa ketergantungan server luar—demi menunjang tujuan hidup dan produktivitas pribadi pengguna secara utuh.

## What's Inside (v1.0.2)

- **Multi-Wallet Finance Tracker**  
  Manage separate savings accounts (*Tabungan*), log every balance addition or deduction with a mandatory reason, and toggle between the 5 most recent entries or full history.
- **Reason-Driven Habit Tracker**  
  Track positive habits (Green) and negative habits (Red). Every check-in requires a short reflection log to help build self-awareness over time.
- **AES-256 Encrypted Notes**  
  A local vault where each note is locked with its own individual PIN/password and protected by a 3-step deletion confirmation.
- **Smart To-Do List**  
  Date-indexed task manager with quick search and a separate archive for completed tasks.
- **Eka (Local Offline AI Assistant)**  
  Runs GGUF models directly on the device via `llama.cpp` with a floating overlay button. As of **v1.0.2**, Eka can read your context and execute write actions—adding finance transactions, logging habit efforts, and scheduling To-Do items—complete with confirmation cards and undo support.
- **Dual-Identity System**  
  Keeps creator attribution locked while letting active users customize their own profile, preferred greeting, and personal focus injected into Eka's context.
- **Manual Local Backup**  
  One-tap SQLite (`.db`) database export for offline portability.

## Tech Stack & Hardware Target

- **Framework:** Flutter (Dart) using a feature-first modular structure
- **Storage & Security:** SQLite (`sqflite`), AES-256 encryption, PIN hashing
- **Local Inference:** Embedded `llama.cpp` (quantized GGUF models)
- **Tested On:** Tecno Pova 4 (MediaTek Helio G99, 8 GB RAM)

```text
lib/
├── core/                  # Theme, SQLite helper, AES-256 security, formatters
└── features/
    ├── 0_onboarding/      # Splash, loading & dashboard
    ├── 1_todo/            # Task management & history
    ├── 2_finance/         # Multi-wallet savings & reason-logged mutations
    ├── 3_habit/           # Positive/negative habit tracking
    ├── 4_secret_notes/    # Per-file PIN-locked encrypted notes
    ├── 5_settings/        # App toggles & manual .db export
    ├── 6_ai_assistant/    # Local LLM engine, floating overlay & action router
    └── 8_user_identity/   # Creator attribution & active user profile
```

## Changelog

- **v1.0.2** — Added validated write-actions for Eka (finance mutations, habit logs, dated To-Do creation) with confirmation cards, undo, and auto-refresh. Updated creator branding and user-control philosophy.
- **v1.0.1** — Added dual-identity profile system (`pengguna.png`), refined Eka into a warmer, more natural assistant persona, and made finance mutation history collapsible (5 items max when collapsed).
- **v1.0.0** — Initial offline release with Multi-Wallet Finance, Habit Tracker, AES-256 Encrypted Vault, To-Do List, manual `.db` backup, and Eka floating assistant.

## Running Locally

1. Clone the repository:
   ```bash
   git clone https://github.com
   cd your_control
   ```
2. Install dependencies:
   ```bash
   flutter pub get
   ```
3. Place your quantized `.gguf` model into the designated local storage path on your Android device (or download it via the in-app setup).
4. Run in release mode for smooth on-device inference:
   ```bash
   flutter run --release
   ```

## Author & Creator

**Raka Faiza Billah | RF Digital Studio**  
RF Digital Studio adalah studio kreatif digital milik Raka Faiza Billah sebagai wadah berkarya serta memamerkan berbagai proyek teknologi, aplikasi, dan solusi digital di platform seperti Instagram, YouTube, dan portofolio web resmi.
