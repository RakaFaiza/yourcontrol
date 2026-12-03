import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';

class BackupExportResult {
  const BackupExportResult({
    required this.backupPath,
    required this.savedToDownloads,
    this.downloadsPath,
  });

  final String backupPath;
  final bool savedToDownloads;
  final String? downloadsPath;
}

class EkaLaunchRequest {
  const EkaLaunchRequest({required this.mode, this.prompt});

  final String mode;
  final String? prompt;
}

class SettingsAndBackupService {
  SettingsAndBackupService({
    DatabaseHelper? databaseHelper,
    SharedPreferences? preferences,
  }) : _databaseHelper = databaseHelper ?? DatabaseHelper.instance,
       _preferences = preferences == null
           ? SharedPreferences.getInstance()
           : Future.value(preferences);

  static const _allowDeviceControlKey = 'allow_ai_device_control';
  static const _allowDataAccessKey = 'allow_ai_data_access';
  static const _enableVoiceResponseKey = 'enable_ai_voice_response';
  static const _enableEkaAiEngineKey = 'enable_eka_ai_engine';
  static const _aiModelPathKey = 'ai_model_path';
  static const _selectedTtsVoiceKey = 'selectedTtsVoice';
  static const _selectedTtsVoiceLocaleKey = 'selected_tts_voice_locale';
  static const _enableSystemFloatingOrbKey = 'enable_system_floating_orb';
  static const _openEkaChatKey = 'open_eka_chat';
  static const _openEkaChatPromptKey = 'open_eka_chat_prompt';
  static const _launchModeKey = 'launch_mode';
  static const launchModeChat = 'chat';
  static const launchModeVoiceWake = 'voice_wake';
  static const String modelsDirPath =
      '/storage/emulated/0/Download/YourControl';

  static const _requiredTables = [
    'todos',
    'savings_accounts',
    'transactions',
    'habits',
    'habit_logs',
    'secret_notes',
  ];

  final DatabaseHelper _databaseHelper;
  final Future<SharedPreferences> _preferences;

  Future<bool> get allowAiDeviceControl async =>
      (await _preferences).getBool(_allowDeviceControlKey) ?? true;

  Future<bool> get allowAiDataAccess async =>
      (await _preferences).getBool(_allowDataAccessKey) ?? true;

  Future<bool> get enableAiVoiceResponse async =>
      (await _preferences).getBool(_enableVoiceResponseKey) ?? true;

  Future<bool> get enableEkaAiEngine async =>
      (await _preferences).getBool(_enableEkaAiEngineKey) ?? true;

  Future<String?> get aiModelPath async =>
      (await _preferences).getString(_aiModelPathKey);

  Future<String?> get selectedTtsVoice async =>
      (await _preferences).getString(_selectedTtsVoiceKey);

  Future<String?> get selectedTtsVoiceLocale async =>
      (await _preferences).getString(_selectedTtsVoiceLocaleKey);

  Future<bool> get enableSystemFloatingOrb async =>
      (await _preferences).getBool(_enableSystemFloatingOrbKey) ?? false;

  Future<void> setAllowAiDeviceControl(bool value) =>
      _setBool(_allowDeviceControlKey, value);

  Future<void> setAllowAiDataAccess(bool value) =>
      _setBool(_allowDataAccessKey, value);

  Future<void> setEnableAiVoiceResponse(bool value) =>
      _setBool(_enableVoiceResponseKey, value);

  Future<void> setEnableEkaAiEngine(bool value) =>
      _setBool(_enableEkaAiEngineKey, value);

  Future<void> setEnableSystemFloatingOrb(bool value) =>
      _setBool(_enableSystemFloatingOrbKey, value);

  Future<void> requestOpenEkaChat({String? prompt}) async {
    await requestEkaLaunch(mode: launchModeChat, prompt: prompt);
  }

