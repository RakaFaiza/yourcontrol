import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as path;
import 'package:permission_handler/permission_handler.dart';

import '../../../core/constants/app_colors.dart';
import '../../6_ai_assistant/engine/local_llm_engine.dart';
import '../services/backup_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({this.settingsService, super.key});

  final SettingsAndBackupService? settingsService;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

String _voiceLabel(int index, _TtsVoice voice) {
  final name = voice.name.toLowerCase();
  final isLikelyMale =
      name.contains('idd') || name.contains('ide') || name.contains('male');
  final genderLabel = isLikelyMale ? ' (Pria)' : '';
  return 'Profil Suara ${index + 1}$genderLabel';
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final SettingsAndBackupService _service;
  final FlutterTts _tts = FlutterTts();
  late Future<_SettingsValues> _settings;
  bool _isBusy = false;
  bool? _allowAiDeviceControl;
  bool? _allowAiDataAccess;
  bool? _enableAiVoiceResponse;
  bool? _enableEkaAiEngine;
  bool? _enableSystemFloatingOrb;
  List<String> _modelPaths = const [];
  bool _isScanningModels = true;
  String? _modelScanError;
  List<_TtsVoice> _ttsVoices = const [];
  String? _selectedTtsVoiceId;
  String? _voiceLoadError;
  bool _isLoadingTtsVoices = true;

  @override
  void initState() {
    super.initState();
    _service = widget.settingsService ?? SettingsAndBackupService();
    _settings = _loadSettings();
    unawaited(_scanModels());
    unawaited(_loadTtsVoices());
    unawaited(_syncSystemFloatingOrb());
  }

  Future<void> _syncSystemFloatingOrb() async {
    try {
      final enabled = await _service.enableSystemFloatingOrb;
      final permissionGranted =
          enabled &&
          await FlutterOverlayWindow.isPermissionGranted().timeout(
            const Duration(seconds: 3),
          );
      if (enabled && !permissionGranted) {
        await _service.setEnableSystemFloatingOrb(false);
      }
      if (!mounted) return;
      setState(() {
        _enableSystemFloatingOrb = enabled && permissionGranted;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _enableSystemFloatingOrb = false;
      });
      _showMessage('Status tombol mengambang tidak dapat diperiksa: $error');
    }
  }

  Future<void> _setSystemFloatingOrb(bool enabled) async {
    if (!enabled) {
      final previousValue = _enableSystemFloatingOrb ?? true;
      setState(() => _enableSystemFloatingOrb = false);
      try {
        await _service.setEnableSystemFloatingOrb(false);
      } catch (error) {
        if (mounted) {
          setState(() => _enableSystemFloatingOrb = previousValue);
          _showMessage('Pengaturan tombol mengambang gagal disimpan: $error');
        }
        return;
      }

      try {
        final isActive = await FlutterOverlayWindow.isActive().timeout(
          const Duration(seconds: 2),
        );
        if (isActive) {
          await FlutterOverlayWindow.closeOverlay().timeout(
            const Duration(seconds: 2),
          );
        }
      } catch (_) {}
      return;
    }

    try {
      var permissionGranted = await FlutterOverlayWindow.isPermissionGranted()
          .timeout(const Duration(seconds: 3));
      if (!permissionGranted) {
        permissionGranted =
            await FlutterOverlayWindow.requestPermission().timeout(
              const Duration(seconds: 3),
            ) ??
            false;
      }
      if (!permissionGranted) {
        throw StateError(
          'Izin "Tampilkan di atas aplikasi lain" belum diberikan.',
        );
      }
      final microphonePermission = await Permission.microphone
          .request()
          .timeout(const Duration(seconds: 3));
      if (!microphonePermission.isGranted) {
        throw StateError('Izin mikrofon belum diberikan.');
      }
      await _service.setEnableSystemFloatingOrb(true);
      if (mounted) {
        setState(() => _enableSystemFloatingOrb = true);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _enableSystemFloatingOrb = false);
        _showMessage('Pengaturan tombol mengambang gagal: $error');
      }
    }
  }

  Future<void> _setEkaAiEngine(bool enabled) async {
    final previousValue = _enableEkaAiEngine ?? true;
    setState(() => _enableEkaAiEngine = enabled);
    try {
      await _service.setEnableEkaAiEngine(enabled);
      if (!enabled) {
        unawaited(_unloadEkaAiEngine());
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _enableEkaAiEngine = previousValue);
      _showMessage('Pengaturan mesin otak Eka gagal disimpan: $error');
    }
  }

  Future<void> _unloadEkaAiEngine() async {
    try {
      await LocalLlmEngine.instance.unloadModelFromRam();
    } catch (error) {
      if (mounted) {
        _showMessage('Model Eka gagal dilepas dari RAM: $error');
      }
    }
  }

  Future<void> _loadTtsVoices() async {
    try {
      final rawVoices = await _tts.getVoices;
      if (rawVoices is! List) {
        throw StateError('Daftar voice dari Android tidak valid.');
      }
      final voices = rawVoices
          .whereType<Map>()
          .map((voice) {
            final name = voice['name']?.toString().trim() ?? '';
            final locale = voice['locale']?.toString().trim() ?? '';
            return _TtsVoice(name: name, locale: locale);
          })
          .where(
            (voice) =>
                voice.name.isNotEmpty &&
                voice.locale.toLowerCase().startsWith('id'),
          )
          .toList(growable: false);
      if (voices.isEmpty) {
        throw StateError('Tidak ada voice bahasa Indonesia di perangkat.');
      }

      final savedName = await _service.selectedTtsVoice;
      final savedLocale = await _service.selectedTtsVoiceLocale;
      var selected = voices.where(
        (voice) => voice.name == savedName && voice.locale == savedLocale,
      );
      var selectedVoice = selected.isEmpty ? null : selected.first;
      var usingAutomaticSelection = selectedVoice == null;
      if (selectedVoice == null && savedName != null) {
        selected = voices.where((voice) => voice.name == savedName);
        selectedVoice = selected.isEmpty ? null : selected.first;
        usingAutomaticSelection = selectedVoice == null;
      }

      selectedVoice ??= _preferredIndonesianVoice(voices);
      if (usingAutomaticSelection) {
        await _service.setSelectedTtsVoice(
          selectedVoice.name,
          selectedVoice.locale,
        );
      }
      if (!mounted) return;
      setState(() {
        _ttsVoices = voices;
        _selectedTtsVoiceId = selectedVoice!.id;
        _isLoadingTtsVoices = false;
        _voiceLoadError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _voiceLoadError = '$error';
        _isLoadingTtsVoices = false;
      });
    }
  }

  _TtsVoice _preferredIndonesianVoice(List<_TtsVoice> voices) {
    for (final voice in voices) {
      final name = voice.name.toLowerCase();
      if (name.contains('idd') ||
          name.contains('ide') ||
          name.contains('male')) {
        return voice;
      }
    }
    return voices.length > 1 ? voices[1] : voices.first;
  }

  Future<void> _selectTtsVoice(String? voiceId) async {
    if (voiceId == null) return;
    final selected = _ttsVoices.where((voice) => voice.id == voiceId);
    if (selected.isEmpty) return;
    final voice = selected.first;
    try {
      await _service.setSelectedTtsVoice(voice.name, voice.locale);
      if (!mounted) return;
      setState(() => _selectedTtsVoiceId = voice.id);
      _showMessage('Profil suara Eka berhasil disimpan.');
    } catch (error) {
      if (mounted) _showMessage('Profil suara Eka gagal disimpan: $error');
    }
  }

  Future<void> _testTtsVoice() async {
    final voiceId = _selectedTtsVoiceId;
    if (voiceId == null) return;
    final selected = _ttsVoices.where((voice) => voice.id == voiceId);
    if (selected.isEmpty) return;
    final voice = selected.first;
    try {
      await _tts.setLanguage('id-ID');
      await _tts.setVoice({'name': voice.name, 'locale': voice.locale});
      await _tts.setPitch(0.92);
      await _tts.setSpeechRate(0.50);
      await _tts.speak('Selamat pagi Tuan Raka. Saya Eka, siap melayani Anda.');
    } catch (error) {
      if (mounted) _showMessage('Tes suara Eka gagal: $error');
    }
  }

  Future<_SettingsValues> _loadSettings() async {
    final values = await Future.wait<Object?>([
      _service.allowAiDeviceControl,
      _service.allowAiDataAccess,
      _service.enableAiVoiceResponse,
      _service.enableEkaAiEngine,
      _service.aiModelPath,
      _service.enableSystemFloatingOrb,
    ]);
    return _SettingsValues(
      allowAiDeviceControl: values[0] as bool,
      allowAiDataAccess: values[1] as bool,
      enableAiVoiceResponse: values[2] as bool,
      enableEkaAiEngine: values[3] as bool,
      aiModelPath: values[4] as String?,
      enableSystemFloatingOrb: values[5] as bool,
    );
  }

  void _reloadSettings() {
    final nextSettings = _loadSettings();
    setState(() {
      _settings = nextSettings;
    });
  }

  Future<void> _scanModels() async {
    if (mounted) {
      setState(() {
        _isScanningModels = true;
        _modelScanError = null;
      });
    }
    try {
      final modelPaths = _service.scanModelFiles();
      await _service.reconcileSelectedModel(modelPaths);
      if (!mounted) return;
      setState(() {
        _modelPaths = modelPaths;
        _isScanningModels = false;
      });
      _reloadSettings();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _modelScanError = '$error';
        _modelPaths = const [];
        _isScanningModels = false;
      });
    }
  }

  Future<void> _requestStoragePermission() async {
    setState(() => _isBusy = true);
    try {
      final granted = await _service.requestModelFolderPermission();
      if (!mounted) return;
      if (granted) {
        await _scanModels();
      } else {
        _showMessage(
          'Izin penyimpanan belum diberikan. Aktifkan akses semua file untuk '
          'Your Control melalui Pengaturan Android.',
        );
      }
    } catch (error) {
      if (mounted) _showMessage('Izin penyimpanan gagal diminta: $error');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _selectAiModel(String? modelPath) async {
    if (modelPath == null) return;
    try {
      await _service.selectAiModel(modelPath);
      if (!mounted) return;
      _reloadSettings();
      _showMessage('Model Eka berhasil dipilih.');
    } catch (error) {
      if (mounted) _showMessage('Model Eka gagal dipilih: $error');
    }
  }

  Future<void> _exportBackup() async {
    setState(() => _isBusy = true);
    try {
      final result = await _service.exportDatabaseBackup();
      if (!mounted) return;
      final message = result.savedToDownloads
          ? 'Backup dibuat dan disimpan di Download, serta siap dibagikan.'
          : 'Backup dibuat dan dibuka melalui menu berbagi Android.';
      _showMessage(message);
    } catch (error) {
      if (mounted) _showMessage('Backup gagal dibuat: $error');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _restoreBackup() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: Colors.deepOrange,
          size: 38,
        ),
        title: const Text('Pulihkan data?'),
        content: const Text(
          'Data saat ini akan digantikan oleh isi file backup. '
          'Pastikan Anda memilih file backup Your Control yang benar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: Colors.deepOrange),
            child: const Text('Pilih Backup'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isBusy = true);
    try {
      final restored = await _service.restoreDatabaseBackup();
      if (!mounted) return;
      if (restored) {
        _showMessage('Data berhasil dipulihkan dari backup.');
      }
    } catch (error) {
      if (mounted) _showMessage('Pemulihan data gagal: $error');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  void dispose() {
    unawaited(_tts.stop());
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Pengaturan & Kontrol',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<_SettingsValues>(
          future: _settings,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: AppColors.electricBlue),
              );
            }
            if (snapshot.hasError) {
              return _SettingsError(
                error: snapshot.error!,
                onRetry: _reloadSettings,
              );
            }

            final values = snapshot.data!;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                _SettingsCard(
                  title: 'Kendali AI Lokal ("Eka")',
                  icon: Icons.tune_rounded,
                  child: Column(
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        activeThumbColor: AppColors.electricBlue,
                        title: const Text(
                          'Aktifkan Mesin Otak AI (Eka)',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: const Text(
                          'Menjaga Eka tetap siaga di RAM agar buka chat '
                          'instan. Matikan untuk menghemat ~2.5 GB RAM.',
                        ),
                        value: _enableEkaAiEngine ?? values.enableEkaAiEngine,
                        onChanged: _isBusy ? null : _setEkaAiEngine,
                      ),
                      const Divider(height: 1, color: AppColors.border),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        activeThumbColor: AppColors.electricBlue,
                        title: const Text(
                          'Izinkan Eka Mengontrol HP',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: const Text(
                          'Buka aplikasi lain & eksekusi perintah sistem Android',
                        ),
                        value:
                            _allowAiDeviceControl ??
                            values.allowAiDeviceControl,
                        onChanged: _isBusy
                            ? null
                            : (bool value) async {
                                try {
                                  await _service.setAllowAiDeviceControl(value);
                                  if (!mounted) return;
                                  setState(() {
                                    _allowAiDeviceControl = value;
                                  });
                                } catch (error) {
                                  if (mounted) {
                                    _showMessage(
                                      'Pengaturan gagal disimpan: $error',
                                    );
                                  }
                                }
                              },
                      ),
                      const Divider(height: 1, color: AppColors.border),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        activeThumbColor: AppColors.electricBlue,
                        title: const Text(
                          'Izinkan Eka Membaca Data Pribadi',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: const Text(
                          'Akses ke To-Do List, Keuangan, dan Habit Tracker. '
                          'Catatan Rahasia tetap terisolasi',
                        ),
                        value: _allowAiDataAccess ?? values.allowAiDataAccess,
                        onChanged: _isBusy
                            ? null
                            : (bool value) async {
                                try {
                                  await _service.setAllowAiDataAccess(value);
                                  if (!mounted) return;
                                  setState(() {
                                    _allowAiDataAccess = value;
                                  });
                                } catch (error) {
                                  if (mounted) {
                                    _showMessage(
                                      'Pengaturan gagal disimpan: $error',
                                    );
                                  }
                                }
                              },
                      ),
                      const Divider(height: 1, color: AppColors.border),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        activeThumbColor: AppColors.electricBlue,
                        title: const Text(
                          'Respons Suara Otomatis (TTS)',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: const Text(
                          'Eka membacakan jawaban secara langsung',
                        ),
                        value:
                            _enableAiVoiceResponse ??
                            values.enableAiVoiceResponse,
                        onChanged: _isBusy
                            ? null
                            : (bool value) async {
                                try {
                                  await _service.setEnableAiVoiceResponse(
                                    value,
                                  );
                                  if (!mounted) return;
                                  setState(() {
                                    _enableAiVoiceResponse = value;
                                  });
                                } catch (error) {
                                  if (mounted) {
                                    _showMessage(
                                      'Pengaturan gagal disimpan: $error',
                                    );
                                  }
                                }
                              },
                      ),
                      const Divider(height: 1, color: AppColors.border),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        activeThumbColor: AppColors.electricBlue,
                        title: const Text(
                          'Tombol Mengambang Eksternal (Luar Aplikasi)',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: const Text(
                          'Tampilkan bola kendali Eka di layar utama HP & di '
                          'atas aplikasi lain',
                        ),
                        value:
                            _enableSystemFloatingOrb ??
                            values.enableSystemFloatingOrb,
                        onChanged: _isBusy ? null : _setSystemFloatingOrb,
                      ),
                      const Divider(height: 1, color: AppColors.border),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Karakter Suara Eka',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    initialValue:
                                        _ttsVoices.any(
                                          (voice) =>
                                              voice.id == _selectedTtsVoiceId,
                                        )
                                        ? _selectedTtsVoiceId
                                        : null,
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      border: OutlineInputBorder(),
                                    ),
                                    hint: Text(
                                      _isLoadingTtsVoices
                                          ? 'Mencari voice Indonesia...'
                                          : 'Voice Indonesia tidak tersedia',
                                    ),
                                    items: _ttsVoices.indexed
                                        .map(
                                          (entry) => DropdownMenuItem<String>(
                                            value: entry.$2.id,
                                            child: Text(
                                              _voiceLabel(entry.$1, entry.$2),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        )
                                        .toList(growable: false),
                                    onChanged: _isLoadingTtsVoices
                                        ? null
                                        : _selectTtsVoice,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                TextButton.icon(
                                  onPressed:
                                      _selectedTtsVoiceId == null ||
                                          _isLoadingTtsVoices
                                      ? null
                                      : _testTtsVoice,
                                  icon: const Icon(
                                    Icons.play_arrow_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Tes Suara'),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_voiceLoadError != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Voice tidak dapat dimuat: $_voiceLoadError',
                                style: const TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _SettingsCard(
                  title: 'Otak Model AI ("Eka")',
                  icon: Icons.psychology_alt_rounded,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        SettingsAndBackupService.modelsDirPath,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: AppColors.softWhite,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.memory_rounded,
                              color: AppColors.electricBlue,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                values.aiModelPath ??
                                    'Belum ada file model .gguf dipilih',
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_isScanningModels) ...[
                        const SizedBox(height: 14),
                        const LinearProgressIndicator(
                          color: AppColors.electricBlue,
                        ),
                      ],
                      if (_modelScanError != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          'Folder model belum dapat dibaca: $_modelScanError',
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      if (!_isScanningModels &&
                          _modelScanError == null &&
                          _modelPaths.isEmpty) ...[
                        const SizedBox(height: 10),
                        const Text(
                          'Belum ada model .gguf. Letakkan file model di folder '
                          'di atas, lalu scan ulang.',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                      if (_modelPaths.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: _modelPaths.contains(values.aiModelPath)
                              ? values.aiModelPath
                              : _modelPaths.first,
                          decoration: const InputDecoration(
                            labelText: 'Pilih model lokal',
                            border: OutlineInputBorder(),
                          ),
                          items: _modelPaths
                              .map(
                                (modelPath) => DropdownMenuItem<String>(
                                  value: modelPath,
                                  child: Text(
                                    path.basename(modelPath),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(growable: false),
                          onChanged: _isBusy ? null : _selectAiModel,
                        ),
                      ],
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        onPressed: _isBusy ? null : _requestStoragePermission,
                        icon: const Icon(Icons.folder_special_rounded),
                        label: const Text('Minta Izin Akses Penyimpanan'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _isBusy || _isScanningModels
                            ? null
                            : _scanModels,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Scan Ulang Folder Model'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _SettingsCard(
                  title: 'Cadangan & Pemulihan Data',
                  icon: Icons.backup_rounded,
                  child: Column(
                    children: [
                      _GradientButton(
                        onPressed: _isBusy ? null : _exportBackup,
                        icon: Icons.download_rounded,
                        label: 'Buat & Download Backup Manual',
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _isBusy ? null : _restoreBackup,
                        icon: const Icon(Icons.restore_rounded),
                        label: const Text('Pulihkan Data (Restore .db)'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                      ),
                      if (_isBusy) ...[
                        const SizedBox(height: 14),
                        const LinearProgressIndicator(
                          color: AppColors.electricBlue,
                          backgroundColor: AppColors.border,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const _AboutCard(),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TtsVoice {
  const _TtsVoice({required this.name, required this.locale});

  final String name;
  final String locale;

  String get id => '$locale::$name';
}

class _SettingsValues {
  const _SettingsValues({
    required this.allowAiDeviceControl,
    required this.allowAiDataAccess,
    required this.enableAiVoiceResponse,
    required this.enableEkaAiEngine,
    required this.aiModelPath,
    required this.enableSystemFloatingOrb,
  });

  final bool allowAiDeviceControl;
  final bool allowAiDataAccess;
  final bool enableAiVoiceResponse;
  final bool enableEkaAiEngine;
  final String? aiModelPath;
  final bool enableSystemFloatingOrb;
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.electricBlue.withValues(alpha: 0.045),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.electricBlue, size: 21),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _GradientButton extends StatelessWidget {
  const _GradientButton({
    required this.onPressed,
    required this.icon,
    required this.label,
  });

  final VoidCallback? onPressed;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: onPressed == null ? null : AppColors.primaryGradient,
        color: onPressed == null ? AppColors.textSecondary : null,
        borderRadius: BorderRadius.circular(13),
      ),
      child: FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white70,
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
      ),
    );
  }
}

class _AboutCard extends StatefulWidget {
  const _AboutCard();

  @override
  State<_AboutCard> createState() => _AboutCardState();
}

class _AboutCardState extends State<_AboutCard> {
  late final Future<PackageInfo> _packageInfo;

  @override
  void initState() {
    super.initState();
    _packageInfo = PackageInfo.fromPlatform();
  }

  @override
  Widget build(BuildContext context) {
    return _SettingsCard(
      title: 'Tentang Aplikasi',
      icon: Icons.info_outline_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset(
                  'assets/icons/icon.png',
                  width: 48,
                  height: 48,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FutureBuilder<PackageInfo>(
                  future: _packageInfo,
                  builder: (context, snapshot) {
                    final packageInfo = snapshot.data;
                    final versionLabel = packageInfo != null
                        ? 'Your Control v${packageInfo.version}'
                        : snapshot.hasError
                        ? 'Versi tidak dapat dimuat: ${snapshot.error}'
                        : 'Memuat versi aplikasi...';
                    return Text(
                      versionLabel,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const _AboutDetail(label: 'Pengembang', value: 'Raka Faiza Billah'),
          const SizedBox(height: 12),
          const _AboutDetail(
            label: 'Filosofi & Tujuan',
            value:
                'Dibuat 100% atas kendali pribadi untuk kebutuhan pribadi. '
                'Tidak menutup kemungkinan aplikasi ini ditemukan siapa saja '
                'jika suatu saat bocor dan tersebar online—karena itu seluruh '
                'arsitekturnya dirancang offline-first dengan enkripsi lokal '
                'yang ketat.',
          ),
        ],
      ),
    );
  }
}

class _AboutDetail extends StatelessWidget {
  const _AboutDetail({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.electricBlue,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}

class _SettingsError extends StatelessWidget {
  const _SettingsError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: Colors.redAccent,
              size: 44,
            ),
            const SizedBox(height: 12),
            const Text(
              'Preferensi gagal dimuat.',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '$error',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba lagi'),
            ),
          ],
        ),
      ),
    );
  }
}
