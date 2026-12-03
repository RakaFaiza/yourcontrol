import 'dart:io';

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/services.dart';
import 'package:installed_apps/index.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/formatters.dart';
import '../../1_todo/models/todo_model.dart';
import '../../1_todo/services/todo_service.dart';
import '../../2_finance/models/finance_model.dart';
import '../../2_finance/services/finance_service.dart';
import '../../3_habit/models/habit_model.dart';
import '../../3_habit/services/habit_service.dart';
import '../../5_settings/services/backup_service.dart';

class AiToolResult {
  const AiToolResult({this.directResponse, this.injectedContext});

  const AiToolResult.direct(String response)
    : directResponse = response,
      injectedContext = null;

  final String? directResponse;
  final String? injectedContext;
}

class AiToolRouter {
  AiToolRouter({
    SettingsAndBackupService? settingsService,
    TodoService? todoService,
    FinanceService? financeService,
    HabitService? habitService,
  }) : _settingsService = settingsService ?? SettingsAndBackupService(),
       _todoService = todoService ?? TodoService(),
       _financeService = financeService ?? FinanceService(),
       _habitService = habitService ?? HabitService();

  static const secretNotesReply =
      'Catatan rahasia terenkripsi penuh dan terisolasi dari jangkauanku. '
      'Buka secara manual menggunakan PIN-mu.';

  static const _appAliases = <String, List<String>>{
    'wa': ['whatsapp'],
    'whatsapp': ['whatsapp'],
    'ig': ['instagram'],
    'yt': ['youtube'],
    'tt': ['tiktok'],
    'fb': ['facebook'],
    'tele': ['telegram'],
    'tg': ['telegram'],
    'galeri': ['gallery', 'photos'],
    'pengaturan': ['settings'],
    'setting': ['settings'],
    'kamera': ['camera', 'kamera'],
    'kalkulator': ['calculator', 'kalkulator'],
  };

  final SettingsAndBackupService _settingsService;
  final TodoService _todoService;
  final FinanceService _financeService;
  final HabitService _habitService;

  Future<AiToolResult> route(String userMessage) async {
    final normalizedMessage = userMessage.toLowerCase().trim();

    if (_mentionsSecretNotes(normalizedMessage)) {
      return const AiToolResult.direct(secretNotesReply);
    }

    final appRequest = _appRequestFor(normalizedMessage);
    if (appRequest != null) {
      return _openApp(appRequest);
    }

    final wantsTodos = _containsAny(normalizedMessage, const [
      'tugas',
      'todo',
      'to-do',
      'deadline',
      'jadwal',
      'kalender',
      'calendar',
      'tanggal',
    ]);
    final wantsFinance = _containsAny(normalizedMessage, const [
      'saldo',
      'tabungan',
      'keuangan',
      'uang',
      'pengeluaran',
      'pemasukan',
    ]);
    final wantsHabits = _containsAny(normalizedMessage, const [
      'habit',
      'kebiasaan',
      'begadang',
      'upaya',
    ]);
    if (!wantsTodos && !wantsFinance && !wantsHabits) {
      return const AiToolResult();
    }

    if (!await _settingsService.allowAiDataAccess) {
      return const AiToolResult.direct(
        'Izin akses data pribadiku sedang dinonaktifkan. Aktifkan kembali '
        'melalui Pengaturan jika kamu ingin aku membacanya.',
      );
    }

    final sections = <String>[];
    if (wantsTodos) {
      sections.add(await _loadTodoContext(normalizedMessage));
    }
    if (wantsFinance) {
      sections.add(await _loadFinanceContext());
    }
    if (wantsHabits) {
      sections.add(await _loadHabitContext());
    }

    return AiToolResult(injectedContext: sections.join('\n\n'));
  }

