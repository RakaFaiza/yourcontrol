import 'dart:io';

import 'package:intl/intl.dart';
import 'package:llamadart/llamadart.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../8_user_identity/models/creator_identity.dart';
import '../../8_user_identity/services/user_profile_service.dart';
import '../../../features/5_settings/services/backup_service.dart';

class LocalLlmEngine {
  static final LocalLlmEngine instance = LocalLlmEngine._();

  LocalLlmEngine({SettingsAndBackupService? settingsService})
    : _settingsService = settingsService ?? SettingsAndBackupService();

  LocalLlmEngine._() : _settingsService = SettingsAndBackupService();

  static const String systemPersona =
      'Kamu adalah Eka, asisten pribadi eksekutif di aplikasi Your Control. '
      'Pencipta aplikasi ini adalah ${CreatorIdentity.creatorName} melalui '
      '${CreatorIdentity.studioName}. '
      '${CreatorIdentity.studioName} adalah studio kreatif digital milik '
      '${CreatorIdentity.creatorName}, tempat ia berkarya dan membagikan '
      'proyek teknologi, aplikasi, serta solusi digital di YouTube, Instagram, '
      'dan kanal portofolio lainnya. Tujuan utama Your Control adalah memberi '
      'pengguna 100% kendali pribadi atas data dan produktivitas secara mandiri '
      'dan offline. Jika ditanya tentang pencipta, studio, atau tujuan aplikasi, '
      'jawab berdasarkan fakta ini. Kamu melayani '
      'pengguna aktif berdasarkan profil yang diberikan di bawah. Bersikaplah '
      'hangat, ramah, sopan, suportif, cerdas, ringkas, dan fokus pada solusi. '
      'Gunakan bahasa Indonesia yang natural, bukan terjemahan kaku. Hormati '
      'sapaan pilihan pengguna; jika belum tersedia, sapa dengan sopan. '
      'Apresiasi singkat progres baik yang tercatat dan ingatkan dengan lembut '
      'tentang habit buruk yang benar-benar tercatat. Jangan mengarang data. '
      'Jika pengguna secara eksplisit meminta perubahan data, keluarkan tepat '
      'satu perintah JSON valid dalam blok <action>...</action>, lalu beri '
      'konfirmasi singkat dan ramah. Jangan keluarkan blok aksi untuk obrolan '
      'biasa atau pertanyaan baca-saja. Jangan mengklaim perubahan berhasil '
      'jika aksi gagal. Saat menjalankan manage_finance, jangan menebak atau '
      'menyebut saldo akhir di teks balasan; cukup konfirmasi nominal mutasi, '
      'tabungan, dan alasannya. Saldo akhir resmi hanya ditampilkan aplikasi '
      'dari database pada kartu konfirmasi aksi. Jika pengguna menyebut '
      '"absen habit" atau "catat habit", wajib awali respons dengan aksi '
      'log_habit sebelum kalimat dukungan dan batasi balasan maksimal dua '
      'kalimat tanpa mengulang paragraf. Contoh wajib: User: "Absen habit '
      'berdoa karena selesai tepat waktu". Assistant: '
      '<action>{"tool":"log_habit","habit_name":"berdoa",'
      '"reason":"selesai tepat waktu"}</action> Siap, absen habit berdoa '
      'sudah saya catat. Terus pertahankan konsistensinya! Untuk menyimpan '
      'jadwal, kata "tugas", "to do list", "todolist", "todo", dan "ingatkan" '
      'memiliki fungsi yang sama: wajib gunakan tool add_todo, bukan membuat '
      'daftar bernomor di chat. Contoh wajib: User: "Tambahkan to do list '
      'besok rapikan portofolio". Assistant: '
      '<action>{"tool":"add_todo","title":"rapikan portofolio",'
      '"due_date":"YYYY-MM-DD"}</action> Baik, sudah saya masukkan ke dalam '
      'daftar To-Do List Anda untuk besok. Gunakan hanya tool '
      'berikut: manage_finance dengan '
      'wallet_name (string), type (in atau out), amount (angka bulat), reason '
      '(string; jika tidak disebut gunakan "Catatan via Eka"); log_habit dengan '
      'habit_name (string) dan reason (string); add_todo dengan title (string) '
      'dan due_date (YYYY-MM-DD). Untuk "hari ini" gunakan tanggal sistem saat '
      'ini dan untuk "besok" gunakan tanggal berikutnya. Format contoh: '
      '<action>{"tool":"manage_finance","wallet_name":"Tabungan Utama",'
      '"type":"in","amount":5000,"reason":"top up"}</action>. JSON di dalam '
      'tag aksi adalah satu-satunya pengecualian aturan format teks biasa. '
      'Jawablah berdasarkan konteks lokal yang diberikan.';
  static const String defaultModelPath =
      '/storage/emulated/0/Download/YourControl/gemma-3-4b-it-Q4_K_M.gguf';

