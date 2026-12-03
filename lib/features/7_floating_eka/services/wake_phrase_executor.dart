import 'package:flutter_tts/flutter_tts.dart';

import '../../../features/5_settings/services/backup_service.dart';
import '../../../features/6_ai_assistant/tools/ai_tool_router.dart';

class WakePhraseResult {
  const WakePhraseResult({
    required this.isValid,
    this.message,
    this.initialPrompt,
  });

  const WakePhraseResult.invalid()
    : isValid = false,
      message =
          "Kode panggil tidak terdeteksi. Awali perintah dengan 'Halo Eka', "
          'Tuan.',
      initialPrompt = null;

  final bool isValid;
  final String? message;
  final String? initialPrompt;

  bool get requiresChat => initialPrompt != null;
}

class WakePhraseExecutor {
  WakePhraseExecutor({
    AiToolRouter? toolRouter,
    SettingsAndBackupService? settingsService,
    FlutterTts? tts,
  }) : _toolRouter = toolRouter ?? AiToolRouter(),
       _settingsService = settingsService ?? SettingsAndBackupService(),
       _tts = tts ?? FlutterTts();

  final AiToolRouter _toolRouter;
  final SettingsAndBackupService _settingsService;
  final FlutterTts _tts;

  Future<WakePhraseResult> execute(String transcription) async {
    final normalized = transcription
        .toLowerCase()
        .replaceAll(RegExp(r'[^\w\s]', unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final match = RegExp(r'^(halo|hallo|alo)\s+eka\b').firstMatch(normalized);
    if (match == null) return const WakePhraseResult.invalid();

    final command = normalized.substring(match.end).trim();
    if (command.isEmpty) {
      return const WakePhraseResult(
        isValid: true,
        message: 'Ya, Tuan. Ada yang bisa kubantu?',
      );
    }

    final toolResult = await _toolRouter.route(command);
    if (toolResult.directResponse != null) {
      return WakePhraseResult(
        isValid: true,
        message: toolResult.directResponse,
      );
    }
    if (toolResult.injectedContext != null) {
      return WakePhraseResult(
        isValid: true,
        message: _formatLocalContext(toolResult.injectedContext!),
      );
    }

    return WakePhraseResult(isValid: true, initialPrompt: command);
  }

  Future<void> speak(String text) async {
    final speechText = _prepareTextForTts(text);
    if (speechText.isEmpty) return;

    final voices = await _tts.getVoices;
    final idVoices = voices is List
        ? voices
              .whereType<Map>()
              .map(
                (voice) => (
                  name: voice['name']?.toString() ?? '',
                  locale: voice['locale']?.toString() ?? '',
                ),
              )
              .where(
                (voice) =>
                    voice.name.isNotEmpty &&
                    voice.locale.toLowerCase().startsWith('id'),
              )
              .toList()
        : <({String name, String locale})>[];

    var voiceName = await _settingsService.selectedTtsVoice;
    var voiceLocale = await _settingsService.selectedTtsVoiceLocale;
    final savedVoice = idVoices.where(
      (voice) => voice.name == voiceName && voice.locale == voiceLocale,
    );
    if (savedVoice.isEmpty && idVoices.isNotEmpty) {
      final maleVoice = idVoices.where((voice) {
        final name = voice.name.toLowerCase();
        return name.contains('idd') ||
            name.contains('ide') ||
            name.contains('male');
      });
      final fallbackVoice = maleVoice.isNotEmpty
          ? maleVoice.first
          : idVoices.length > 1
          ? idVoices[1]
          : idVoices.first;
      voiceName = fallbackVoice.name;
      voiceLocale = fallbackVoice.locale;
      await _settingsService.setSelectedTtsVoice(voiceName, voiceLocale);
    }

    await _tts.setLanguage('id-ID');
    if (voiceName != null && voiceLocale != null) {
      await _tts.setVoice({'name': voiceName, 'locale': voiceLocale});
    }
    await _tts.setPitch(0.92);
    await _tts.setSpeechRate(0.50);
    await _tts.speak(speechText);
  }

  String _formatLocalContext(String context) {
    final cleaned = _prepareTextForTts(context);
    if (cleaned.isEmpty) {
      return 'Data lokal tidak menemukan catatan yang sesuai, Tuan.';
    }
    return cleaned;
  }

  String _prepareTextForTts(String text) {
    return text
        .replaceAll(r'$', '')
        .replaceAll('\\', '')
        .replaceAll('*', '')
        .replaceAll('#', '')
        .replaceAll('_', '')
        .replaceAll('`', '')
        .replaceAll('^', ' pangkat ')
        .replaceAllMapped(
          RegExp(r'(\d+)\s*x\b', caseSensitive: false),
          (match) => '${match.group(1)} eks',
        )
        .replaceAll(RegExp(r'\bx\b', caseSensitive: false), 'eks')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
