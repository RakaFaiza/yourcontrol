import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

import 'core/constants/app_colors.dart';
import 'core/constants/app_routes.dart';
import 'features/0_onboarding/home_screen.dart';
import 'features/0_onboarding/loading_screen.dart';
import 'features/0_onboarding/splash_screen.dart';
import 'features/1_todo/screens/todo_screen.dart';
import 'features/2_finance/screens/finance_screen.dart';
import 'features/3_habit/screens/habit_screen.dart';
import 'features/4_secret_notes/screens/notes_screen.dart';
import 'features/5_settings/screens/settings_screen.dart';
import 'features/6_ai_assistant/screens/ai_chat_screen.dart';
import 'features/7_floating_eka/widgets/floating_eka_orb.dart';
import 'features/8_user_identity/screens/user_identity_screen.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();
final FloatingEkaRouteObserver appRouteObserver = FloatingEkaRouteObserver();

void main() {
  runApp(const YourControlApp());
}

@pragma('vm:entry-point')
void overlayMain() {
  runApp(
    const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: SystemFloatingEkaWidget(),
    ),
  );
}

class YourControlApp extends StatefulWidget {
  const YourControlApp({super.key});

  @override
  State<YourControlApp> createState() => _YourControlAppState();
}

class _YourControlAppState extends State<YourControlApp> {
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<dynamic>? _overlaySubscription;

  @override
  void initState() {
    super.initState();
    _overlaySubscription = FlutterOverlayWindow.overlayListener.listen(
      _handleOverlayMessage,
      onError: (Object error, StackTrace stackTrace) {
        _messengerKey.currentState?.showSnackBar(
          SnackBar(content: Text('Pesan Eka gagal diterima: $error')),
        );
      },
    );
  }

  void _handleOverlayMessage(dynamic event) {
    if (event is! String) return;
    if (event == 'open_ai_chat') {
      _openAiChat();
      return;
    }
    if (event.startsWith('open_ai_chat:')) {
      _openAiChat(event.substring('open_ai_chat:'.length));
      return;
    }
    if (event.startsWith('show_message:')) {
      _messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(event.substring('show_message:'.length))),
      );
      return;
    }
    if (event.startsWith('show_error:')) {
      _messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(event.substring('show_error:'.length))),
      );
    }
  }

  void _openAiChat([String? prompt]) {
    final navigator = appNavigatorKey.currentState;
    if (navigator == null ||
        appRouteObserver.currentRouteName == AppRoutes.aiAssistant) {
      return;
    }
    navigator.pushNamed(
      AppRoutes.aiAssistant,
      arguments: AiChatRouteArguments(initialPrompt: prompt),
    );
  }

  @override
  void dispose() {
    unawaited(_overlaySubscription?.cancel());
    FlutterOverlayWindow.disposeOverlayListener();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.electricBlue,
          brightness: Brightness.light,
        ).copyWith(
          primary: AppColors.electricBlue,
          secondary: AppColors.midBlue,
          surface: AppColors.background,
          onSurface: AppColors.textPrimary,
          outline: AppColors.border,
        );

    return MaterialApp(
      navigatorKey: appNavigatorKey,
      navigatorObservers: [appRouteObserver],
      scaffoldMessengerKey: _messengerKey,
      title: 'Your Control',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.light().copyWith(
        colorScheme: colorScheme,
        scaffoldBackgroundColor: AppColors.background,
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.background,
          foregroundColor: AppColors.textPrimary,
          centerTitle: false,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        textTheme: ThemeData.light().textTheme.apply(
          bodyColor: AppColors.textPrimary,
          displayColor: AppColors.textPrimary,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.electricBlue,
            foregroundColor: Colors.white,
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.electricBlue,
            side: const BorderSide(color: AppColors.border),
          ),
        ),
      ),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: AppColors.background,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarColor: AppColors.background,
          systemNavigationBarIconBrightness: Brightness.dark,
          systemNavigationBarDividerColor: AppColors.border,
        ),
        child: FloatingEkaLifecycleController(
          navigatorKey: appNavigatorKey,
          routeObserver: appRouteObserver,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      initialRoute: AppRoutes.splash,
      onGenerateInitialRoutes: (initialRoute) => [
        MaterialPageRoute<void>(
          settings: RouteSettings(name: initialRoute),
          builder: (context) => const SplashScreen(),
        ),
      ],
      routes: {
        AppRoutes.splash: (context) => const SplashScreen(),
        AppRoutes.loading: (context) => const LoadingScreen(),
        AppRoutes.home: (context) => const HomeScreen(),
        AppRoutes.todo: (context) => const TodoScreen(),
        AppRoutes.finance: (context) => const FinanceScreen(),
        AppRoutes.habit: (context) => const HabitScreen(),
        AppRoutes.notes: (context) => const NotesScreen(),
        AppRoutes.settings: (context) => const SettingsScreen(),
        AppRoutes.userIdentity: (context) => const UserIdentityScreen(),
        AppRoutes.aiAssistant: (context) {
          final arguments = ModalRoute.of(context)?.settings.arguments;
          if (arguments is AiChatRouteArguments) {
            return AiChatScreen(
              initialPrompt: arguments.initialPrompt,
              autoStartVoiceWake: arguments.autoStartVoiceWake,
            );
          }
          return AiChatScreen(
            initialPrompt: arguments is String ? arguments : null,
          );
        },
      },
    );
  }
}