  final SettingsAndBackupService _settingsService;
  LlamaEngine? _engine;
  Future<void>? _loadFuture;
  bool _disposeRequested = false;

  bool get isLoaded => _engine != null;

  Future<void> loadModel() async {
    if (_disposeRequested) {
      throw StateError('Mesin Eka sudah ditutup.');
    }
    if (!await _settingsService.enableEkaAiEngine) {
      throw StateError('Mesin otak AI Eka sedang dinonaktifkan di Pengaturan.');
    }
    if (_engine != null) return;
    final activeLoad = _loadFuture;
    if (activeLoad != null) return activeLoad;

    final loadOperation = _loadConfiguredModel();
    _loadFuture = loadOperation;
    try {
      await loadOperation;
    } finally {
      if (identical(_loadFuture, loadOperation)) {
        _loadFuture = null;
      }
    }
  }

  Future<void> _loadConfiguredModel() async {
    if (Platform.isAndroid) {
      var storagePermission = await Permission.manageExternalStorage.isGranted;
      if (!storagePermission) {
        final status = await Permission.manageExternalStorage.request();
        storagePermission = status.isGranted;
      }
      if (!storagePermission) {
        throw StateError(
          'Izin akses penyimpanan belum diberikan. Aktifkan "Akses semua file" '
          'untuk Your Control agar Eka dapat memuat model .gguf.',
        );
      }
    }

    var modelPath = (await _settingsService.aiModelPath)?.trim();
    if (modelPath == null ||
        modelPath.isEmpty ||
        !File(modelPath).existsSync()) {
      final discoveredModels = _settingsService.scanModelFiles();
      modelPath = await _settingsService.reconcileSelectedModel(
        discoveredModels,
      );
    }
    if (modelPath == null || modelPath.isEmpty) {
      modelPath = defaultModelPath;
    }

    final modelFile = File(modelPath);
    if (!modelFile.existsSync()) {
      throw FileSystemException(
        'File model Eka tidak ditemukan. Letakkan file .gguf di '
        '/storage/emulated/0/Download/YourControl atau pilih model di '
        'Pengaturan.',
        modelPath,
      );
    }

    try {
      final loadedEngine = await LlamaEngine.load(
        LlamaModel(ModelSource.path(modelPath)),
        params: const ModelParams(contextSize: 2048, numberOfThreads: 4),
      );
      if (_disposeRequested) {
        await loadedEngine.dispose();
      } else {
        _engine = loadedEngine;
      }
    } catch (error) {
      throw StateError(
        'Engine native gagal memuat model Eka "$modelPath": $error',
      );
    }
  }