  Future<void> requestEkaLaunch({
    required String mode,
    String? prompt,
  }) async {
    if (mode != launchModeChat && mode != launchModeVoiceWake) {
      throw ArgumentError.value(mode, 'mode', 'Mode peluncuran Eka tidak valid.');
    }

    final preferences = await _preferences;
    final modeSaved = await preferences.setString(_launchModeKey, mode);
    if (!modeSaved) {
      throw StateError('Mode peluncuran Eka gagal disimpan.');
    }
    if (prompt != null) {
      final promptSaved = await preferences.setString(
        _openEkaChatPromptKey,
        prompt,
      );
      if (!promptSaved) {
        throw StateError('Perintah chat Eka gagal disimpan.');
      }
    } else {
      await preferences.remove(_openEkaChatPromptKey);
    }
    await preferences.remove(_openEkaChatKey);
  }

  Future<EkaLaunchRequest?> consumeEkaLaunchRequest() async {
    final preferences = await _preferences;
    await preferences.reload();
    final mode = preferences.getString(_launchModeKey);
    final legacyRequest = preferences.getBool(_openEkaChatKey) ?? false;
    if (mode == null && !legacyRequest) return null;

    final prompt = preferences.getString(_openEkaChatPromptKey);
    final modeRemoved = await preferences.remove(_launchModeKey);
    final promptRemoved = await preferences.remove(_openEkaChatPromptKey);
    final legacyFlagRemoved = await preferences.remove(_openEkaChatKey);
    if (!modeRemoved || !promptRemoved || !legacyFlagRemoved) {
      throw StateError('Permintaan peluncuran Eka gagal dihapus.');
    }
    return EkaLaunchRequest(
      mode: mode ?? launchModeChat,
      prompt: prompt,
    );
  }

  Future<String?> consumeOpenEkaChatRequest() async {
    final request = await consumeEkaLaunchRequest();
    return request?.mode == launchModeChat ? request!.prompt ?? '' : null;
  }

  Future<void> setSelectedTtsVoice(String name, String locale) async {
    final preferences = await _preferences;
    final nameSaved = await preferences.setString(_selectedTtsVoiceKey, name);
    final localeSaved = await preferences.setString(
      _selectedTtsVoiceLocaleKey,
      locale,
    );
    if (!nameSaved || !localeSaved) {
      throw StateError('Profil suara Eka gagal disimpan.');
    }
  }

  Future<void> _setBool(String key, bool value) async {
    final saved = await (await _preferences).setBool(key, value);
    if (!saved) {
      throw StateError('Preferensi aplikasi gagal disimpan.');
    }
  }

  List<String> scanModelFiles() {
    if (!Platform.isAndroid) {
      throw UnsupportedError(
        'Pemindaian folder model langsung hanya tersedia di Android.',
      );
    }
    final modelsDirectory = Directory(modelsDirPath);
    if (!modelsDirectory.existsSync()) {
      modelsDirectory.createSync(recursive: true);
    }
    final entities = modelsDirectory.listSync(followLinks: false);
    final modelPaths =
        entities
            .whereType<File>()
            .map((file) => file.path)
            .where((filePath) => filePath.toLowerCase().endsWith('.gguf'))
            .toList()
          ..sort(
            (first, second) =>
                first.toLowerCase().compareTo(second.toLowerCase()),
          );
    return List<String>.unmodifiable(modelPaths);
  }

  Future<String?> reconcileSelectedModel(List<String> discoveredModels) async {
    final preferences = await _preferences;
    final currentPath = preferences.getString(_aiModelPathKey);
    if (currentPath != null && discoveredModels.contains(currentPath)) {
      return currentPath;
    }

    if (discoveredModels.isEmpty) {
      await preferences.remove(_aiModelPathKey);
      return null;
    }

    final defaultPath = discoveredModels.first;
    final saved = await preferences.setString(_aiModelPathKey, defaultPath);
    if (!saved) {
      throw StateError('Model Eka gagal dipilih secara otomatis.');
    }
    return defaultPath;
  }

