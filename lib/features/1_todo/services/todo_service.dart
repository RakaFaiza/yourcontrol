import 'package:intl/intl.dart';

import '../../../core/database/database_helper.dart';
import '../models/todo_model.dart';

class TodoService {
  TodoService({DatabaseHelper? databaseHelper})
    : _databaseHelper = databaseHelper ?? DatabaseHelper.instance;

  final DatabaseHelper _databaseHelper;

  Future<int> addTodo(String title, String dueDate) async {
    final normalizedTitle = title.trim();
    if (normalizedTitle.isEmpty) {
      throw ArgumentError.value(
        title,
        'title',
        'Judul tugas tidak boleh kosong.',
      );
    }

    final parsedDueDate = DateTime.tryParse(dueDate);
    if (parsedDueDate == null) {
      throw FormatException('Tanggal tugas tidak valid.', dueDate);
    }

    final normalizedDueDate = DateFormat('yyyy-MM-dd').format(parsedDueDate);
    return (await _databaseHelper.database).insert(
      'todos',
      TodoModel(title: normalizedTitle, dueDate: normalizedDueDate).toMap(),
    );
  }

  Future<List<TodoModel>> getActiveTodos({String? query}) {
    return _getTodos(
      isCompleted: false,
      query: query,
      orderBy: 'due_date ASC, id ASC',
    );
  }

  Future<List<TodoModel>> getCompletedTodos({String? query}) {
    return _getTodos(
      isCompleted: true,
      query: query,
      orderBy: 'completed_at DESC, id DESC',
    );
  }

  Future<List<TodoModel>> _getTodos({
    required bool isCompleted,
    required String orderBy,
    String? query,
  }) async {
    final normalizedQuery = query?.trim();
    final rows = await (await _databaseHelper.database).query(
      'todos',
      where: normalizedQuery == null || normalizedQuery.isEmpty
          ? 'is_completed = ?'
          : 'is_completed = ? AND title LIKE ?',
      whereArgs: normalizedQuery == null || normalizedQuery.isEmpty
          ? [isCompleted ? 1 : 0]
          : [isCompleted ? 1 : 0, '%$normalizedQuery%'],
      orderBy: orderBy,
    );
    return rows.map(TodoModel.fromMap).toList(growable: false);
  }

  Future<int> toggleTodoStatus(int id, bool isCompleted) async {
    return (await _databaseHelper.database).update(
      'todos',
      {
        'is_completed': isCompleted ? 1 : 0,
        'completed_at': isCompleted
            ? DateTime.now().toUtc().toIso8601String()
            : null,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteTodo(int id) async {
    return (await _databaseHelper.database).delete(
      'todos',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> getTodayActiveCount() async {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final result = await (await _databaseHelper.database).rawQuery(
      'SELECT COUNT(*) AS count FROM todos '
      'WHERE is_completed = 0 AND due_date = ?',
      [today],
    );
    return (result.first['count'] as int?) ?? 0;
  }

  Future<int> getTotalActiveTodosCount() async {
    final result = await (await _databaseHelper.database).rawQuery(
      'SELECT COUNT(*) AS count FROM todos WHERE is_completed = 0',
    );
    return (result.first['count'] as int?) ?? 0;
  }
}