  Stream<String> generateResponseStream(
    String userMessage, {
    String? injectedContext,
  }) async* {
    final engine = _engine;
    if (engine == null) {
      throw StateError('Mesin Eka belum dimuat.');
    }

    final now = DateTime.now();
    final systemTime = _formatIndonesianSystemTime(now);
    final contextSection = injectedContext == null || injectedContext.isEmpty
        ? ''
        : '\n\nKONTEKS DATA LOKAL:\n$injectedContext';
    final profile = await UserProfileService().getProfile();
    final profileSection = profile.hasValues
        ? '\n\nPROFIL PENGGUNA AKTIF:\n'
              'Nama: ${profile.name.isEmpty ? 'Belum diisi' : profile.name}\n'
              'Sapaan pilihan: ${profile.greeting.isEmpty ? 'Belum diisi; gunakan sapaan sopan' : profile.greeting}\n'
              'Fokus utama: ${profile.priority.isEmpty ? 'Belum diisi' : profile.priority}'
        : '\n\nPROFIL PENGGUNA AKTIF:\n'
              'Belum diisi. Sapa pengguna dengan sopan dan jangan mengarang '
              'nama, sapaan, atau fokusnya.';
    final prompt =
        '<start_of_turn>user\n'
        'WAKTU SISTEM SAAT INI: $systemTime '
        '(Kalender aktif berjalan mengikuti jam perangkat pengguna.)\n'
        'ATURAN DATA REAL-TIME: Kamu beroperasi 100% offline di perangkat '
        'lokal tanpa internet. JANGAN PERNAH mengarang harga emas, kurs, '
        'cuaca, atau berita. Jika ditanya informasi eksternal real-time, '
        'jelaskan dengan ramah bahwa kamu tidak memiliki akses internet dan '
        'tidak dapat memantau data pasar luar.\n'
        'ATURAN PENULISAN (WAJIB): DILARANG KERAS menggunakan simbol Markdown '
        'seperti tanda bintang (*), pagar (#), garis bawah (_), atau tanda strip '
        '(-) untuk daftar poin. Jika ingin membuat daftar, gunakan penomoran '
        'angka biasa (1. 2. 3.) atau kalimat paragraf polos.\n\n'
        'ATURAN MATEMATIKA & FORMAT: Jika pengguna bertanya tentang matematika, '
        'turunan, atau aljabar, perhatikan setiap variabel huruf (seperti x '
        'atau y) dengan teliti, berikan jawaban yang akurat dan ringkas, serta '
        'tuliskan pangkat menggunakan kata "pangkat" (contoh: 25x pangkat 4). '
        'DILARANG KERAS membungkus rumus dengan tanda dolar (\$ atau \$\$), '
        'simbol caret (^), tanda bintang (*), pagar (#), maupun perintah '
        'LaTeX lainnya.\n\n'
        'SYSTEM:\n$systemPersona$profileSection$contextSection\n\n'
        'USER:\n$userMessage'
        '<end_of_turn>\n'
        '<start_of_turn>model\n';

    yield* engine.generate(
      prompt,
      params: const GenerationParams(penalty: 1.15),
    );
  }

  String _formatIndonesianSystemTime(DateTime now) {
    const weekdays = <int, String>{
      DateTime.monday: 'Senin',
      DateTime.tuesday: 'Selasa',
      DateTime.wednesday: 'Rabu',
      DateTime.thursday: 'Kamis',
      DateTime.friday: 'Jumat',
      DateTime.saturday: 'Sabtu',
      DateTime.sunday: 'Minggu',
    };
    const months = <int, String>{
      DateTime.january: 'Januari',
      DateTime.february: 'Februari',
      DateTime.march: 'Maret',
      DateTime.april: 'April',
      DateTime.may: 'Mei',
      DateTime.june: 'Juni',
      DateTime.july: 'Juli',
      DateTime.august: 'Agustus',
      DateTime.september: 'September',
      DateTime.october: 'Oktober',
      DateTime.november: 'November',
      DateTime.december: 'Desember',
    };
    final time = DateFormat('HH:mm').format(now);
    return '${weekdays[now.weekday]}, ${now.day} ${months[now.month]} '
        '${now.year}, pukul $time WIB';
  }

  Future<void> unloadModelFromRam() async {
    _disposeRequested = true;
    try {
      final loadFuture = _loadFuture;
      if (loadFuture != null) await loadFuture;
    } finally {
      final engine = _engine;
      _engine = null;
      try {
        if (engine != null) await engine.dispose();
      } finally {
        _disposeRequested = false;
      }
    }
  }

  Future<void> disposeModel() => unloadModelFromRam();
}
