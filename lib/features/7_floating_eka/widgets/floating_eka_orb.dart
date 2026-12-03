import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:installed_apps/index.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_routes.dart';
import '../../6_ai_assistant/screens/ai_chat_screen.dart';
import '../../5_settings/services/backup_service.dart';
import '../services/wake_phrase_executor.dart';

class FloatingEkaRouteObserver extends NavigatorObserver with ChangeNotifier {
  final List<Route<dynamic>> _routes = [];

  String? get currentRouteName =>
      _routes.isEmpty ? null : _routes.last.settings.name;

  bool get isSecretNotesActive =>
      _routes.any((route) => route.settings.name == AppRoutes.notes);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _routes.add(route);
    notifyListeners();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _routes.remove(route);
    notifyListeners();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    final oldIndex = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (oldIndex >= 0) {
      if (newRoute == null) {
        _routes.removeAt(oldIndex);
      } else {
        _routes[oldIndex] = newRoute;
      }
    } else if (newRoute != null) {
      _routes.add(newRoute);
    }
    notifyListeners();
  }
}

class FloatingEkaLifecycleController extends StatefulWidget {
  const FloatingEkaLifecycleController({
    required this.child,
    required this.navigatorKey,
    required this.routeObserver,
    super.key,
  });

  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;
  final FloatingEkaRouteObserver routeObserver;

  @override
  State<FloatingEkaLifecycleController> createState() =>
      _FloatingEkaLifecycleControllerState();
}