  Future<AiToolResult> _openApp(_AppRequest request) async {
    if (!await _settingsService.allowAiDeviceControl) {
      return AiToolResult.direct(
        'Izin kendali perangkat sedang dinonaktifkan. Aktifkan melalui '
        'Pengaturan jika kamu ingin aku membuka ${request.label}.',
      );
    }
    if (!Platform.isAndroid) {
      return AiToolResult.direct(
        'Aku hanya dapat membuka aplikasi langsung di perangkat Android.',
      );
    }

    try {
      if (request.isWhatsApp) {
        const whatsappPackages = ['com.whatsapp', 'com.whatsapp.w4b'];
        for (final packageName in whatsappPackages) {
          if (await _tryStartInstalledApp(packageName)) {
            return const AiToolResult.direct('WhatsApp sudah kubuka, Tuan.');
          }
        }

        for (final packageName in whatsappPackages) {
          try {
            await AndroidIntent(
              action: 'android.intent.action.MAIN',
              category: 'android.intent.category.LAUNCHER',
              package: packageName,
            ).launch();
            return const AiToolResult.direct('WhatsApp sudah kubuka, Tuan.');
          } on PlatformException {
            continue;
          }
        }

        return const AiToolResult.direct(
          'Aplikasi WhatsApp tidak ditemukan terinstal di perangkat ini, '
          'Tuan.',
        );
      }

      final apps = await InstalledApps.getInstalledApps(false, false, '');
      final app = _findInstalledApp(apps, request.searchTerms);
      if (app == null) {
        return AiToolResult.direct(
          'Aplikasi ${request.label} tidak ditemukan terinstal di perangkat '
          'ini, Tuan.',
        );
      }

      final launched = await InstalledApps.startApp(app.packageName);
      if (launched != true) {
        return AiToolResult.direct(
          'Aplikasi ${app.name} ditemukan, tetapi tidak dapat dibuka saat ini, '
          'Tuan.',
        );
      }
      return AiToolResult.direct('${app.name} sudah kubuka, Tuan.');
    } on PlatformException catch (error) {
      return AiToolResult.direct(
        'Aplikasi ${request.label} gagal dibuka: ${error.message ?? error.code}.',
      );
    }
  }

  Future<bool> _tryStartInstalledApp(String packageName) async {
    try {
      return await InstalledApps.startApp(packageName) == true;
    } on PlatformException {
      return false;
    }
  }

  _AppRequest? _appRequestFor(String message) {
    final commandMatch = RegExp(
      r'^(?:tolong\s+)?(?:buka(?:kan)?|bukakan|jalankan|luncurkan)\s+',
    ).firstMatch(message);
    if (commandMatch == null) {
      return null;
    }
    final rawTarget = message
        .substring(commandMatch.end)
        .replaceFirst(RegExp(r'^aplikasi\s+'), '')
        .replaceFirst(RegExp(r'\s+(?:dong|ya|sekarang|please|tuan)$'), '')
        .replaceAll(RegExp(r'[.!?,]+$'), '')
        .trim();
    if (rawTarget.isEmpty ||
        RegExp(r'\b(kalender|calendar|jadwal)\b').hasMatch(rawTarget)) {
      return null;
    }

    final targetWords = rawTarget.split(RegExp(r'\s+'));
    final firstWord = targetWords.first;
    final searchTerms = _appAliases[firstWord] ?? [rawTarget];
    final isWhatsApp = searchTerms.contains('whatsapp');
    final label = isWhatsApp ? 'WhatsApp' : _displayAppName(searchTerms.first);
    return _AppRequest(
      label: label,
      searchTerms: searchTerms,
      isWhatsApp: isWhatsApp,
    );
  }

  AppInfo? _findInstalledApp(List<AppInfo> apps, List<String> searchTerms) {
    for (final term in searchTerms) {
      final normalizedTerm = _normalizeAppName(term);
      final exactMatches = apps.where(
        (app) => _normalizeAppName(app.name) == normalizedTerm,
      );
      if (exactMatches.isNotEmpty) return exactMatches.first;
    }

    for (final term in searchTerms) {
      final normalizedTerm = _normalizeAppName(term);
      final matches = apps.where((app) {
        final normalizedName = _normalizeAppName(app.name);
        return normalizedName.contains(normalizedTerm);
      });
      if (matches.isNotEmpty) return matches.first;
    }
    return null;
  }

