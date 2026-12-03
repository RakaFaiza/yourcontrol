import '../../../core/database/database_helper.dart';
import '../models/habit_model.dart';

class HabitService {
  HabitService({DatabaseHelper? databaseHelper})
    : _databaseHelper = databaseHelper ?? DatabaseHelper.instance;

  final DatabaseHelper _databaseHelper;

  Future<int> createHabit(String name, String type) async {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Nama habit wajib diisi.');
    }
    if (type != HabitModel.goodType && type != HabitModel.badType) {
      throw ArgumentError.value(type, 'type', 'Jenis habit tidak valid.');
    }

    final db = await _databaseHelper.database;
    return db.transaction((txn) {
      return txn.insert(
        'habits',
        HabitModel(
          name: normalizedName,
          type: type,
          createdAt: DateTime.now().toUtc(),
        ).toMap(),
      );
    });
  }

  Future<void> deleteHabit(int habitId) async {
    final db = await _databaseHelper.database;
    await db.transaction((txn) async {
      final deletedRows = await txn.delete(
        'habits',
        where: 'id = ?',
        whereArgs: [habitId],
      );
      if (deletedRows == 0) {
        throw StateError('Habit tidak ditemukan.');
      }
    });
  }

  Future<List<HabitModel>> getHabitsByType(String type) async {
    if (type != HabitModel.goodType && type != HabitModel.badType) {
      throw ArgumentError.value(type, 'type', 'Jenis habit tidak valid.');
    }

    final rows = await (await _databaseHelper.database).query(
      'habits',
      where: 'type = ?',
      whereArgs: [type],
      orderBy: 'effort_count DESC, created_at DESC, id DESC',
    );
    return rows.map(HabitModel.fromMap).toList(growable: false);
  }

  Future<int> recordEffort(int habitId, String reason) async {
    final normalizedReason = reason.trim();
    if (normalizedReason.isEmpty) {
      throw ArgumentError.value(reason, 'reason', 'Alasan wajib diisi.');
    }

    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        'habits',
        columns: ['effort_count'],
        where: 'id = ?',
        whereArgs: [habitId],
      );
      if (rows.isEmpty) {
        throw StateError('Habit tidak ditemukan.');
      }

      final effortNumber = (rows.first['effort_count'] as int) + 1;
      final createdAt = DateTime.now().toUtc();
      await txn.update(
        'habits',
        {'effort_count': effortNumber},
        where: 'id = ?',
        whereArgs: [habitId],
      );
      await txn.insert(
        'habit_logs',
        HabitLogModel(
          habitId: habitId,
          effortNumber: effortNumber,
          reason: normalizedReason,
          createdAt: createdAt,
        ).toMap(),
      );
      return effortNumber;
    });
  }

  Future<void> undoEffort(int habitId, int effortNumber) async {
    final db = await _databaseHelper.database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'habits',
        columns: ['effort_count'],
        where: 'id = ?',
        whereArgs: [habitId],
      );
      if (rows.isEmpty) {
        throw StateError('Habit tidak ditemukan.');
      }

      final currentCount = rows.first['effort_count'] as int;
      if (effortNumber != currentCount) {
        throw StateError(
          'Upaya ini bukan catatan terbaru, jadi tidak dapat dibatalkan.',
        );
      }

      final deletedRows = await txn.delete(
        'habit_logs',
        where: 'habit_id = ? AND effort_number = ?',
        whereArgs: [habitId, effortNumber],
      );
      if (deletedRows == 0) {
        throw StateError('Riwayat upaya tidak ditemukan atau sudah dihapus.');
      }
      await txn.update(
        'habits',
        {'effort_count': currentCount - 1},
        where: 'id = ?',
        whereArgs: [habitId],
      );
    });
  }

  Future<List<HabitLogModel>> getHabitLogs(int habitId) async {
    final rows = await (await _databaseHelper.database).query(
      'habit_logs',
      where: 'habit_id = ?',
      whereArgs: [habitId],
      orderBy: 'effort_number DESC, created_at DESC, id DESC',
    );
    return rows.map(HabitLogModel.fromMap).toList(growable: false);
  }
}
