import '../../../core/database/database_helper.dart';
import '../models/finance_model.dart';

class FinanceService {
  FinanceService({DatabaseHelper? databaseHelper})
    : _databaseHelper = databaseHelper ?? DatabaseHelper.instance;

  final DatabaseHelper _databaseHelper;

  Future<int> createAccount(
    String name, {
    int initialBalance = 0,
    String? initialReason,
  }) async {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Nama tabungan wajib diisi.');
    }
    if (initialBalance < 0) {
      throw ArgumentError.value(
        initialBalance,
        'initialBalance',
        'Saldo awal tidak boleh negatif.',
      );
    }
    final normalizedReason = initialReason?.trim();
    if (initialBalance > 0 &&
        (normalizedReason == null || normalizedReason.isEmpty)) {
      throw ArgumentError.value(
        initialReason,
        'initialReason',
        'Alasan saldo awal wajib diisi.',
      );
    }

    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final createdAt = DateTime.now().toUtc();
      final accountId = await txn.insert(
        'savings_accounts',
        SavingsAccountModel(
          name: normalizedName,
          balance: initialBalance,
          createdAt: createdAt,
        ).toMap(),
      );

      if (initialBalance > 0) {
        await txn.insert(
          'transactions',
          TransactionModel(
            accountId: accountId,
            type: TransactionModel.incomeType,
            amount: initialBalance,
            reason: normalizedReason!,
            createdAt: createdAt,
          ).toMap(),
        );
      }
      return accountId;
    });
  }

  Future<void> deleteAccount(int accountId) async {
    final db = await _databaseHelper.database;
    await db.transaction((txn) async {
      final deletedRows = await txn.delete(
        'savings_accounts',
        where: 'id = ?',
        whereArgs: [accountId],
      );
      if (deletedRows == 0) {
        throw StateError('Tabungan tidak ditemukan.');
      }
    });
  }

  Future<List<SavingsAccountModel>> getAllAccounts() async {
    final rows = await (await _databaseHelper.database).query(
      'savings_accounts',
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(SavingsAccountModel.fromMap).toList(growable: false);
  }

  Future<int> getTotalAllBalances() async {
    final result = await (await _databaseHelper.database).rawQuery(
      'SELECT COALESCE(SUM(balance), 0) AS total FROM savings_accounts',
    );
    return (result.first['total'] as int?) ?? 0;
  }

  Future<int> addIncome(int accountId, int amount, String reason) {
    return _recordTransaction(
      accountId: accountId,
      amount: amount,
      reason: reason,
      type: TransactionModel.incomeType,
    );
  }

  Future<int> addExpense(int accountId, int amount, String reason) {
    return _recordTransaction(
      accountId: accountId,
      amount: amount,
      reason: reason,
      type: TransactionModel.expenseType,
    );
  }

  Future<int> _recordTransaction({
    required int accountId,
    required int amount,
    required String reason,
    required String type,
  }) async {
    if (amount <= 0) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Nominal harus lebih dari 0.',
      );
    }
    final normalizedReason = reason.trim();
    if (normalizedReason.isEmpty) {
      throw ArgumentError.value(reason, 'reason', 'Alasan wajib diisi.');
    }
    if (type != TransactionModel.incomeType &&
        type != TransactionModel.expenseType) {
      throw ArgumentError.value(type, 'type', 'Jenis transaksi tidak valid.');
    }

    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        'savings_accounts',
        columns: ['balance'],
        where: 'id = ?',
        whereArgs: [accountId],
      );
      if (rows.isEmpty) {
        throw StateError('Tabungan tidak ditemukan.');
      }

      final currentBalance = rows.first['balance'] as int;
      if (type == TransactionModel.expenseType && amount > currentBalance) {
        throw StateError('Pengeluaran melebihi saldo tabungan.');
      }

      final newBalance = type == TransactionModel.incomeType
          ? currentBalance + amount
          : currentBalance - amount;
      await txn.update(
        'savings_accounts',
        {'balance': newBalance},
        where: 'id = ?',
        whereArgs: [accountId],
      );
      return txn.insert(
        'transactions',
        TransactionModel(
          accountId: accountId,
          type: type,
          amount: amount,
          reason: normalizedReason,
          createdAt: DateTime.now().toUtc(),
        ).toMap(),
      );
    });
  }

  Future<void> undoTransaction(int accountId, int transactionId) async {
    final db = await _databaseHelper.database;
    await db.transaction((txn) async {
      final transactions = await txn.query(
        'transactions',
        where: 'id = ? AND account_id = ?',
        whereArgs: [transactionId, accountId],
      );
      if (transactions.isEmpty) {
        throw StateError('Transaksi tidak ditemukan atau sudah dibatalkan.');
      }

      final transaction = TransactionModel.fromMap(transactions.first);
      final accounts = await txn.query(
        'savings_accounts',
        columns: ['balance'],
        where: 'id = ?',
        whereArgs: [accountId],
      );
      if (accounts.isEmpty) {
        throw StateError('Tabungan transaksi tidak ditemukan.');
      }

      final currentBalance = accounts.first['balance'] as int;
      final newBalance = transaction.isIncome
          ? currentBalance - transaction.amount
          : currentBalance + transaction.amount;
      if (newBalance < 0) {
        throw StateError(
          'Transaksi tidak dapat dibatalkan karena saldonya sudah digunakan.',
        );
      }

      await txn.update(
        'savings_accounts',
        {'balance': newBalance},
        where: 'id = ?',
        whereArgs: [accountId],
      );
      final deletedRows = await txn.delete(
        'transactions',
        where: 'id = ? AND account_id = ?',
        whereArgs: [transactionId, accountId],
      );
      if (deletedRows == 0) {
        throw StateError('Transaksi tidak ditemukan atau sudah dibatalkan.');
      }
    });
  }

  Future<List<TransactionModel>> getTransactionsByAccount(int accountId) async {
    final rows = await (await _databaseHelper.database).query(
      'transactions',
      where: 'account_id = ?',
      whereArgs: [accountId],
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(TransactionModel.fromMap).toList(growable: false);
  }
}