  String _normalizeAppName(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  String _displayAppName(String value) {
    if (value.isEmpty) return 'aplikasi';
    return '${value[0].toUpperCase()}${value.substring(1)}';
  }

  Future<String> _loadTodoContext(String message) async {
    final activeTodos = await _todoService.getActiveTodos();
    final completedTodos = await _todoService.getCompletedTodos();
    final targetDate = _dateInMessage(message);
    final targetMonth = _monthInMessage(message);
    Iterable<TodoModel> selectedActive = activeTodos;
    Iterable<TodoModel> selectedCompleted = completedTodos;
    String dateLabel = 'semua tanggal';
    if (targetDate != null) {
      selectedActive = activeTodos.where((todo) => todo.dueDate == targetDate);
      selectedCompleted = completedTodos.where(
        (todo) => todo.dueDate == targetDate,
      );
      dateLabel = 'tanggal $targetDate';
    } else if (targetMonth != null) {
      selectedActive = activeTodos.where(
        (todo) => todo.dueDate.startsWith(targetMonth),
      );
      selectedCompleted = completedTodos.where(
        (todo) => todo.dueDate.startsWith(targetMonth),
      );
      dateLabel = 'bulan $targetMonth';
    }

    return 'TUGAS ($dateLabel):\n'
        '${_formatTodos(selectedActive, completed: false)}\n'
        '${_formatTodos(selectedCompleted, completed: true)}';
  }

  String _formatTodos(Iterable<TodoModel> todos, {required bool completed}) {
    final list = todos.toList(growable: false);
    if (list.isEmpty) {
      return completed ? 'Selesai: tidak ada.' : 'Aktif: tidak ada.';
    }
    final label = completed ? 'Selesai' : 'Aktif';
    return '$label:\n${list.map((todo) => '- ${todo.title} (${todo.dueDate})').join('\n')}';
  }

  Future<String> _loadFinanceContext() async {
    final accounts = await _financeService.getAllAccounts();
    final total = await _financeService.getTotalAllBalances();
    if (accounts.isEmpty) {
      return 'KEUANGAN:\nBelum ada tabungan. Total saldo Rp 0.';
    }

    final lines = <String>['Total seluruh tabungan: ${formatRupiah(total)}'];
    for (final SavingsAccountModel account in accounts) {
      lines.add('- ${account.name}: ${formatRupiah(account.balance)}');
      final accountId = account.id;
      if (accountId == null) continue;
      final transactions = await _financeService.getTransactionsByAccount(
        accountId,
      );
      final recentExpenses = transactions
          .where((transaction) => !transaction.isIncome)
          .take(3);
      for (final transaction in recentExpenses) {
        lines.add(
          '  Pengeluaran ${formatRupiah(transaction.amount)}: '
          '${transaction.reason}',
        );
      }
    }
    return 'KEUANGAN:\n${lines.join('\n')}';
  }

  Future<String> _loadHabitContext() async {
    final goodHabits = await _habitService.getHabitsByType(HabitModel.goodType);
    final badHabits = await _habitService.getHabitsByType(HabitModel.badType);
    if (goodHabits.isEmpty && badHabits.isEmpty) {
      return 'HABIT:\nBelum ada habit yang tercatat.';
    }
    final lines = <String>['HABIT:'];
    for (final habit in goodHabits) {
      lines.add('- Baik: ${habit.name}, upaya ${habit.effortCount}.');
    }
    for (final habit in badHabits) {
      lines.add('- Buruk: ${habit.name}, upaya ${habit.effortCount}.');
    }
    return lines.join('\n');
  }

  String? _monthInMessage(String message) {
    final now = DateTime.now();
    if (RegExp(r'\bbulan ini\b').hasMatch(message)) {
      return DateFormat('yyyy-MM').format(now);
    }

    const monthNames = <String, int>{
      'januari': DateTime.january,
      'februari': DateTime.february,
      'maret': DateTime.march,
      'april': DateTime.april,
      'mei': DateTime.may,
      'juni': DateTime.june,
      'juli': DateTime.july,
      'agustus': DateTime.august,
      'september': DateTime.september,
      'oktober': DateTime.october,
      'november': DateTime.november,
      'desember': DateTime.december,
    };
    for (final entry in monthNames.entries) {
      if (RegExp(
        r'\bbulan\s+' + RegExp.escape(entry.key) + r'\b',
      ).hasMatch(message)) {
        return '${now.year}-${entry.value.toString().padLeft(2, '0')}';
      }
    }
    return null;
  }

  String? _dateInMessage(String message) {
    final now = DateTime.now();
    if (RegExp(r'\bhari ini\b').hasMatch(message)) {
      return DateFormat('yyyy-MM-dd').format(now);
    }
    if (RegExp(r'\b(besok|esok)\b').hasMatch(message)) {
      return DateFormat(
        'yyyy-MM-dd',
      ).format(DateTime(now.year, now.month, now.day + 1));
    }

    const months = <String, int>{
      'januari': 1,
      'februari': 2,
      'maret': 3,
      'april': 4,
      'mei': 5,
      'juni': 6,
      'juli': 7,
      'agustus': 8,
      'september': 9,
      'oktober': 10,
      'november': 11,
      'desember': 12,
    };
    final match = RegExp(
      r'\b(\d{1,2})\s+(januari|februari|maret|april|mei|juni|juli|'
      r'agustus|september|oktober|november|desember)\b',
    ).firstMatch(message);
    if (match == null) return null;

    final day = int.parse(match.group(1)!);
    final month = months[match.group(2)]!;
    var year = now.year;
    var parsed = DateTime(year, month, day);
    if (parsed.month != month || parsed.day != day) return null;
    if (parsed.isBefore(DateTime(now.year, now.month, now.day))) {
      year++;
      parsed = DateTime(year, month, day);
      if (parsed.month != month || parsed.day != day) return null;
    }
    return DateFormat('yyyy-MM-dd').format(parsed);
  }

  bool _mentionsSecretNotes(String message) =>
      message.contains('catatan rahasia') || message.contains('secret note');

  bool _containsAny(String value, List<String> keywords) =>
      keywords.any(value.contains);
}

class _AppRequest {
  const _AppRequest({
    required this.label,
    required this.searchTerms,
    required this.isWhatsApp,
  });

  final String label;
  final List<String> searchTerms;
  final bool isWhatsApp;
}
