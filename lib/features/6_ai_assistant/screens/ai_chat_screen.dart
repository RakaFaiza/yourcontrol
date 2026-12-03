import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/utils/formatters.dart';
import '../../5_settings/services/backup_service.dart';
import '../engine/local_llm_engine.dart';
import '../tools/eka_action_parser.dart';
import '../tools/ai_tool_router.dart';
import '../../7_floating_eka/services/wake_phrase_executor.dart';

class AiChatRouteArguments {
  const AiChatRouteArguments({
    this.initialPrompt,
    this.autoStartVoiceWake = false,
  });

  final String? initialPrompt;
  final bool autoStartVoiceWake;
}

class AiChatScreen extends StatefulWidget {
  const AiChatScreen({
    this.engine,
    this.toolRouter,
    this.settingsService,
    this.initialPrompt,
    this.autoStartVoiceWake = false,
    super.key,
  });

  final LocalLlmEngine? engine;
  final AiToolRouter? toolRouter;
  final SettingsAndBackupService? settingsService;
  final String? initialPrompt;
  final bool autoStartVoiceWake;

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  late final LocalLlmEngine _engine;
  late final AiToolRouter _toolRouter;
  late final SettingsAndBackupService _settingsService;
  late final WakePhraseExecutor _wakePhraseExecutor;
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<String> _streamingText = ValueNotifier<String>('');
  final List<_ChatMessage> _messages = [
    const _ChatMessage(
      text:
          'Aku Eka. Ruang kontrol siap. Apa yang perlu kuperiksa atau '
          'kubuka untukmu?',
      isUser: false,
    ),
  ];

  String _status = 'Menyiapkan Eka...';
  String? _loadError;
  bool _isGenerating = false;
  bool _isListening = false;
  bool _isStreamingResponse = false;
  bool _isProcessingWakePhrase = false;
  String? _pendingPrompt;
  Future<void>? _ttsInitialization;

  static const _suggestions = [
    'Cek saldo tabunganku',
    'Tugas hari ini',
    'Evaluasi habitku',
    'Buka YouTube',
  ];