class _FloatingEkaLifecycleControllerState
    extends State<FloatingEkaLifecycleController>
    with WidgetsBindingObserver {
  final SettingsAndBackupService _settingsService = SettingsAndBackupService();
  bool _isEnabled = false;
  bool _isBackgrounded = false;
  bool _openingChat = false;
  bool _isShowingOverlay = false;
  int _overlayLifecycleVersion = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.routeObserver.addListener(_onRouteChanged);
    unawaited(_loadOverlayPreference());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_consumeLaunchRequest());
    });
  }

  Future<void> _loadOverlayPreference() async {
    try {
      final enabled = await _settingsService.enableSystemFloatingOrb;
      final hasPermission = await FlutterOverlayWindow.isPermissionGranted();
      _isEnabled = enabled && hasPermission;
      if (enabled && !hasPermission) {
        await _settingsService.setEnableSystemFloatingOrb(false);
      }
    } catch (error) {
      debugPrint('Tidak dapat memulihkan pengaturan Eka Orb: $error');
    }
  }

  bool get _isSecretNotesOpen => widget.routeObserver.isSecretNotesActive;

  void _onRouteChanged() {
    if (!_isEnabled) return;
    if (_isSecretNotesOpen) {
      unawaited(_closeOverlay());
    } else if (_isBackgrounded) {
      final lifecycleVersion = ++_overlayLifecycleVersion;
      unawaited(_showOverlayForBackground(lifecycleVersion));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (!_isBackgrounded) {
        _isBackgrounded = true;
        _overlayLifecycleVersion++;
      }
      final lifecycleVersion = _overlayLifecycleVersion;
      unawaited(_showOverlayForBackground(lifecycleVersion));
    } else if (state == AppLifecycleState.resumed) {
      _isBackgrounded = false;
      _overlayLifecycleVersion++;
      unawaited(_resumeApp());
    }
  }

  Future<void> _showOverlayForBackground(int lifecycleVersion) async {
    try {
      _isEnabled =
          await _settingsService.enableSystemFloatingOrb &&
          await FlutterOverlayWindow.isPermissionGranted();
      if (lifecycleVersion != _overlayLifecycleVersion ||
          !_isBackgrounded ||
          !_isEnabled ||
          _isSecretNotesOpen) {
        return;
      }
      await _showOverlay(lifecycleVersion);
    } catch (error) {
      debugPrint('Tidak dapat menampilkan Eka Orb: $error');
    }
  }

  Future<void> _resumeApp() async {
    await _closeOverlay();
    await _consumeLaunchRequest();
    try {
      _isEnabled =
          await _settingsService.enableSystemFloatingOrb &&
          await FlutterOverlayWindow.isPermissionGranted();
    } catch (error) {
      debugPrint('Tidak dapat memeriksa status Eka Orb: $error');
    }
  }

  Future<void> _showOverlay(int lifecycleVersion) async {
    if (_isShowingOverlay) return;
    _isShowingOverlay = true;
    try {
      if (!await FlutterOverlayWindow.isPermissionGranted() ||
          await FlutterOverlayWindow.isActive() ||
          lifecycleVersion != _overlayLifecycleVersion ||
          !_isBackgrounded ||
          !_isEnabled ||
          _isSecretNotesOpen) {
        return;
      }
      await FlutterOverlayWindow.showOverlay(
        height: 75,
        width: 75,
        enableDrag: true,
        alignment: OverlayAlignment.centerRight,
        overlayTitle: 'Eka aktif',
        overlayContent: 'Tombol mengambang Eka siap digunakan.',
      );
      if (lifecycleVersion != _overlayLifecycleVersion ||
          !_isBackgrounded ||
          !_isEnabled ||
          _isSecretNotesOpen) {
        await _closeOverlay();
      }
    } finally {
      _isShowingOverlay = false;
    }
  }

  Future<void> _closeOverlay() async {
    if (await FlutterOverlayWindow.isActive()) {
      await FlutterOverlayWindow.closeOverlay();
    }
  }

  Future<void> _consumeLaunchRequest() async {
    if (_openingChat) return;
    final navigator = widget.navigatorKey.currentState;
    if (navigator == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_consumeLaunchRequest());
      });
      return;
    }

    _openingChat = true;
    try {
      final request = await _settingsService.consumeEkaLaunchRequest();
      if (request == null ||
          request.mode != SettingsAndBackupService.launchModeChat ||
          !mounted) {
        return;
      }
      navigator.pushNamed(
        AppRoutes.aiAssistant,
        arguments: AiChatRouteArguments(initialPrompt: request.prompt),
      );
    } catch (error) {
      debugPrint('Permintaan membuka chat Eka gagal diproses: $error');
    } finally {
      _openingChat = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.routeObserver.removeListener(_onRouteChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class SystemFloatingEkaWidget extends StatefulWidget {
  const SystemFloatingEkaWidget({super.key});

  @override
  State<SystemFloatingEkaWidget> createState() =>
      _SystemFloatingEkaWidgetState();
}

class _SystemFloatingEkaWidgetState extends State<SystemFloatingEkaWidget> {
  final SpeechToText _speech = SpeechToText();
  late final WakePhraseExecutor _wakePhraseExecutor;
  Timer? _feedbackTimer;
  String? _feedback;
  bool _isListening = false;
  bool _isProcessing = false;
  bool _hasHandledFinalResult = false;
  Timer? _listenTimeout;

  @override
  void initState() {
    super.initState();
    _wakePhraseExecutor = WakePhraseExecutor();
  }

  Future<void> _launchApp(String launchMode, {String? prompt}) async {
    try {
      await SettingsAndBackupService().requestEkaLaunch(
        mode: launchMode,
        prompt: prompt,
      );
      final launched = await InstalledApps.startApp('com.example.yourcontrol');
      if (launched != true) {
        throw StateError('Your Control tidak dapat dibuka.');
      }
    } catch (error) {
      _showFeedback('Your Control gagal dibuka: $error');
    }
  }

  Future<void> _listenForCommand() async {
    if (_isListening || _isProcessing) return;

    setState(() {
      _isListening = true;
      _feedback = null;
    });
    try {
      await FlutterOverlayWindow.resizeOverlay(260, 80, true);
      final permission = await Permission.microphone.status;
      if (!permission.isGranted) {
        await _finishWithFeedback(
          'Izin mikrofon belum aktif. Aktifkan izin mikrofon di Pengaturan.',
        );
        return;
      }

      final available = await _speech.initialize(
        onError: (error) {
          if (!mounted) return;
          unawaited(
            _finishWithFeedback(
              'Eka gagal mendengar perintah: ${error.errorMsg}',
            ),
          );
        },
      );
      if (!available) {
        await _finishWithFeedback('Layanan pengenalan suara tidak tersedia.');
        return;
      }

      _hasHandledFinalResult = false;
      _listenTimeout?.cancel();
      _listenTimeout = Timer(const Duration(seconds: 20), () {
        if (!_hasHandledFinalResult && mounted) {
          unawaited(_finishWithFeedback('Waktu mendengarkan Eka habis.'));
        }
      });
      await _speech.listen(
        localeId: 'id_ID',
        listenFor: const Duration(seconds: 15),
        pauseFor: const Duration(seconds: 3),
        onResult: (result) {
          if (!result.finalResult || _hasHandledFinalResult) return;
          _hasHandledFinalResult = true;
          unawaited(_processTranscription(result.recognizedWords));
        },
        onSoundLevelChange: (_) {},
      );
    } catch (error) {
      await _finishWithFeedback('Eka gagal mendengar perintah: $error');
    }
  }

  Future<void> _processTranscription(String transcription) async {
    if (!mounted || _isProcessing) return;
    _listenTimeout?.cancel();
    setState(() {
      _isListening = false;
      _isProcessing = true;
    });
    try {
      await _speech.stop();
      final result = await _wakePhraseExecutor.execute(transcription);
      final response = result.requiresChat
          ? 'Perintah ini memerlukan penalaran lebih lanjut. Ketuk sekali untuk membuka chat Eka.'
          : result.message ?? 'Perintah tidak dapat diproses, Tuan.';
      _setFeedback(response);
      await _wakePhraseExecutor.speak(response);
      await Future<void>.delayed(const Duration(seconds: 2));
    } catch (error) {
      _setFeedback('Perintah suara gagal diproses: $error');
      await Future<void>.delayed(const Duration(seconds: 2));
    } finally {
      await _restoreOrb();
    }
  }

  Future<void> _finishWithFeedback(String message) async {
    if (_isProcessing) return;
    _isProcessing = true;
    _listenTimeout?.cancel();
    try {
      await _speech.stop();
    } catch (error) {
      debugPrint('Pengenalan suara Eka gagal dihentikan: $error');
    }
    _setFeedback(message);
    await Future<void>.delayed(const Duration(seconds: 2));
    await _restoreOrb();
  }

  void _setFeedback(String message) {
    if (!mounted) return;
    setState(() {
      _isListening = false;
      _isProcessing = true;
      _feedback = message;
    });
  }

  Future<void> _restoreOrb() async {
    _listenTimeout?.cancel();
    if (mounted) {
      setState(() {
        _isListening = false;
        _isProcessing = false;
        _feedback = null;
      });
    }
    try {
      await FlutterOverlayWindow.resizeOverlay(75, 75, true);
    } catch (error) {
      debugPrint('Ukuran Eka Orb gagal dipulihkan: $error');
    }
  }

  void _showFeedback(String message) {
    _feedbackTimer?.cancel();
    if (mounted) setState(() => _feedback = message);
    _feedbackTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _feedback = null);
    });
    unawaited(FlutterOverlayWindow.shareData('show_error:$message'));
  }

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    _listenTimeout?.cancel();
    unawaited(_speech.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Center(
        child: GestureDetector(
          onTap: () => _launchApp(SettingsAndBackupService.launchModeChat),
          onDoubleTap: _listenForCommand,
          onLongPress: _listenForCommand,
          child: Semantics(
            label: _feedback ?? 'Eka',
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: _isListening || _isProcessing || _feedback != null
                  ? 248
                  : 58,
              height: _isListening || _isProcessing || _feedback != null
                  ? 68
                  : 58,
              padding: EdgeInsets.all(
                _isListening || _isProcessing || _feedback != null ? 3 : 2.5,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(
                  _isListening || _isProcessing || _feedback != null ? 28 : 40,
                ),
                gradient: AppColors.primaryGradient,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.skyBlue.withValues(alpha: 0.42),
                    blurRadius: _isListening ? 20 : 13,
                  ),
                ],
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(
                    _isListening || _isProcessing || _feedback != null
                        ? 25
                        : 40,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_isListening)
                      const _ListeningPulse()
                    else if (_isProcessing)
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.electricBlue,
                        ),
                      )
                    else
                      Image.asset('assets/icons/ai.png', width: 38, height: 38),
                    if (_isListening || _isProcessing || _feedback != null) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _isListening
                              ? 'Eka mendengarkan...'
                              : _feedback ?? 'Eka memproses...',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ListeningPulse extends StatefulWidget {
  const _ListeningPulse();

  @override
  State<_ListeningPulse> createState() => _ListeningPulseState();
}

class _ListeningPulseState extends State<_ListeningPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween<double>(begin: 0.45, end: 1).animate(_pulse),
    child: const Icon(
      Icons.mic_rounded,
      size: 22,
      color: AppColors.electricBlue,
    ),
  );
}
