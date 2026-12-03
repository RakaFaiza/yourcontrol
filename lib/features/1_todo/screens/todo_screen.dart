import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_data_refresh_notifier.dart';
import '../models/todo_model.dart';
import '../services/todo_service.dart';

class TodoScreen extends StatefulWidget {
  const TodoScreen({this.todoService, super.key});

  final TodoService? todoService;

  @override
  State<TodoScreen> createState() => _TodoScreenState();
}

class _TodoScreenState extends State<TodoScreen> {
  late final TodoService _todoService;
  final TextEditingController _searchController = TextEditingController();

  late Future<List<TodoModel>> _activeTodos;
  late Future<List<TodoModel>> _completedTodos;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _todoService = widget.todoService ?? TodoService();
    _updateTodoFutures();
    AppDataRefreshNotifier.instance.addListener(_handleDataChanged);
  }

  void _handleDataChanged() {
    if (!mounted) return;
    setState(_updateTodoFutures);
  }

  @override
  void dispose() {
    AppDataRefreshNotifier.instance.removeListener(_handleDataChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _updateTodoFutures() {
    _activeTodos = _todoService.getActiveTodos(query: _query);
    _completedTodos = _todoService.getCompletedTodos(query: _query);
  }

  void _onSearchChanged(String query) {
    setState(() {
      _query = query;
      _updateTodoFutures();
    });
  }

  Future<void> _refreshTodos() async {
    setState(_updateTodoFutures);
    await Future.wait([_activeTodos, _completedTodos]);
  }

  Future<void> _addTodo() async {
    final todo = await showModalBottomSheet<TodoModel>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => const _AddTodoSheet(),
    );
    if (todo == null || !mounted) return;

    try {
      await _todoService.addTodo(todo.title, todo.dueDate);
      if (!mounted) return;
      await _refreshTodos();
    } catch (error) {
      if (!mounted) return;
      _showError('Tugas gagal disimpan: $error');
    }
  }

  Future<void> _toggleTodo(TodoModel todo, bool isCompleted) async {
    final id = todo.id;
    if (id == null) {
      _showError('Tugas tidak memiliki ID yang valid.');
      return;
    }

    try {
      await _todoService.toggleTodoStatus(id, isCompleted);
      if (mounted) await _refreshTodos();
    } catch (error) {
      if (mounted) _showError('Status tugas gagal diperbarui: $error');
    }
  }

  Future<void> _deleteTodo(TodoModel todo) async {
    final id = todo.id;
    if (id == null) {
      _showError('Tugas tidak memiliki ID yang valid.');
      return;
    }

    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus tugas?'),
        content: Text('Tugas "${todo.title}" akan dihapus permanen.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (shouldDelete != true) return;

    try {
      await _todoService.deleteTodo(id);
      if (mounted) await _refreshTodos();
    } catch (error) {
      if (mounted) _showError('Tugas gagal dihapus: $error');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'To-Do List',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          bottom: const TabBar(
            labelColor: AppColors.electricBlue,
            unselectedLabelColor: AppColors.textSecondary,
            indicatorColor: AppColors.electricBlue,
            indicatorWeight: 3,
            tabs: [
              Tab(text: 'Tugas Aktif'),
              Tab(text: 'Histori Selesai'),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Cari tugas...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Hapus pencarian',
                            onPressed: () {
                              _searchController.clear();
                              _onSearchChanged('');
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                    filled: true,
                    fillColor: AppColors.softWhite,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: AppColors.electricBlue,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _buildTodoList(_activeTodos, isCompleted: false),
                    _buildTodoList(_completedTodos, isCompleted: true),
                  ],
                ),
              ),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton(
          tooltip: 'Tambah tugas',
          onPressed: _addTodo,
          shape: const CircleBorder(),
          backgroundColor: AppColors.electricBlue,
          foregroundColor: Colors.white,
          child: Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              gradient: AppColors.primaryGradient,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.add_rounded, size: 30),
          ),
        ),
      ),
    );
  }

  Widget _buildTodoList(
    Future<List<TodoModel>> future, {
    required bool isCompleted,
  }) {
    return FutureBuilder<List<TodoModel>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.electricBlue),
          );
        }
        if (snapshot.hasError) {
          return _TodoMessage(
            icon: Icons.error_outline_rounded,
            message: 'Daftar tugas gagal dimuat.',
            detail: '${snapshot.error}',
            onRetry: _refreshTodos,
          );
        }

        final todos = snapshot.data ?? const <TodoModel>[];
        if (todos.isEmpty) {
          return _TodoMessage(
            icon: isCompleted
                ? Icons.check_circle_outline_rounded
                : Icons.inbox_outlined,
            message: isCompleted
                ? 'Belum ada tugas yang selesai'
                : _query.isEmpty
                ? 'Belum ada tugas aktif'
                : 'Tugas tidak ditemukan',
            detail: isCompleted || _query.isNotEmpty
                ? null
                : 'Tekan tombol + untuk menambahkan tugas.',
          );
        }

        return RefreshIndicator(
          color: AppColors.electricBlue,
          onRefresh: _refreshTodos,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
            itemCount: todos.length,
            separatorBuilder: (context, index) => const SizedBox(height: 10),
            itemBuilder: (context, index) => _TodoCard(
              todo: todos[index],
              onChanged: (value) => _toggleTodo(todos[index], value),
              onDelete: () => _deleteTodo(todos[index]),
            ),
          ),
        );
      },
    );
  }
}

