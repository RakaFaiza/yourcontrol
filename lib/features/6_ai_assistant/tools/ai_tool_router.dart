import 'dart:io';

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/services.dart';
import 'package:installed_apps/index.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/app_data_refresh_notifier.dart';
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

class AiWriteActionReceipt {
  const AiWriteActionReceipt({
    required this.confirmation,
    required this.undo,
    this.newBalance,
  });

  final String confirmation;
  final Future<void> Function() undo;
  final int? newBalance;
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
      'todolist',
      'to-do',
      'to do list',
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

  Future<AiWriteActionReceipt> executeWriteAction(
    Map<String, Object?> action, {
    required String userMessage,
  }) async {
    if (!_hasExplicitWriteIntent(action['tool'], userMessage)) {
      throw StateError(
        'Perintah ini tidak meminta perubahan data secara eksplisit, jadi '
        'tidak ada perubahan yang dilakukan.',
      );
    }
    if (!await _settingsService.allowAiDataAccess) {
      throw StateError(
        'Izin akses data AI sedang dinonaktifkan. Tidak ada perubahan '
        'yang dilakukan.',
      );
    }

    switch (action['tool']) {
      case 'manage_finance':
        return _manageFinance(action);
      case 'log_habit':
        return _logHabit(action);
      case 'add_todo':
        return _addTodo(action);
      default:
        throw const FormatException('Jenis aksi Eka tidak dikenali.');
    }
  }

  Future<AiWriteActionReceipt> _manageFinance(
    Map<String, Object?> action,
  ) async {
    final walletName = _stringParameter(action, 'wallet_name');
    final type = _stringParameter(action, 'type').toLowerCase();
    if (type != 'in' && type != 'out') {
      throw const FormatException('Jenis transaksi harus "in" atau "out".');
    }

    final amountValue = action['amount'];
    if (amountValue is! num ||
        !amountValue.isFinite ||
        amountValue <= 0 ||
        amountValue != amountValue.roundToDouble()) {
      throw const FormatException(
        'Nominal harus berupa angka bulat yang lebih besar dari nol.',
      );
    }
    final amount = amountValue.toInt();
    final suppliedReason = action['reason'];
    final reason = suppliedReason is String && suppliedReason.trim().isNotEmpty
        ? suppliedReason.trim()
        : 'Catatan via Eka';

    final accounts = await _financeService.getAllAccounts();
    if (accounts.isEmpty) {
      throw StateError('Belum ada tabungan. Buat tabungan terlebih dahulu.');
    }
    final account = _resolveNamedItem(
      query: walletName,
      items: accounts,
      getName: (item) => item.name,
      preferFirst: _isPrimaryWallet(walletName),
      itemLabel: 'tabungan',
    );
    final accountId = account.id;
    if (accountId == null) {
      throw StateError('Tabungan terpilih tidak memiliki ID yang valid.');
    }

    final transactionId = type == 'in'
        ? await _financeService.addIncome(accountId, amount, reason)
        : await _financeService.addExpense(accountId, amount, reason);
    final updatedAccounts = await _financeService.getAllAccounts();
    final updatedAccount = updatedAccounts.firstWhere(
      (item) => item.id == accountId,
      orElse: () => throw StateError(
        'Saldo tabungan tidak ditemukan setelah mutasi disimpan.',
      ),
    );
    AppDataRefreshNotifier.instance.notifyDataChanged();

    return AiWriteActionReceipt(
      confirmation:
          'Mutasi ${type == 'in' ? 'pemasukan' : 'pengeluaran'} '
          '${formatRupiah(amount)} pada ${account.name} '
          '(Alasan: $reason) berhasil dicatat.',
      newBalance: updatedAccount.balance,
      undo: () async {
        await _financeService.undoTransaction(accountId, transactionId);
        AppDataRefreshNotifier.instance.notifyDataChanged();
      },
    );
  }

