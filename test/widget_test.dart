import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yourcontrol/core/constants/app_routes.dart';
import 'package:yourcontrol/core/security/encryption_helper.dart';
import 'package:yourcontrol/core/utils/formatters.dart';
import 'package:yourcontrol/features/0_onboarding/home_screen.dart';
import 'package:yourcontrol/features/0_onboarding/splash_screen.dart';
import 'package:yourcontrol/features/2_finance/models/finance_model.dart';
import 'package:yourcontrol/features/2_finance/screens/finance_screen.dart';
import 'package:yourcontrol/features/2_finance/services/finance_service.dart';
import 'package:yourcontrol/features/3_habit/models/habit_model.dart';
import 'package:yourcontrol/features/3_habit/screens/habit_screen.dart';
import 'package:yourcontrol/features/3_habit/services/habit_service.dart';
import 'package:yourcontrol/features/4_secret_notes/models/note_model.dart';
import 'package:yourcontrol/features/4_secret_notes/screens/notes_screen.dart';
import 'package:yourcontrol/features/4_secret_notes/services/note_service.dart';
import 'package:yourcontrol/features/5_settings/screens/settings_screen.dart';
import 'package:yourcontrol/features/5_settings/services/backup_service.dart';
import 'package:yourcontrol/features/6_ai_assistant/engine/local_llm_engine.dart';
import 'package:yourcontrol/features/6_ai_assistant/tools/ai_tool_router.dart';
import 'package:yourcontrol/features/6_ai_assistant/tools/eka_action_parser.dart';
import 'package:yourcontrol/features/8_user_identity/screens/user_identity_screen.dart';
import 'package:yourcontrol/features/8_user_identity/services/user_profile_service.dart';
import 'package:yourcontrol/features/1_todo/models/todo_model.dart';
import 'package:yourcontrol/features/1_todo/services/todo_service.dart';
import 'package:yourcontrol/features/1_todo/screens/todo_screen.dart';
import 'package:yourcontrol/main.dart';