class _TodoCard extends StatelessWidget {
  const _TodoCard({
    required this.todo,
    required this.onChanged,
    required this.onDelete,
  });

  final TodoModel todo;
  final ValueChanged<bool> onChanged;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final dateText = todo.isCompleted && todo.completedAt != null
        ? 'Selesai ${DateFormat('d MMM yyyy, HH:mm').format(todo.completedAt!.toLocal())}'
        : 'Jatuh tempo ${DateFormat('d MMM yyyy').format(DateTime.parse(todo.dueDate))}';

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.electricBlue.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(
          children: [
            Checkbox(
              value: todo.isCompleted,
              shape: const CircleBorder(),
              activeColor: AppColors.electricBlue,
              side: const BorderSide(color: AppColors.skyBlue, width: 1.5),
              onChanged: (value) => onChanged(value ?? false),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    todo.title,
                    style: TextStyle(
                      color: todo.isCompleted
                          ? AppColors.textSecondary
                          : AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      decoration: todo.isCompleted
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                      decorationColor: AppColors.textSecondary.withValues(
                        alpha: 0.55,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        todo.isCompleted
                            ? Icons.check_circle_outline_rounded
                            : Icons.calendar_today_rounded,
                        size: 14,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          dateText,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Hapus tugas',
              visualDensity: VisualDensity.compact,
              onPressed: onDelete,
              icon: const Icon(
                Icons.delete_outline_rounded,
                size: 20,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TodoMessage extends StatelessWidget {
  const _TodoMessage({
    required this.icon,
    required this.message,
    this.detail,
    this.onRetry,
  });

  final IconData icon;
  final String message;
  final String? detail;
  final Future<void> Function()? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: AppColors.skyBlue),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 7),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
            if (onRetry != null) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Coba lagi'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AddTodoSheet extends StatefulWidget {
  const _AddTodoSheet();

  @override
  State<_AddTodoSheet> createState() => _AddTodoSheetState();
}

class _AddTodoSheetState extends State<_AddTodoSheet> {
  final TextEditingController _titleController = TextEditingController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  DateTime _dueDate = DateUtils.dateOnly(DateTime.now());

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
            brightness: Brightness.light,
            primary: AppColors.electricBlue,
            surface: AppColors.background,
            onSurface: AppColors.textPrimary,
          ),
        ),
        child: child!,
      ),
    );
    if (selectedDate != null) {
      setState(() => _dueDate = DateUtils.dateOnly(selectedDate));
    }
  }

  void _saveTodo() {
    if (!_formKey.currentState!.validate()) return;

    Navigator.of(context).pop(
      TodoModel(
        title: _titleController.text.trim(),
        dueDate: DateFormat('yyyy-MM-dd').format(_dueDate),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, bottomInset + 20),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Tambah tugas',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _titleController,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Nama tugas',
                hintText: 'Contoh: Baca buku 20 menit',
                filled: true,
                fillColor: AppColors.softWhite,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.electricBlue),
                ),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Nama tugas wajib diisi.'
                  : null,
              onFieldSubmitted: (_) => _saveTodo(),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _selectDate,
              icon: const Icon(Icons.calendar_today_rounded),
              label: Text(DateFormat('EEEE, d MMMM yyyy').format(_dueDate)),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                alignment: Alignment.centerLeft,
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saveTodo,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  backgroundColor: AppColors.electricBlue,
                ),
                child: const Text('Simpan tugas'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