  Future<AiWriteActionReceipt> _logHabit(Map<String, Object?> action) async {
    final habitName = _stringParameter(action, 'habit_name');
    final reason = _stringParameter(action, 'reason');
    if (reason.trim().isEmpty) {
      throw const FormatException(
        'Alasan wajib disebutkan untuk mencatat upaya habit.',
      );
    }

    final habits = [
      ...await _habitService.getHabitsByType(HabitModel.goodType),
      ...await _habitService.getHabitsByType(HabitModel.badType),
    ];
    if (habits.isEmpty) {
      throw StateError('Belum ada habit yang dapat dicatat.');
    }
    final habit = _resolveNamedItem(
      query: habitName,
      items: habits,
      getName: (item) => item.name,
      preferFirst: false,
      itemLabel: 'habit',
    );
    final habitId = habit.id;
    if (habitId == null) {
      throw StateError('Habit terpilih tidak memiliki ID yang valid.');
    }

    final effortNumber = await _habitService.recordEffort(habitId, reason);
    AppDataRefreshNotifier.instance.notifyDataChanged();

    return AiWriteActionReceipt(
      confirmation:
          'Upaya habit "${habit.name}" ke-$effortNumber berhasil dicatat '
          '(Alasan: ${reason.trim()}).',
      undo: () async {
        await _habitService.undoEffort(habitId, effortNumber);
        AppDataRefreshNotifier.instance.notifyDataChanged();
      },
    );
  }

  Future<AiWriteActionReceipt> _addTodo(Map<String, Object?> action) async {
    final title = _stringParameter(action, 'title');
    final dueDate = _normalizeDueDate(_stringParameter(action, 'due_date'));
    final todoId = await _todoService.addTodo(title, dueDate);
    AppDataRefreshNotifier.instance.notifyDataChanged();

    return AiWriteActionReceipt(
      confirmation: 'Tugas "${title.trim()}" untuk $dueDate berhasil dicatat.',
      undo: () async {
        final deletedRows = await _todoService.deleteTodo(todoId);
        if (deletedRows == 0) {
          throw StateError('Tugas tidak ditemukan atau sudah dibatalkan.');
        }
        AppDataRefreshNotifier.instance.notifyDataChanged();
      },
    );
  }