  @override
  void initState() {
    super.initState();
    _settingsService = widget.settingsService ?? SettingsAndBackupService();
    _wakePhraseExecutor = WakePhraseExecutor(
      settingsService: _settingsService,
      toolRouter: widget.toolRouter,
    );
    _engine =
        widget.engine ??
        (widget.settingsService == null
            ? LocalLlmEngine.instance
            : LocalLlmEngine(settingsService: _settingsService));
    _toolRouter =
        widget.toolRouter ?? AiToolRouter(settingsService: _settingsService);
    _ttsInitialization = _initializeTts();
    _pendingPrompt = widget.initialPrompt?.trim();
    unawaited(_loadModel());
    if (widget.autoStartVoiceWake) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_startVoiceWake());
      });
    }
  }

  Future<void> _initializeTts() async {
    try {
      final rawVoices = await _tts.getVoices;
      if (rawVoices is! List) {
        throw StateError('Daftar voice dari Android tidak valid.');
      }
      final voices = rawVoices
          .whereType<Map>()
          .map((voice) {
            return _TtsVoice(
              name: voice['name']?.toString().trim() ?? '',
              locale: voice['locale']?.toString().trim() ?? '',
            );
          })
          .where(
            (voice) =>
                voice.name.isNotEmpty &&
                voice.locale.toLowerCase().startsWith('id'),
          )
          .toList(growable: false);

      _TtsVoice? selectedVoice;
      if (voices.isNotEmpty) {
        final savedName = await _settingsService.selectedTtsVoice;
        final savedLocale = await _settingsService.selectedTtsVoiceLocale;
        final exactMatch = voices.where(
          (voice) => voice.name == savedName && voice.locale == savedLocale,
        );
        if (exactMatch.isNotEmpty) {
          selectedVoice = exactMatch.first;
        } else {
          final nameMatch = voices.where((voice) => voice.name == savedName);
          if (nameMatch.isNotEmpty) {
            selectedVoice = nameMatch.first;
          }
        }

        selectedVoice ??= _preferredIndonesianVoice(voices);
        if (selectedVoice.name != savedName ||
            selectedVoice.locale != savedLocale) {
          await _settingsService.setSelectedTtsVoice(
            selectedVoice.name,
            selectedVoice.locale,
          );
        }
      }

      await _tts.setLanguage('id-ID');
      if (selectedVoice != null) {
        await _tts.setVoice({
          'name': selectedVoice.name,
          'locale': selectedVoice.locale,
        });
      }
      await _tts.setPitch(0.92);
      await _tts.setSpeechRate(0.50);
    } catch (error) {
      if (mounted) {
        _showMessage('Profil suara Eka tidak dapat disiapkan: $error');
      }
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

  Future<void> _loadModel() async {
    setState(() {
      _status = 'Menyiapkan Eka...';
      _loadError = null;
    });
    try {
      await _engine.loadModel();
      if (!mounted) return;
      setState(() => _status = 'Siaga • Offline');
      final pendingPrompt = _pendingPrompt;
      _pendingPrompt = null;
      if (pendingPrompt != null && pendingPrompt.isNotEmpty) {
        unawaited(_sendMessage(pendingPrompt));
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = '$error';
        _status = 'Model belum siap';
      });
    }
  }

  Future<void> _sendMessage([String? suggestion]) async {
    final userMessage = (suggestion ?? _messageController.text).trim();
    if (userMessage.isEmpty || _isGenerating) return;

    _messageController.clear();
    setState(() {
      _messages.add(_ChatMessage(text: userMessage, isUser: true));
      _messages.add(const _ChatMessage(text: '', isUser: false));
      _isGenerating = true;
      _status = 'Sedang mengetik...';
    });
    _scrollToBottom();

    final assistantIndex = _messages.length - 1;
    try {
      final toolResult = await _toolRouter.route(userMessage);
      final directResponse = toolResult.directResponse;
      if (directResponse != null) {
        _streamingText.value = '';
        _updateAssistantMessage(
          assistantIndex,
          _cleanTextForDisplayAndSpeech(directResponse),
        );
      } else {
        if (mounted) {
          setState(() => _isStreamingResponse = true);
        }
        final responseBuffer = StringBuffer();
        var lastUiUpdate = DateTime.now();
        var tokenCountSinceUpdate = 0;
        _streamingText.value = '';
        await for (final token in _engine.generateResponseStream(
          userMessage,
          injectedContext: toolResult.injectedContext,
        )) {
          responseBuffer.write(token);
          tokenCountSinceUpdate++;
          final now = DateTime.now();
          if (now.difference(lastUiUpdate) >=
                  const Duration(milliseconds: 60) ||
              tokenCountSinceUpdate >= 2) {
            _streamingText.value = _cleanTextForDisplayAndSpeech(
                  EkaActionParser.visibleTextForStreaming(
                    responseBuffer.toString(),
                  ),
            );
            lastUiUpdate = now;
            tokenCountSinceUpdate = 0;
            _scrollToBottom();
          }
        }
        final completeResponse = responseBuffer.toString();
        final parsedResponse = EkaActionParser.parse(
          completeResponse,
          userMessage: userMessage,
        );
        var cleanedResponse = _cleanTextForDisplayAndSpeech(
          parsedResponse.visibleText,
        );
        AiWriteActionReceipt? actionReceipt;
        var actionError = parsedResponse.error;

        final action = parsedResponse.action;
        if (action != null) {
          try {
            actionReceipt = await _toolRouter.executeWriteAction(
              action,
              userMessage: userMessage,
            );
          } catch (error) {
            actionError = 'Aksi tidak dijalankan: $error';
            cleanedResponse = 'Aku belum mencatat perubahan tersebut.';
          }
        } else if (actionError != null) {
          cleanedResponse = 'Aku belum mencatat perubahan tersebut.';
        }

        _streamingText.value = cleanedResponse;
        _updateAssistantMessage(
          assistantIndex,
          cleanedResponse,
          actionReceipt: actionReceipt,
          actionError: actionError,
        );
      }

      if (!mounted) return;
      setState(() {
        _isStreamingResponse = false;
        _isGenerating = false;
        _status = 'Siaga • Offline';
      });
      if (await _settingsService.enableAiVoiceResponse && mounted) {
        try {
          await _speak(_messages[assistantIndex].text);
        } catch (error) {
          if (mounted) _showMessage('Balasan suara gagal diputar: $error');
        }
      }
    } catch (error) {
      if (!mounted) return;
      _updateAssistantMessage(
        assistantIndex,
        'Maaf, aku belum dapat menyelesaikan permintaan ini: $error',
      );
      setState(() {
        _isStreamingResponse = false;
        _isGenerating = false;
        _status = _engine.isLoaded ? 'Siaga • Offline' : 'Model belum siap';
      });
    }
    _scrollToBottom();
  }

  void _updateAssistantMessage(
    int index,
    String text, {
    AiWriteActionReceipt? actionReceipt,
    String? actionError,
  }) {
    if (!mounted || index >= _messages.length) return;
    setState(() {
      _messages[index] = _ChatMessage(
        text: _cleanTextForDisplayAndSpeech(text),
        isUser: false,
        actionReceipt: actionReceipt,
        actionError: actionError,
      );
    });
    _scrollToBottom();
  }

  Future<void> _undoAction(int index) async {
    if (index >= _messages.length) return;
    final message = _messages[index];
    final receipt = message.actionReceipt;
    if (receipt == null || message.isUndoing || message.actionUndone) return;

    setState(() {
      _messages[index] = message.copyWith(
        isUndoing: true,
        actionFeedback: null,
      );
    });
    try {
      await receipt.undo();
      if (!mounted) return;
      setState(() {
        _messages[index] = _messages[index].copyWith(
          isUndoing: false,
          actionUndone: true,
          actionFeedback: 'Perubahan berhasil dibatalkan.',
        );
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _messages[index] = _messages[index].copyWith(
          isUndoing: false,
          actionFeedback: 'Undo gagal: $error',
        );
      });
    }
  }

  Future<void> _startListening() async {
    if (_isListening) {
      await _speech.stop();
      if (mounted) setState(() => _isListening = false);
      return;
    }
    final permissionStatus = await Permission.microphone.request();
    if (!permissionStatus.isGranted) {
      if (mounted) {
        _showMessage('Izin mikrofon diperlukan untuk input suara.');
      }
      return;
    }

    final available = await _speech.initialize(
      onStatus: (status) {
        if (!mounted) return;
        setState(() => _isListening = status == 'listening');
      },
      onError: (error) {
        if (!mounted) return;
        setState(() => _isListening = false);
        _showMessage('Pengenalan suara gagal: ${error.errorMsg}');
      },
    );
    if (!available) {
      if (mounted) _showMessage('Layanan pengenalan suara tidak tersedia.');
      return;
    }
    await _speech.listen(
      localeId: 'id_ID',
      onResult: (result) {
        _messageController.value = TextEditingValue(
          text: result.recognizedWords,
          selection: TextSelection.collapsed(
            offset: result.recognizedWords.length,
          ),
        );
        if (result.finalResult && mounted) {
          setState(() => _isListening = false);
        }
      },
    );
    if (mounted) setState(() => _isListening = true);
  }

  Future<void> _startVoiceWake() async {
    if (_isListening || _isProcessingWakePhrase) return;
    try {
      final permissionStatus = await Permission.microphone.request();
      if (!permissionStatus.isGranted) {
        if (mounted) _showMessage('Izin mikrofon diperlukan, Tuan.');
        return;
      }

      final available = await _speech.initialize(
        onStatus: (status) {
          if (!mounted) return;
          setState(() => _isListening = status == 'listening');
        },
        onError: (error) {
          if (!mounted) return;
          setState(() => _isListening = false);
          _showMessage('Pengenalan suara gagal: ${error.errorMsg}');
        },
      );
      if (!available) {
        if (mounted) _showMessage('Layanan pengenalan suara tidak tersedia.');
        return;
      }

      await _speech.listen(
        localeId: 'id_ID',
        onResult: (result) {
          if (!result.finalResult || _isProcessingWakePhrase) return;
          unawaited(_processVoiceWake(result.recognizedWords));
        },
      );
      if (mounted) setState(() => _isListening = true);
    } catch (error) {
      if (mounted) {
        setState(() => _isListening = false);
        _showMessage('Eka gagal mendengar perintah: $error');
      }
    }
  }

  Future<void> _processVoiceWake(String transcription) async {
    if (_isProcessingWakePhrase) return;
    setState(() {
      _isListening = false;
      _isProcessingWakePhrase = true;
    });
    await _speech.stop();
    if (!mounted) return;
    try {
      final result = await _wakePhraseExecutor.execute(transcription);
      if (result.requiresChat) {
        _sendOrQueuePrompt(result.initialPrompt!);
        return;
      }

      final response = result.message ?? '';
      setState(() {
        _messages.add(_ChatMessage(text: transcription, isUser: true));
        _messages.add(
          _ChatMessage(
            text: _cleanTextForDisplayAndSpeech(response),
            isUser: false,
          ),
        );
        _isProcessingWakePhrase = false;
        _status = 'Siaga • Offline';
      });
      _scrollToBottom();
      await _speak(response);
    } catch (error) {
      if (mounted) {
        setState(() {
          _isProcessingWakePhrase = false;
          _status = 'Siaga • Offline';
        });
        _showMessage('Perintah suara gagal diproses: $error');
      }
    }
  }

  void _sendOrQueuePrompt(String prompt) {
    if (_engine.isLoaded) {
      unawaited(_sendMessage(prompt));
    } else {
      _pendingPrompt = prompt;
      if (mounted) _showMessage('Perintah disimpan sampai Eka siap.');
    }
    if (mounted) {
      setState(() {
        _isProcessingWakePhrase = false;
        _status = _engine.isLoaded ? 'Siaga • Offline' : 'Memuat memori...';
      });
    }
  }

  Future<void> _speak(String text) async {
    final speechText = _prepareTextForTts(text);
    if (speechText.trim().isEmpty) return;
    await (_ttsInitialization ??= _initializeTts());
    await _tts.speak(speechText);
  }

  String _prepareTextForTts(String text) {
    final cleanedText = _cleanTextForDisplayAndSpeech(text);
    return cleanedText
        .replaceAll('^', ' pangkat ')
        .replaceAllMapped(
          RegExp(r'(\d+)\s*x\b', caseSensitive: false),
          (match) => '${match.group(1)} eks',
        )
        .replaceAll(RegExp(r'\bx\b', caseSensitive: false), 'eks')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  String _cleanTextForDisplayAndSpeech(String rawText) {
    final lines = rawText
        .replaceAll(r'$', '')
        .replaceAll('\\', '')
        .replaceAll('*', '')
        .replaceAll('#', '')
        .replaceAll('_', '')
        .replaceAll('`', '')
        .replaceAll(RegExp(r'[ \t]+$'), '')
        .split('\n')
        .map((line) {
          final trimmed = line.trimLeft();
          if (trimmed.startsWith('- ')) {
            return trimmed.substring(2).trimLeft();
          }
          return line;
        })
        .toList();
    return lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      if ((target - _scrollController.offset).abs() < 2) return;
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
      );
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _streamingText.dispose();
    unawaited(_speech.stop());
    unawaited(_tts.stop());
    unawaited(_engine.disposeModel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Image.asset(
              'assets/icons/ai.png',
              width: 36,
              height: 36,
              fit: BoxFit.contain,
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Eka',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  _status,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (_loadError != null)
              _ModelLoadNotice(
                error: _loadError!,
                onOpenSettings: () =>
                    Navigator.of(context).pushNamed(AppRoutes.settings),
                onRetry: _loadModel,
              ),
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final message = _messages[index];
                  return _MessageBubble(
                    message: message,
                    onUndoAction: () => _undoAction(index),
                    isStreaming:
                        _isStreamingResponse &&
                        index == _messages.length - 1 &&
                        !message.isUser,
                    streamingText: _streamingText,
                    onReplay: message.isUser
                        ? null
                        : () => _speak(message.text),
                  );
                },
              ),
            ),
            _SuggestionRow(
              suggestions: _suggestions,
              onSelected: (suggestion) => _sendMessage(suggestion),
            ),
            _MessageComposer(
              controller: _messageController,
              isListening: _isListening,
              onSend: _sendMessage,
              onToggleListening: _startListening,
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatMessage {
  const _ChatMessage({
    required this.text,
    required this.isUser,
    this.actionReceipt,
    this.actionError,
    this.actionFeedback,
    this.actionUndone = false,
    this.isUndoing = false,
  });

  final String text;
  final bool isUser;
  final AiWriteActionReceipt? actionReceipt;
  final String? actionError;
  final String? actionFeedback;
  final bool actionUndone;
  final bool isUndoing;

  _ChatMessage copyWith({
    String? text,
    bool? isUser,
    AiWriteActionReceipt? actionReceipt,
    String? actionError,
    String? actionFeedback,
    bool? actionUndone,
    bool? isUndoing,
  }) {
    return _ChatMessage(
      text: text ?? this.text,
      isUser: isUser ?? this.isUser,
      actionReceipt: actionReceipt ?? this.actionReceipt,
      actionError: actionError ?? this.actionError,
      actionFeedback: actionFeedback,
      actionUndone: actionUndone ?? this.actionUndone,
      isUndoing: isUndoing ?? this.isUndoing,
    );
  }
}

class _TtsVoice {
  const _TtsVoice({required this.name, required this.locale});

  final String name;
  final String locale;
}

class _BlinkingCursor extends StatefulWidget {
  const _BlinkingCursor();

  @override
  State<_BlinkingCursor> createState() => _BlinkingCursorState();
}

class _BlinkingCursorState extends State<_BlinkingCursor>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
      child: const Text(
        ' ▍',
        style: TextStyle(
          color: AppColors.electricBlue,
          fontWeight: FontWeight.w700,
          height: 1.4,
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.onUndoAction,
    required this.isStreaming,
    required this.streamingText,
    required this.onReplay,
  });

  final _ChatMessage message;
  final VoidCallback onUndoAction;
  final bool isStreaming;
  final ValueNotifier<String> streamingText;
  final VoidCallback? onReplay;

  @override
  Widget build(BuildContext context) {
    final alignment = message.isUser
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: alignment,
        children: [
          Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.84,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
            decoration: BoxDecoration(
              gradient: message.isUser ? AppColors.primaryGradient : null,
              color: message.isUser ? null : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: message.isUser
                    ? Colors.transparent
                    : const Color(0xFFBAE6FD),
              ),
            ),
            child: isStreaming
                ? ValueListenableBuilder<String>(
                    valueListenable: streamingText,
                    builder: (context, text, child) {
                      if (text.isEmpty) {
                        return const SizedBox(
                          width: 36,
                          height: 20,
                          child: LinearProgressIndicator(
                            color: AppColors.skyBlue,
                            backgroundColor: AppColors.border,
                          ),
                        );
                      }
                      return RichText(
                        text: TextSpan(
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            height: 1.4,
                          ),
                          children: [
                            TextSpan(text: text),
                            const WidgetSpan(
                              alignment: PlaceholderAlignment.baseline,
                              baseline: TextBaseline.alphabetic,
                              child: _BlinkingCursor(),
                            ),
                          ],
                        ),
                      );
                    },
                  )
                : Text(
                    message.text,
                    style: TextStyle(
                      color: message.isUser
                          ? Colors.white
                          : AppColors.textPrimary,
                      height: 1.4,
                    ),
                  ),
          ),
          if (!message.isUser && message.text.isNotEmpty)
            IconButton(
              onPressed: onReplay,
              tooltip: 'Bacakan jawaban',
              visualDensity: VisualDensity.compact,
              icon: const Icon(
                Icons.volume_up_rounded,
                color: AppColors.midBlue,
                size: 20,
              ),
            ),
          if (!message.isUser &&
              (message.actionReceipt != null || message.actionError != null))
            _ActionStatusCard(
              receipt: message.actionReceipt,
              error: message.actionError,
              feedback: message.actionFeedback,
              isUndone: message.actionUndone,
              isUndoing: message.isUndoing,
              onUndo: onUndoAction,
            ),
        ],
      ),
    );
  }
}