  Future<void> selectAiModel(String modelPath) async {
    if (!modelPath.toLowerCase().endsWith('.gguf')) {
      throw const FormatException('File harus berformat .gguf.');
    }
    if (!File(modelPath).existsSync()) {
      throw FileSystemException('File model tidak ditemukan.', modelPath);
    }

    final discoveredModels = scanModelFiles();
    if (!discoveredModels.contains(modelPath)) {
      throw ArgumentError.value(
        modelPath,
        'modelPath',
        'Pilih model dari folder $modelsDirPath.',
      );
    }
    final saved = await (await _preferences).setString(
      _aiModelPathKey,
      modelPath,
    );
    if (!saved) {
      throw StateError('Model Eka gagal disimpan.');
    }
  }

  Future<bool> requestModelFolderPermission() async {
    if (!Platform.isAndroid) return false;
    final status = await Permission.manageExternalStorage.request();
    return status.isGranted;
  }

  Future<void> clearTemporaryCache() async {
    final temporaryDirectory = await getTemporaryDirectory();
    final supportDirectory = await getApplicationSupportDirectory();

    try {
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        await FilePicker.platform.clearTemporaryFiles();
      }
    } finally {
      final entries = await temporaryDirectory
          .list(followLinks: false)
          .toList();
      for (final entry in entries) {
        await _deleteTemporaryEntry(entry, supportDirectory.path);
      }
    }
  }

  Future<void> _deleteTemporaryEntry(
    FileSystemEntity entry,
    String protectedPath,
  ) async {
    if (_isSameOrAncestorOfPath(entry.path, protectedPath) &&
        path.equals(
          path.normalize(entry.path),
          path.normalize(protectedPath),
        )) {
      return;
    }

    if (entry is Link) {
      await entry.delete();
      return;
    }
    if (entry is Directory) {
      final children = await entry.list(followLinks: false).toList();
      for (final child in children) {
        await _deleteTemporaryEntry(child, protectedPath);
      }
      if (!_isSameOrAncestorOfPath(entry.path, protectedPath)) {
        await entry.delete();
      }
      return;
    }
    await entry.delete();
  }

  bool _isSameOrAncestorOfPath(String directoryPath, String targetPath) {
    final relativePath = path.relative(
      path.normalize(targetPath),
      from: path.normalize(directoryPath),
    );
    return relativePath == '.' ||
        (!path.isAbsolute(relativePath) &&
            relativePath != '..' &&
            !relativePath.startsWith('..${path.separator}'));
  }

  Future<BackupExportResult> exportDatabaseBackup() async {
    final sourcePath = await _databaseHelper.databaseFilePath;
    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      throw FileSystemException(
        'Database aplikasi belum tersedia.',
        sourcePath,
      );
    }

    await _databaseHelper.close();
    String? backupPath;
    try {
      final timestamp = DateFormat('yyyy-MM-dd_HHmm').format(DateTime.now());
      final temporaryDirectory = Directory.systemTemp;
      backupPath = await _createUniqueBackupPath(temporaryDirectory, timestamp);
      await sourceFile.copy(backupPath);

      String? downloadsPath;
      if (!kIsWeb && Platform.isAndroid) {
        final destinationPath = path.join(
          '/storage/emulated/0/Download',
          path.basename(backupPath),
        );
        try {
          await File(backupPath).copy(destinationPath);
          downloadsPath = destinationPath;
        } on FileSystemException {
          // Scoped storage may deny direct writes; sharing still provides the
          // Android system picker and supported cloud destinations.
        }
      }

      await Share.shareXFiles(
        [XFile(backupPath)],
        subject: 'Your Control Database Backup',
        text: 'Cadangan database Your Control.',
      );

      return BackupExportResult(
        backupPath: backupPath,
        savedToDownloads: downloadsPath != null,
        downloadsPath: downloadsPath,
      );
    } finally {
      await _databaseHelper.initialize();
    }
  }

  Future<String> _createUniqueBackupPath(
    Directory directory,
    String timestamp,
  ) async {
    var suffix = 0;
    while (true) {
      final suffixText = suffix == 0
          ? ''
          : '_${suffix.toString().padLeft(2, '0')}';
      final candidate = path.join(
        directory.path,
        'YourControl_Backup_$timestamp$suffixText.db',
      );
      if (!await File(candidate).exists()) return candidate;
      suffix++;
    }
  }

  Future<bool> restoreDatabaseBackup() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      allowMultiple: false,
      withData: false,
    );
    if (result == null || result.files.isEmpty) return false;

    final pickedFile = result.files.single;
    final pickedPath = pickedFile.path;
    if (pickedPath == null || pickedPath.isEmpty) {
      throw StateError('Lokasi file backup tidak dapat diakses.');
    }
    if (!pickedPath.toLowerCase().endsWith('.db')) {
      throw Exception('File harus berformat .db');
    }

    final selectedFile = File(pickedPath);
    if (!await selectedFile.exists()) {
      throw FileSystemException('File backup tidak ditemukan.', pickedPath);
    }
    await _validateBackup(selectedFile);

    final activeDatabasePath = await _databaseHelper.databaseFilePath;
    final activeDatabaseFile = File(activeDatabasePath);
    final tempDirectory = Directory.systemTemp;
    final restoreId = DateTime.now().microsecondsSinceEpoch;
    final stagedPath = path.join(
      tempDirectory.path,
      'your_control_restore_$restoreId.db',
    );
    final rollbackPath = path.join(
      tempDirectory.path,
      'your_control_rollback_$restoreId.db',
    );
    await selectedFile.copy(stagedPath);

    var hasPreviousDatabase = false;
    await _databaseHelper.close();
    try {
      if (await activeDatabaseFile.exists()) {
        await activeDatabaseFile.copy(rollbackPath);
        hasPreviousDatabase = true;
      }

      await File(stagedPath).copy(activeDatabasePath);
      await _databaseHelper.initialize();
      await _deleteIfExists(File(rollbackPath));
      return true;
    } catch (restoreError) {
      await _databaseHelper.close();
      if (hasPreviousDatabase) {
        try {
          await File(rollbackPath).copy(activeDatabasePath);
          await _databaseHelper.initialize();
        } catch (rollbackError) {
          throw StateError(
            'Restore gagal ($restoreError), dan pemulihan database '
            'sebelumnya juga gagal ($rollbackError).',
          );
        }
      }
      rethrow;
    } finally {
      await _deleteIfExists(File(stagedPath));
      await _deleteIfExists(File(rollbackPath));
      await _databaseHelper.initialize();
    }
  }

  Future<void> _validateBackup(File file) async {
    final validationDatabase = await openDatabase(
      file.path,
      readOnly: true,
      singleInstance: false,
    );
    try {
      final integrityRows = await validationDatabase.rawQuery(
        'PRAGMA integrity_check',
      );
      if (integrityRows.isEmpty || integrityRows.first.values.first != 'ok') {
        throw const FormatException('Database backup rusak.');
      }

      final tableRows = await validationDatabase.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final tableNames = tableRows.map((row) => row['name'] as String).toSet();
      final missingTables = _requiredTables
          .where((table) => !tableNames.contains(table))
          .toList();
      if (missingTables.isNotEmpty) {
        throw FormatException(
          'Database bukan backup Your Control yang lengkap. '
          'Tabel tidak ditemukan: ${missingTables.join(', ')}.',
        );
      }
    } finally {
      await validationDatabase.close();
    }
  }

  Future<void> _deleteIfExists(File file) async {
    if (await file.exists()) {
      await file.delete();
    }
  }
}