  String _stringParameter(Map<String, Object?> action, String name) {
    final value = action[name];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('Parameter "$name" wajib diisi.');
    }
    return value.trim();
  }

  String _normalizeDueDate(String value) {
    final normalized = value.trim().toLowerCase();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (normalized == 'hari ini') {
      return DateFormat('yyyy-MM-dd').format(today);
    }
    if (normalized == 'besok' || normalized == 'esok') {
      return DateFormat(
        'yyyy-MM-dd',
      ).format(today.add(const Duration(days: 1)));
    }

    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      throw const FormatException(
        'Tanggal tugas harus menggunakan format YYYY-MM-DD, "hari ini", '
        'atau "besok".',
      );
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null || DateFormat('yyyy-MM-dd').format(parsed) != value) {
      throw const FormatException('Tanggal tugas tidak valid.');
    }
    return value;
  }

  T _resolveNamedItem<T>({
    required String query,
    required List<T> items,
    required String Function(T item) getName,
    required bool preferFirst,
    required String itemLabel,
  }) {
    if (items.length == 1 || preferFirst) return items.first;
    if (query.trim().isEmpty) {
      throw FormatException('Nama $itemLabel perlu diperjelas.');
    }

    final normalizedQuery = _normalizeName(query);
    final exactMatches = items
        .where((item) => _normalizeName(getName(item)) == normalizedQuery)
        .toList(growable: false);
    if (exactMatches.length == 1) return exactMatches.first;
    if (exactMatches.length > 1) {
      throw FormatException('Ada lebih dari satu $itemLabel bernama "$query".');
    }

    final partialMatches = items
        .where((item) {
          final name = _normalizeName(getName(item));
          return name.contains(normalizedQuery) ||
              normalizedQuery.contains(name);
        })
        .toList(growable: false);
    if (partialMatches.length == 1) return partialMatches.first;
    if (partialMatches.length > 1) {
      throw FormatException(
        'Nama $itemLabel "$query" cocok dengan beberapa pilihan. '
        'Sebutkan nama yang lebih spesifik.',
      );
    }

    final ranked =
        items
            .map(
              (item) => (
                item: item,
                distance: _editDistance(
                  normalizedQuery,
                  _normalizeName(getName(item)),
                ),
              ),
            )
            .toList(growable: false)
          ..sort((a, b) => a.distance.compareTo(b.distance));
    final best = ranked.first;
    final maxLength =
        normalizedQuery.length > _normalizeName(getName(best.item)).length
        ? normalizedQuery.length
        : _normalizeName(getName(best.item)).length;
    if (best.distance / maxLength > 0.4) {
      throw FormatException(
        '$itemLabel "$query" tidak ditemukan. Periksa nama dan coba lagi.',
      );
    }
    if (ranked.length > 1 && ranked[1].distance == best.distance) {
      throw FormatException(
        'Nama $itemLabel "$query" cocok dengan beberapa pilihan. '
        'Sebutkan nama yang lebih spesifik.',
      );
    }
    return best.item;
  }

  String _normalizeName(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

  int _editDistance(String left, String right) {
    if (left.isEmpty) return right.length;
    if (right.isEmpty) return left.length;

    var previous = List<int>.generate(right.length + 1, (index) => index);
    for (var leftIndex = 0; leftIndex < left.length; leftIndex++) {
      final current = List<int>.filled(right.length + 1, 0)
        ..[0] = leftIndex + 1;
      for (var rightIndex = 0; rightIndex < right.length; rightIndex++) {
        final substitutionCost = left[leftIndex] == right[rightIndex] ? 0 : 1;
        current[rightIndex + 1] = [
          current[rightIndex] + 1,
          previous[rightIndex + 1] + 1,
          previous[rightIndex] + substitutionCost,
        ].reduce((a, b) => a < b ? a : b);
      }
      previous = current;
    }
    return previous.last;
  }

  bool _isPrimaryWallet(String walletName) {
    final normalized = _normalizeName(walletName);
    return normalized.contains('utama') || normalized.contains('main');
  }

  bool _hasExplicitWriteIntent(Object? tool, String message) {
    final normalized = message.toLowerCase();
    final requestsChange = RegExp(
      r'\b(tambah(?:kan)?|catat(?:kan)?|absen|rekam|simpan|masukkan|setor|'
      r'kurangi|keluarkan|ingatkan|jadwalkan)\b',
    ).hasMatch(normalized);
    final asksForAdvice = RegExp(
      r'\b(apakah|haruskah|sebaiknya|bagaimana cara|cara mencatat|'
      r'cara menambah|hanya ingin tahu|cuma tanya|sekadar tanya|'
      r'tidak usah|nggak usah|gak usah|jangan)\b',
    ).hasMatch(normalized);
    final requestsTodoCreation = RegExp(
      r'\bbuat(?:kan)?\s+(?:daftar\s+)?tugas\b',
    ).hasMatch(normalized);
    if ((!requestsChange && !requestsTodoCreation) || asksForAdvice) {
      return false;
    }

    switch (tool) {
      case 'manage_finance':
        return _containsAny(normalized, const [
          'tabungan',
          'saldo',
          'keuangan',
          'uang',
          'pemasukan',
          'pengeluaran',
        ]);
      case 'log_habit':
        return _containsAny(normalized, const [
          'habit',
          'kebiasaan',
          'upaya',
          'menabung',
          'olahraga',
          'begadang',
        ]);
      case 'add_todo':
        return _containsAny(normalized, const [
          'tugas',
          'todo',
          'todolist',
          'to-do',
          'to do list',
          'kerjakan',
          'ingatkan',
          'jadwalkan',
        ]);
      default:
        return false;
    }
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