class _ActionStatusCard extends StatelessWidget {
  const _ActionStatusCard({
    required this.receipt,
    required this.error,
    required this.feedback,
    required this.isUndone,
    required this.isUndoing,
    required this.onUndo,
  });

  final AiWriteActionReceipt? receipt;
  final String? error;
  final String? feedback;
  final bool isUndone;
  final bool isUndoing;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final succeeded = receipt != null;
    final color = succeeded ? AppColors.success : const Color(0xFFB45309);
    return Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.84,
      ),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: succeeded ? const Color(0xFFF0FDF4) : const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: succeeded ? const Color(0xFFBBF7D0) : const Color(0xFFFDE68A),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                succeeded ? Icons.check_circle_rounded : Icons.info_rounded,
                size: 18,
                color: color,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  succeeded ? receipt!.confirmation : error!,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (feedback != null) ...[
            const SizedBox(height: 6),
            Text(
              feedback!,
              style: TextStyle(color: color, fontSize: 11),
            ),
          ],
          if (succeeded && receipt!.newBalance != null) ...[
            const SizedBox(height: 6),
            Text(
              'Saldo akhir: ${formatRupiah(receipt!.newBalance!)}',
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (succeeded && !isUndone) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: isUndoing ? null : onUndo,
                icon: isUndoing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.undo_rounded, size: 17),
                label: const Text('Batalkan / Undo'),
                style: TextButton.styleFrom(
                  foregroundColor: color,
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({required this.suggestions, required this.onSelected});

  final List<String> suggestions;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        scrollDirection: Axis.horizontal,
        itemCount: suggestions.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) => ActionChip(
          label: Text(suggestions[index]),
          onPressed: () => onSelected(suggestions[index]),
          side: const BorderSide(color: AppColors.border),
          backgroundColor: Colors.white,
          labelStyle: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

class _MessageComposer extends StatelessWidget {
  const _MessageComposer({
    required this.controller,
    required this.isListening,
    required this.onSend,
    required this.onToggleListening,
  });

  final TextEditingController controller;
  final bool isListening;
  final VoidCallback onSend;
  final VoidCallback onToggleListening;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        6,
        12,
        10 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onToggleListening,
            tooltip: isListening ? 'Berhenti merekam' : 'Input suara',
            color: isListening ? Colors.redAccent : AppColors.electricBlue,
            icon: Icon(
              isListening ? Icons.mic_rounded : Icons.mic_none_rounded,
            ),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              decoration: InputDecoration(
                hintText: 'Tulis pesan untuk Eka...',
                filled: true,
                fillColor: AppColors.softWhite,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          DecoratedBox(
            decoration: const BoxDecoration(
              gradient: AppColors.primaryGradient,
              shape: BoxShape.circle,
            ),
            child: IconButton(
              onPressed: onSend,
              tooltip: 'Kirim',
              color: Colors.white,
              icon: const Icon(Icons.arrow_upward_rounded),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModelLoadNotice extends StatelessWidget {
  const _ModelLoadNotice({
    required this.error,
    required this.onOpenSettings,
    required this.onRetry,
  });

  final String error;
  final VoidCallback onOpenSettings;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFED7AA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Otak Eka belum siap',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(error, style: const TextStyle(fontSize: 12)),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: onOpenSettings,
                child: const Text('Pengaturan model'),
              ),
              TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
            ],
          ),
        ],
      ),
    );
  }
}