void main() {
  testWidgets('application starts on the Your Control splash screen', (
    tester,
  ) async {
    await tester.pumpWidget(const YourControlApp());

    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('Your Control'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('home opens a feature and its back button returns home', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          todoCountLoader: () async => 0,
          totalSavingsLoader: () async => 0,
        ),
        routes: {
          AppRoutes.todo: (context) =>
              TodoScreen(todoService: _FakeTodoService()),
          AppRoutes.habit: (context) =>
              HabitScreen(habitService: _FakeHabitService()),
          AppRoutes.notes: (context) =>
              NotesScreen(noteService: _FakeNoteService()),
        },
      ),
    );

    expect(find.byType(BackButton), findsNothing);
    expect(find.text('6 modul'), findsOneWidget);
    expect(find.text('Identitas & Profil'), findsOneWidget);
    await tester.ensureVisible(find.text('To-Do List'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('To-Do List'));
    await tester.pumpAndSettle();
    expect(find.text('Tugas Aktif'), findsOneWidget);
    expect(find.text('Histori Selesai'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Halo, Selamat Datang!'), findsOneWidget);

    await tester.ensureVisible(find.text('Habit Tracker'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Habit Tracker'));
    await tester.pumpAndSettle();
    expect(find.text('Habit Baik'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Catatan Rahasia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Catatan Rahasia'));
    await tester.pumpAndSettle();
    expect(find.text('Catatan Rahasia'), findsOneWidget);
    expect(find.text('Rencana pribadi'), findsOneWidget);
  });

  test('TodoModel serializes and deserializes database fields', () {
    final completedAt = DateTime.utc(2026, 11, 28, 10);
    final todo = TodoModel(
      id: 7,
      title: 'Review tugas',
      dueDate: '2026-11-29',
      isCompleted: true,
      completedAt: completedAt,
    );

    final restored = TodoModel.fromMap(todo.toMap());

    expect(restored.id, 7);
    expect(restored.title, 'Review tugas');
    expect(restored.dueDate, '2026-11-29');
    expect(restored.isCompleted, isTrue);
    expect(restored.completedAt, completedAt);
  });

  test('finance models serialize database fields and format rupiah', () {
    final createdAt = DateTime.utc(2026, 11, 28, 10);
    final account = SavingsAccountModel(
      id: 2,
      name: 'Dana darurat',
      balance: 50000,
      createdAt: createdAt,
    );
    final transaction = TransactionModel(
      id: 3,
      accountId: 2,
      type: TransactionModel.incomeType,
      amount: 50000,
      reason: 'Setoran awal',
      createdAt: createdAt,
    );

    expect(SavingsAccountModel.fromMap(account.toMap()).balance, 50000);
    expect(
      TransactionModel.fromMap(transaction.toMap()).reason,
      'Setoran awal',
    );
    expect(formatRupiah(50000), 'Rp 50.000');
  });

  testWidgets('finance screen shows account balance and transaction history', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: FinanceScreen(financeService: _FakeFinanceService())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Keuangan & Tabungan'), findsOneWidget);
    expect(find.text('Rp 50.000'), findsWidgets);
    expect(find.text('Setoran awal'), findsOneWidget);
    expect(find.text('Tambah Saldo'), findsOneWidget);
    expect(find.text('Catat Pengeluaran'), findsOneWidget);
  });

  testWidgets('finance mutation history can be expanded and collapsed', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: FinanceScreen(financeService: _ManyTransactionsFinanceService()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Transaksi 1'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Transaksi 5'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Transaksi 5'), findsOneWidget);
    expect(find.text('Transaksi 6'), findsNothing);
    expect(find.text('Lihat Semua (7)'), findsOneWidget);

    await tester.ensureVisible(find.text('Lihat Semua (7)'));
    await tester.tap(find.text('Lihat Semua (7)'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Sembunyikan'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Sembunyikan'), findsOneWidget);
    expect(find.byType(ListView), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Transaksi 7'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Transaksi 7'), findsOneWidget);
  });

  testWidgets('identity screen saves the active user profile locally', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final service = UserProfileService();
    await tester.pumpWidget(
      MaterialApp(home: UserIdentityScreen(profileService: service)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Raka Faiza Billah | RF Digital Studio'), findsOneWidget);
    expect(
      find.textContaining('studio kreatif digital milik Raka Faiza Billah'),
      findsOneWidget,
    );
    expect(find.textContaining('100% kontrol pribadi'), findsOneWidget);
    expect(find.text('PENCIPTA PATEN'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(3));

    await tester.enterText(find.byType(TextField).at(0), 'Nadia');
    await tester.enterText(find.byType(TextField).at(1), 'Kak');
    await tester.enterText(find.byType(TextField).at(2), 'Menabung');
    await tester.ensureVisible(find.text('Simpan Profil'));
    await tester.tap(find.text('Simpan Profil'));
    await tester.pumpAndSettle();

    final profile = await service.getProfile();
    expect(profile.name, 'Nadia');
    expect(profile.greeting, 'Kak');
    expect(profile.priority, 'Menabung');
  });

  testWidgets(
    'finance account switching uses the preloaded transaction cache',
    (tester) async {
      final service = _CachedFinanceService();
      await tester.pumpWidget(
        MaterialApp(home: FinanceScreen(financeService: service)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Riwayat Tabungan 1'), findsOneWidget);
      expect(service.transactionLoads, {1: 1, 2: 1});

      await tester.tap(find.text('Tabungan 2'));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Riwayat Tabungan 2'), findsOneWidget);
      expect(service.transactionLoads, {1: 1, 2: 1});
    },
  );

  test('habit models serialize and deserialize their database columns', () {
    final createdAt = DateTime.utc(2026, 11, 28, 10);
    final habit = HabitModel(
      id: 8,
      name: 'Menabung',
      type: HabitModel.goodType,
      effortCount: 2,
      createdAt: createdAt,
    );
    final log = HabitLogModel(
      id: 9,
      habitId: 8,
      effortNumber: 2,
      reason: 'Menabung 5000 rupiah',
      createdAt: createdAt,
    );

    expect(HabitModel.fromMap(habit.toMap()).effortCount, 2);
    expect(HabitLogModel.fromMap(log.toMap()).reason, 'Menabung 5000 rupiah');
  });

  testWidgets('habit screen displays good and bad habit tabs', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: HabitScreen(habitService: _FakeHabitService())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Habit Tracker'), findsOneWidget);
    expect(find.text('Habit Baik'), findsOneWidget);
    expect(find.text('Habit Buruk'), findsOneWidget);
    expect(find.text('Menabung'), findsOneWidget);

    await tester.tap(find.text('Habit Buruk'));
    await tester.pumpAndSettle();
    expect(find.text('Berhenti menunda'), findsOneWidget);
    expect(find.text('Makin tinggi makin buruk'), findsOneWidget);
  });

  testWidgets('secret note requires PIN and three-step delete authorization', (
    tester,
  ) async {
    final service = _FakeNoteService();
    await tester.pumpWidget(
      MaterialApp(home: NotesScreen(noteService: service)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rencana pribadi'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'salah');
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    expect(find.text('PIN atau Password salah!'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '1234');
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    expect(find.text('Isi pribadi'), findsOneWidget);

    await tester.tap(find.text('Hapus Catatan'));
    await tester.pumpAndSettle();
    expect(
      find.text('Peringatan Sistem (1/3): Hapus Catatan?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Lanjutkan (1/3)'));
    await tester.pumpAndSettle();
    expect(
      find.text('Peringatan Sistem (2/3): Tidak Dapat Dipulihkan'),
      findsOneWidget,
    );
    await tester.tap(find.text('Saya Paham (2/3)'));
    await tester.pumpAndSettle();
    expect(
      find.text('Peringatan Sistem (3/3): Otorisasi Akhir'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField).last, '1234');
    await tester.tap(find.text('Otorisasi Hapus'));
    await tester.pumpAndSettle();

    expect(service.deleted, isTrue);
    expect(find.text('Brankas catatan masih kosong'), findsOneWidget);
    expect(find.text('Catatan rahasia telah dimusnahkan'), findsOneWidget);
  });

  testWidgets('secret note editor back and lock controls remain interactive', (
    tester,
  ) async {
    final service = _FakeNoteService();
    await tester.pumpWidget(
      MaterialApp(home: NotesScreen(noteService: service)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Rencana pribadi'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '1234');
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    expect(find.text('Isi pribadi'), findsOneWidget);

    await tester.tap(find.byTooltip('Kunci catatan'));
    await tester.pumpAndSettle();
    expect(find.text('Catatan Rahasia'), findsOneWidget);

    await tester.tap(find.text('Rencana pribadi'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '1234');
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();
    expect(find.text('Catatan Rahasia'), findsOneWidget);
  });

  testWidgets('secret note edits persist after returning to the list', (
    tester,
  ) async {
    final service = _FakeNoteService();
    await tester.pumpWidget(
      MaterialApp(home: NotesScreen(noteService: service)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rencana pribadi'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '1234');
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Judul diperbarui');
    await tester.enterText(find.byType(TextField).last, 'Isi diperbarui');
    await tester.tap(find.text('Simpan Perubahan'));
    await tester.pumpAndSettle();
    expect(service.note.title, 'Judul diperbarui');
    expect(service.content, 'Isi diperbarui');

    await tester.tap(find.byTooltip('Kunci catatan'));
    await tester.pumpAndSettle();
    expect(find.text('Judul diperbarui'), findsOneWidget);

    await tester.tap(find.text('Judul diperbarui'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '1234');
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    expect(find.text('Isi diperbarui'), findsOneWidget);
  });

  test('secret note encryption decrypts only with the correct password', () {
    final encryptionHelper = EncryptionHelper();
    final salt = encryptionHelper.generateRandomBase64(16);
    final iv = encryptionHelper.generateRandomBase64(16);
    final encrypted = encryptionHelper.encryptText(
      'Konten rahasia',
      'pin-kuat-123',
      salt,
      iv,
    );

    expect(
      encryptionHelper.decryptText(encrypted, 'pin-kuat-123', salt, iv),
      'Konten rahasia',
    );
    expect(
      encryptionHelper.decryptText(encrypted, 'pin-salah', salt, iv),
      isNull,
    );
    expect(
      encryptionHelper.generateRandomBase64(16),
      isNot(encryptionHelper.generateRandomBase64(16)),
    );
  });

  test('SecretNoteModel serializes encrypted database fields', () {
    final note = SecretNoteModel(
      id: 5,
      title: 'Rencana pribadi',
      encryptedContent: 'ciphertext',
      salt: 'c2FsdA==',
      iv: 'aXY=',
      updatedAt: DateTime.utc(2026, 11, 28, 12),
    );

    final restored = SecretNoteModel.fromMap(note.toMap());
    expect(restored.id, 5);
    expect(restored.title, note.title);
    expect(restored.encryptedContent, note.encryptedContent);
    expect(restored.updatedAt, note.updatedAt);
  });

  test('settings preferences use their defaults and persist changes', () async {
    SharedPreferences.setMockInitialValues({});
    final service = SettingsAndBackupService();

    expect(await service.allowAiDeviceControl, isTrue);
    expect(await service.allowAiDataAccess, isTrue);
    expect(await service.enableAiVoiceResponse, isTrue);
    expect(await service.enableEkaAiEngine, isTrue);
    expect(await service.enableSystemFloatingOrb, isFalse);

    await service.setAllowAiDeviceControl(false);
    expect(await service.allowAiDeviceControl, isFalse);
    await service.setEnableEkaAiEngine(false);
    expect(await service.enableEkaAiEngine, isFalse);
  });

  testWidgets('settings expose and persist Eka AI engine switch', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Your Control',
      packageName: 'com.example.yourcontrol',
      version: '8.4.2',
      buildNumber: '17',
      buildSignature: '',
    );
    final service = SettingsAndBackupService();
    await tester.pumpWidget(
      MaterialApp(home: SettingsScreen(settingsService: service)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Aktifkan Mesin Otak AI (Eka)'), findsOneWidget);
    expect(
      find.text(
        'Menjaga Eka tetap siaga di RAM agar buka chat instan. '
        'Matikan untuk menghemat ~2.5 GB RAM.',
      ),
      findsOneWidget,
    );
    final engineSwitch = find.ancestor(
      of: find.text('Aktifkan Mesin Otak AI (Eka)'),
      matching: find.byType(SwitchListTile),
    );
    await tester.tap(engineSwitch);
    await tester.pumpAndSettle();
    expect(await service.enableEkaAiEngine, isFalse);
  });

  test('Eka chat launch requests preserve optional prompts', () async {
    SharedPreferences.setMockInitialValues({});
    final service = SettingsAndBackupService();

    await service.requestOpenEkaChat(prompt: 'berapa turunan 5x pangkat 5');
    expect(
      await service.consumeOpenEkaChatRequest(),
      'berapa turunan 5x pangkat 5',
    );
    expect(await service.consumeOpenEkaChatRequest(), isNull);

    await service.requestOpenEkaChat();
    expect(await service.consumeOpenEkaChatRequest(), '');

    await service.requestEkaLaunch(
      mode: SettingsAndBackupService.launchModeVoiceWake,
    );
    final launchRequest = await service.consumeEkaLaunchRequest();
    expect(launchRequest?.mode, SettingsAndBackupService.launchModeVoiceWake);
    expect(launchRequest?.prompt, isNull);
  });

  test(
    'Eka action parser hides valid JSON and preserves the acknowledgement',
    () {
      final parsed = EkaActionParser.parse(
        'Sudah kubantu. <action>{"tool":"add_todo","title":"Belajar",'
        '"due_date":"2026-12-04"}</action> Tugasnya siap.',
      );

      expect(parsed.action?['tool'], 'add_todo');
      expect(parsed.visibleText, 'Sudah kubantu.  Tugasnya siap.');
      expect(parsed.error, isNull);
      expect(
        EkaActionParser.visibleTextForStreaming(
          'Sudah kubantu. <action>{"tool":"add_todo"}</action> Tugasnya siap.',
        ),
        'Sudah kubantu. ',
      );
    },
  );

  test('Eka action parser safely rejects incomplete action JSON', () {
    final parsed = EkaActionParser.parse(
      'Aku akan mencatatnya. <action>{"tool":"add_todo"',
    );

    expect(parsed.action, isNull);
    expect(parsed.visibleText, 'Aku akan mencatatnya. ');
    expect(parsed.error, contains('Format'));
    final duplicate = EkaActionParser.parse(
      'Catatan <action>{"tool":"add_todo"}</action> ack <action>{',
    );
    expect(duplicate.action, isNull);
    expect(duplicate.error, isNotNull);
    expect(
      EkaActionParser.visibleTextForStreaming(
        'Jawaban <action>{"tool":"add_todo"',
      ),
      'Jawaban ',
    );
  });

  test('Eka action parser recovers explicit habit commands without a tag', () {
    final parsed = EkaActionParser.parse(
      'Kebiasaan ini membantu menjaga konsistensi.\n\n'
      'Kebiasaan ini membantu menjaga konsistensi.',
      userMessage: 'Absen habit berdoa karena selesai tepat waktu',
    );

    expect(parsed.action, {
      'tool': 'log_habit',
      'habit_name': 'berdoa',
      'reason': 'selesai tepat waktu',
    });
    expect(parsed.visibleText, 'Kebiasaan ini membantu menjaga konsistensi.');
  });

  test(
    'Eka action parser saves explicit to-do list commands without a tag',
    () async {
      SharedPreferences.setMockInitialValues({});
      const userMessage = 'Tambahkan ke to do list besok rapikan portofolio';
      final parsed = EkaActionParser.parse(
        '1. Rapikan portofolio besok.\n2. Siapkan bahan portofolio.',
        userMessage: userMessage,
      );
      final now = DateTime.now();
      final tomorrow = DateFormat(
        'yyyy-MM-dd',
      ).format(DateTime(now.year, now.month, now.day + 1));

      expect(parsed.action?['tool'], 'add_todo');
      expect(parsed.action?['title'], 'rapikan portofolio');
      expect(parsed.action?['due_date'], tomorrow);

      final todoService = _WriteTodoService();
      final router = AiToolRouter(
        settingsService: SettingsAndBackupService(),
        todoService: todoService,
      );
      final routed = await router.route(userMessage);
      expect(routed.directResponse, isNull);
      expect(routed.injectedContext, isNotNull);

      await router.executeWriteAction(parsed.action!, userMessage: userMessage);
      expect(todoService.title, 'rapikan portofolio');
      expect(todoService.dueDate, tomorrow);

      final aliasCases = [
        (
          message: 'Buat to do list 2026-12-10 rapikan portofolio',
          title: 'rapikan portofolio',
          dueDate: '2026-12-10',
        ),
        (
          message: 'Catat todolist bayar tagihan',
          title: 'bayar tagihan',
          dueDate: DateFormat('yyyy-MM-dd').format(now),
        ),
      ];
      for (final testCase in aliasCases) {
        final aliasParsed = EkaActionParser.parse(
          'Sudah saya catat.',
          userMessage: testCase.message,
        );
        expect(aliasParsed.action?['tool'], 'add_todo');
        expect(aliasParsed.action?['title'], testCase.title);
        expect(aliasParsed.action?['due_date'], testCase.dueDate);
      }
    },
  );

  test('Eka persona includes the official creator and app purpose', () {
    expect(
      LocalLlmEngine.systemPersona,
      contains('Raka Faiza Billah melalui RF Digital Studio'),
    );
    expect(LocalLlmEngine.systemPersona, contains('100% kendali pribadi'));
    expect(LocalLlmEngine.systemPersona, contains('YouTube, Instagram'));
    expect(
      LocalLlmEngine.systemPersona,
      contains('Tambahkan to do list besok rapikan portofolio'),
    );
    expect(
      LocalLlmEngine.systemPersona,
      contains('bukan membuat daftar bernomor di chat'),
    );
  });

  test('finance write tool selects primary wallet and supports undo', () async {
    SharedPreferences.setMockInitialValues({});
    final financeService = _WriteFinanceService();
    final router = AiToolRouter(
      settingsService: SettingsAndBackupService(),
      financeService: financeService,
    );

    final receipt = await router.executeWriteAction({
      'tool': 'manage_finance',
      'wallet_name': 'tabungan utama',
      'type': 'in',
      'amount': 5000,
    }, userMessage: 'Tambahkan 5000 rupiah ke tabungan utama');

    expect(financeService.accountId, 1);
    expect(financeService.amount, 5000);
    expect(financeService.reason, 'Catatan via Eka');
    expect(receipt.confirmation, contains('Rp 5.000'));
    expect(receipt.newBalance, 105000);
    await receipt.undo();
    expect(financeService.undoneTransactionId, 123);
  });

  test(
    'finance write receipt reports the refreshed balance after expense',
    () async {
      SharedPreferences.setMockInitialValues({});
      final financeService = _WriteFinanceService()..balance = 110000;
      final router = AiToolRouter(
        settingsService: SettingsAndBackupService(),
        financeService: financeService,
      );

      final receipt = await router.executeWriteAction({
        'tool': 'manage_finance',
        'wallet_name': 'Tabungan Utama',
        'type': 'out',
        'amount': 12000,
        'reason': 'beli makan',
      }, userMessage: 'Kurangi 12000 dari tabungan utama untuk beli makan');

      expect(financeService.balance, 98000);
      expect(receipt.newBalance, 98000);
      expect(receipt.confirmation, isNot(contains('110000')));
    },
  );

  test('habit and todo write tools record data and allow undo', () async {
    SharedPreferences.setMockInitialValues({});
    final habitService = _WriteHabitService();
    final todoService = _WriteTodoService();
    final router = AiToolRouter(
      settingsService: SettingsAndBackupService(),
      habitService: habitService,
      todoService: todoService,
    );

    final habitReceipt = await router.executeWriteAction({
      'tool': 'log_habit',
      'habit_name': 'menabung',
      'reason': 'sisihkan uang jajan',
    }, userMessage: 'Catat habit menabung alasan sisihkan uang jajan');
    expect(habitService.recordedHabitId, 7);
    expect(habitService.recordedReason, 'sisihkan uang jajan');
    await habitReceipt.undo();
    expect(habitService.undoneEffortNumber, 3);

    final todoReceipt = await router.executeWriteAction({
      'tool': 'add_todo',
      'title': 'Kerjakan tugas matematika',
      'due_date': 'besok',
    }, userMessage: 'Ingatkan besok kerjakan tugas matematika');
    expect(todoService.title, 'Kerjakan tugas matematika');
    final now = DateTime.now();
    expect(
      todoService.dueDate,
      DateFormat(
        'yyyy-MM-dd',
      ).format(DateTime(now.year, now.month, now.day + 1)),
    );
    await todoReceipt.undo();
    expect(todoService.deletedTodoId, 55);
  });

  test('habit fallback action executes through the write router', () async {
    SharedPreferences.setMockInitialValues({});
    final habitService = _WriteHabitService();
    final router = AiToolRouter(
      settingsService: SettingsAndBackupService(),
      habitService: habitService,
    );
    final parsed = EkaActionParser.parse(
      'Berhasil, pertahankan kebiasaan baikmu.',
      userMessage: 'Absen habit menabung karena sisihkan uang jajan',
    );

    await router.executeWriteAction(
      parsed.action!,
      userMessage: 'Absen habit menabung karena sisihkan uang jajan',
    );

    expect(habitService.recordedHabitId, 7);
    expect(habitService.recordedReason, 'sisihkan uang jajan');
  });

  test(
    'read-only user request cannot trigger a generated write action',
    () async {
      SharedPreferences.setMockInitialValues({});
      final financeService = _WriteFinanceService();
      final router = AiToolRouter(
        settingsService: SettingsAndBackupService(),
        financeService: financeService,
      );

      await expectLater(
        router.executeWriteAction({
          'tool': 'manage_finance',
          'wallet_name': 'Tabungan Utama',
          'type': 'in',
          'amount': 5000,
        }, userMessage: 'Sebaiknya tambahkan uang ke tabungan utama?'),
        throwsStateError,
      );
      expect(financeService.amount, isNull);
    },
  );

  test(
    'finance write tool rejects fractional amounts and disabled access',
    () async {
      SharedPreferences.setMockInitialValues({});
      final settingsService = SettingsAndBackupService();
      final financeService = _WriteFinanceService();
      final router = AiToolRouter(
        settingsService: settingsService,
        financeService: financeService,
      );
      const userMessage = 'Tambahkan uang ke tabungan utama';

      await expectLater(
        router.executeWriteAction({
          'tool': 'manage_finance',
          'wallet_name': 'Tabungan Utama',
          'type': 'in',
          'amount': 5000.5,
        }, userMessage: userMessage),
        throwsFormatException,
      );
      expect(financeService.amount, isNull);

      await settingsService.setAllowAiDataAccess(false);
      await expectLater(
        router.executeWriteAction({
          'tool': 'manage_finance',
          'wallet_name': 'Tabungan Utama',
          'type': 'in',
          'amount': 5000,
        }, userMessage: userMessage),
        throwsStateError,
      );
      expect(financeService.amount, isNull);
    },
  );

  test(
    'Eka router refuses isolated notes and respects disabled access flags',
    () async {
      SharedPreferences.setMockInitialValues({});
      final service = SettingsAndBackupService();
      final router = AiToolRouter(settingsService: service);

      final secretNoteResult = await router.route('Buka catatan rahasia');
      expect(secretNoteResult.directResponse, AiToolRouter.secretNotesReply);

      await service.setAllowAiDataAccess(false);
      final dataResult = await router.route('Cek saldo tabunganku');
      expect(dataResult.injectedContext, isNull);
      expect(dataResult.directResponse, contains('dinonaktifkan'));

      await service.setAllowAiDeviceControl(false);
      final deviceResult = await router.route('Buka YouTube');
      expect(deviceResult.directResponse, contains('dinonaktifkan'));
    },
  );

  testWidgets('settings screen displays all four settings sections', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Your Control',
      packageName: 'com.example.yourcontrol',
      version: '5.4.3',
      buildNumber: '42',
      buildSignature: '',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(settingsService: SettingsAndBackupService()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pengaturan & Kontrol'), findsOneWidget);
    expect(find.text('Kendali AI Lokal ("Eka")'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Otak Model AI ("Eka")'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Otak Model AI ("Eka")'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Cadangan & Pemulihan Data'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Cadangan & Pemulihan Data'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Tentang Aplikasi'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Tentang Aplikasi'), findsOneWidget);
    expect(find.text('Your Control v5.4.3'), findsOneWidget);
    expect(find.text('Raka Faiza Billah | RF Digital Studio'), findsOneWidget);
    expect(
      find.textContaining('studio kreatif digital milik Raka Faiza Billah'),
      findsOneWidget,
    );
    expect(find.textContaining('100% kontrol pribadi'), findsOneWidget);
  });
}

class _WriteTodoService extends TodoService {
  String? title;
  String? dueDate;
  int? deletedTodoId;

  @override
  Future<List<TodoModel>> getActiveTodos({String? query}) async => [];

  @override
  Future<List<TodoModel>> getCompletedTodos({String? query}) async => [];

  @override
  Future<int> addTodo(String title, String dueDate) async {
    this.title = title;
    this.dueDate = dueDate;
    return 55;
  }

  @override
  Future<int> deleteTodo(int id) async {
    deletedTodoId = id;
    return 1;
  }
}

class _WriteFinanceService extends FinanceService {
  int? accountId;
  int? amount;
  String? reason;
  int? undoneTransactionId;
  int balance = 100000;

  @override
  Future<List<SavingsAccountModel>> getAllAccounts() async => [
    SavingsAccountModel(
      id: 1,
      name: 'Tabungan Utama',
      balance: balance,
      createdAt: DateTime.utc(2026, 12, 1),
    ),
    SavingsAccountModel(
      id: 2,
      name: 'Dana Liburan',
      balance: 200000,
      createdAt: DateTime.utc(2026, 12, 2),
    ),
  ];

  @override
  Future<int> addIncome(int accountId, int amount, String reason) async {
    this.accountId = accountId;
    this.amount = amount;
    this.reason = reason;
    balance += amount;
    return 123;
  }

  @override
  Future<int> addExpense(int accountId, int amount, String reason) async {
    this.accountId = accountId;
    this.amount = amount;
    this.reason = reason;
    balance -= amount;
    return 124;
  }

  @override
  Future<void> undoTransaction(int accountId, int transactionId) async {
    undoneTransactionId = transactionId;
  }
}

class _WriteHabitService extends HabitService {
  int? recordedHabitId;
  String? recordedReason;
  int? undoneEffortNumber;

  final List<HabitModel> _habits = [
    HabitModel(
      id: 7,
      name: 'Menabung',
      type: HabitModel.goodType,
      effortCount: 2,
      createdAt: DateTime.utc(2026, 12, 1),
    ),
  ];

  @override
  Future<List<HabitModel>> getHabitsByType(String type) async =>
      _habits.where((habit) => habit.type == type).toList(growable: false);

  @override
  Future<int> recordEffort(int habitId, String reason) async {
    recordedHabitId = habitId;
    recordedReason = reason;
    return 3;
  }

  @override
  Future<void> undoEffort(int habitId, int effortNumber) async {
    undoneEffortNumber = effortNumber;
  }
}

class _FakeTodoService extends TodoService {
  @override
  Future<List<TodoModel>> getActiveTodos({String? query}) async => [];

  @override
  Future<List<TodoModel>> getCompletedTodos({String? query}) async => [];
}

class _FakeFinanceService extends FinanceService {
  final _createdAt = DateTime.utc(2026, 11, 28, 10);

  @override
  Future<List<SavingsAccountModel>> getAllAccounts() async => [
    SavingsAccountModel(
      id: 1,
      name: 'Dana darurat',
      balance: 50000,
      createdAt: _createdAt,
    ),
  ];

  @override
  Future<int> getTotalAllBalances() async => 50000;

  @override
  Future<List<TransactionModel>> getTransactionsByAccount(
    int accountId,
  ) async => [
    TransactionModel(
      id: 1,
      accountId: accountId,
      type: TransactionModel.incomeType,
      amount: 50000,
      reason: 'Setoran awal',
      createdAt: _createdAt,
    ),
  ];
}

class _ManyTransactionsFinanceService extends _FakeFinanceService {
  @override
  Future<List<TransactionModel>> getTransactionsByAccount(
    int accountId,
  ) async => List.generate(
    7,
    (index) => TransactionModel(
      id: index + 1,
      accountId: accountId,
      type: TransactionModel.incomeType,
      amount: 1000,
      reason: 'Transaksi ${index + 1}',
      createdAt: DateTime.utc(
        2026,
        11,
        28,
        10,
      ).subtract(Duration(minutes: index)),
    ),
  );
}

class _CachedFinanceService extends FinanceService {
  final _createdAt = DateTime.utc(2026, 11, 28, 10);
  final Map<int, int> transactionLoads = {};

  @override
  Future<List<SavingsAccountModel>> getAllAccounts() async => [
    SavingsAccountModel(
      id: 1,
      name: 'Tabungan 1',
      balance: 50000,
      createdAt: _createdAt,
    ),
    SavingsAccountModel(
      id: 2,
      name: 'Tabungan 2',
      balance: 25000,
      createdAt: _createdAt,
    ),
  ];

  @override
  Future<int> getTotalAllBalances() async => 75000;

  @override
  Future<List<TransactionModel>> getTransactionsByAccount(int accountId) async {
    transactionLoads.update(accountId, (count) => count + 1, ifAbsent: () => 1);
    return [
      TransactionModel(
        id: accountId,
        accountId: accountId,
        type: TransactionModel.incomeType,
        amount: 10000,
        reason: 'Riwayat Tabungan $accountId',
        createdAt: _createdAt,
      ),
    ];
  }
}

class _FakeHabitService extends HabitService {
  final _createdAt = DateTime.utc(2026, 11, 28, 10);

  @override
  Future<List<HabitModel>> getHabitsByType(String type) async => [
    HabitModel(
      id: type == HabitModel.goodType ? 1 : 2,
      name: type == HabitModel.goodType ? 'Menabung' : 'Berhenti menunda',
      type: type,
      effortCount: 2,
      createdAt: _createdAt,
    ),
  ];

  @override
  Future<List<HabitLogModel>> getHabitLogs(int habitId) async => [
    HabitLogModel(
      id: 1,
      habitId: habitId,
      effortNumber: 1,
      reason: 'Menabung 5000 rupiah',
      createdAt: _createdAt,
    ),
  ];
}

class _FakeNoteService extends NoteService {
  DateTime _updatedAt = DateTime.utc(2026, 11, 28, 12);
  String _title = 'Rencana pribadi';
  String content = 'Isi pribadi';
  String _iv = 'iv';
  bool deleted = false;

  SecretNoteModel get note => SecretNoteModel(
    id: 1,
    title: _title,
    encryptedContent: 'ciphertext',
    salt: 'salt',
    iv: _iv,
    updatedAt: _updatedAt,
  );

  @override
  Future<List<SecretNoteModel>> getAllNotes({String? query}) async {
    if (deleted) return [];
    final currentNote = note;
    if (query != null &&
        query.isNotEmpty &&
        !currentNote.title.toLowerCase().contains(query.toLowerCase())) {
      return [];
    }
    return [currentNote];
  }

  @override
  String? unlockNote(SecretNoteModel note, String pinOrPassword) {
    return pinOrPassword == '1234' ? content : null;
  }

  @override
  Future<SecretNoteModel> updateNoteContent(
    SecretNoteModel note,
    String newTitle,
    String newPlainContent,
    String pinOrPassword,
  ) async {
    _title = newTitle.trim();
    content = newPlainContent;
    _updatedAt = DateTime.now().toUtc();
    _iv = 'updated-iv';
    return this.note;
  }

  @override
  Future<void> deleteNote(int id) async {
    deleted = true;
  }
}
