import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_data_refresh_notifier.dart';
import '../models/habit_model.dart';
import '../services/habit_service.dart';

class HabitScreen extends StatefulWidget {
  const HabitScreen({this.habitService, super.key});

  final HabitService? habitService;

  @override
  State<HabitScreen> createState() => _HabitScreenState();
}

class _HabitScreenState extends State<HabitScreen> {
  late final HabitService _habitService;
  late Future<List<HabitModel>> _goodHabits;
  late Future<List<HabitModel>> _badHabits;
  int _selectedTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _habitService = widget.habitService ?? HabitService();
    _loadHabits();
    AppDataRefreshNotifier.instance.addListener(_handleDataChanged);
  }

  void _handleDataChanged() {
    if (!mounted) return;
    setState(_loadHabits);
  }

  @override
  void dispose() {
    AppDataRefreshNotifier.instance.removeListener(_handleDataChanged);
    super.dispose();
  }

  void _loadHabits() {
    _goodHabits = _habitService.getHabitsByType(HabitModel.goodType);
    _badHabits = _habitService.getHabitsByType(HabitModel.badType);
  }

  Future<void> _refreshHabits() async {
    setState(_loadHabits);
    await Future.wait([_goodHabits, _badHabits]);
  }

  Future<void> _createHabit() async {
    final input = await showModalBottomSheet<_NewHabitInput>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => const _CreateHabitSheet(),
    );
    if (input == null || !mounted) return;

    try {
      await _habitService.createHabit(input.name, input.type);
      if (mounted) await _refreshHabits();
    } catch (error) {
      if (mounted) _showMessage('Habit gagal dibuat: $error');
    }
  }

  Future<void> _recordEffort(HabitModel habit) async {
    final habitId = habit.id;
    if (habitId == null) {
      _showMessage('Habit tidak memiliki ID yang valid.');
      return;
    }

    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => _RecordEffortSheet(isGood: habit.isGood),
    );
    if (reason == null || !mounted) return;

    try {
      await _habitService.recordEffort(habitId, reason);
      if (mounted) await _refreshHabits();
    } catch (error) {
      if (mounted) _showMessage('Upaya gagal dicatat: $error');
    }
  }

  Future<void> _showHistory(HabitModel habit) async {
    final habitId = habit.id;
    if (habitId == null) {
      _showMessage('Habit tidak memiliki ID yang valid.');
      return;
    }

    try {
      final logs = await _habitService.getHabitLogs(habitId);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: AppColors.background,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (context) => _HabitHistorySheet(habit: habit, logs: logs),
      );
    } catch (error) {
      if (mounted) _showMessage('Riwayat habit gagal dimuat: $error');
    }
  }

  Future<void> _deleteHabit(HabitModel habit) async {
    final habitId = habit.id;
    if (habitId == null) {
      _showMessage('Habit tidak memiliki ID yang valid.');
      return;
    }

    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus habit?'),
        content: Text(
          'Habit "${habit.name}" beserta seluruh riwayat upayanya akan dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (shouldDelete != true) return;

    try {
      await _habitService.deleteHabit(habitId);
      if (mounted) await _refreshHabits();
    } catch (error) {
      if (mounted) _showMessage('Habit gagal dihapus: $error');
    }
  }

  void _showMessage(String message) {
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
            'Habit Tracker',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          bottom: TabBar(
            labelColor: AppColors.textPrimary,
            unselectedLabelColor: AppColors.textSecondary,
            indicatorWeight: 3,
            indicatorColor: _selectedTabIndex == 0
                ? const Color(0xFF16A34A)
                : const Color(0xFFDC2626),
            onTap: (index) => setState(() => _selectedTabIndex = index),
            tabs: [
              Tab(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.trending_up_rounded, color: Color(0xFF16A34A)),
                    SizedBox(width: 8),
                    Text('Habit Baik'),
                  ],
                ),
              ),
              Tab(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.trending_down_rounded, color: Color(0xFFDC2626)),
                    SizedBox(width: 8),
                    Text('Habit Buruk'),
                  ],
                ),
              ),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: TabBarView(
            children: [
              _buildHabitList(_goodHabits, isGood: true),
              _buildHabitList(_badHabits, isGood: false),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton(
          tooltip: 'Tambah habit',
          onPressed: _createHabit,
          shape: const CircleBorder(),
          backgroundColor: AppColors.electricBlue,
          foregroundColor: Colors.white,
          child: Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              gradient: AppColors.primaryGradient,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.add_rounded, size: 30),
          ),
        ),
      ),
    );
  }

  Widget _buildHabitList(
    Future<List<HabitModel>> future, {
    required bool isGood,
  }) {
    return FutureBuilder<List<HabitModel>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.electricBlue),
          );
        }
        if (snapshot.hasError) {
          return _HabitMessage(
            icon: Icons.error_outline_rounded,
            title: 'Habit gagal dimuat',
            detail: '${snapshot.error}',
            onRetry: _refreshHabits,
          );
        }

        final habits = snapshot.data ?? const <HabitModel>[];
        if (habits.isEmpty) {
          return _HabitMessage(
            icon: isGood ? Icons.eco_outlined : Icons.warning_amber_rounded,
            title: isGood ? 'Belum ada habit baik' : 'Belum ada habit buruk',
            detail: 'Tekan tombol + untuk menambahkan habit.',
          );
        }

        return RefreshIndicator(
          color: isGood ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
          onRefresh: _refreshHabits,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 92),
            itemCount: habits.length,
            separatorBuilder: (context, index) => const SizedBox(height: 12),
            itemBuilder: (context, index) => _HabitCard(
              habit: habits[index],
              onRecordEffort: () => _recordEffort(habits[index]),
              onShowHistory: () => _showHistory(habits[index]),
              onDelete: () => _deleteHabit(habits[index]),
            ),
          ),
        );
      },
    );
  }
}

class _HabitCard extends StatelessWidget {
  const _HabitCard({
    required this.habit,
    required this.onRecordEffort,
    required this.onShowHistory,
    required this.onDelete,
  });

  final HabitModel habit;
  final VoidCallback onRecordEffort;
  final VoidCallback onShowHistory;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isGood = habit.isGood;
    final accent = isGood ? const Color(0xFF16A34A) : const Color(0xFFDC2626);
    final badgeBackground = isGood
        ? const Color(0xFFDCFCE7)
        : Color.lerp(
            const Color(0xFFFFF1F2),
            const Color(0xFFFCA5A5),
            (habit.effortCount / 10).clamp(0.0, 1.0),
          )!;
    final badgeText = isGood
        ? const Color(0xFF15803D)
        : const Color(0xFFB91C1C);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Container(
              width: 5,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(18),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            habit.name,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Hapus habit',
                          visualDensity: VisualDensity.compact,
                          onPressed: onDelete,
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: AppColors.textSecondary,
                            size: 21,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBackground,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Upaya: ${habit.effortCount}',
                        style: TextStyle(
                          color: badgeText,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isGood
                          ? 'Makin tinggi makin bagus'
                          : 'Makin tinggi makin buruk',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: onRecordEffort,
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Absen'),
                          style: FilledButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: Colors.white,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: onShowHistory,
                          icon: const Icon(Icons.history_rounded, size: 17),
                          label: const Text('Riwayat'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: accent,
                            side: BorderSide(
                              color: accent.withValues(alpha: 0.3),
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HabitMessage extends StatelessWidget {
  const _HabitMessage({
    required this.icon,
    required this.title,
    this.detail,
    this.onRetry,
  });

  final IconData icon;
  final String title;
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
            Icon(icon, size: 50, color: AppColors.skyBlue),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 7),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary),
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

class _NewHabitInput {
  const _NewHabitInput({required this.name, required this.type});

  final String name;
  final String type;
}

class _CreateHabitSheet extends StatefulWidget {
  const _CreateHabitSheet();

  @override
  State<_CreateHabitSheet> createState() => _CreateHabitSheetState();
}

class _CreateHabitSheetState extends State<_CreateHabitSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  String _selectedType = HabitModel.goodType;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      _NewHabitInput(name: _nameController.text.trim(), type: _selectedType),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SheetHandle(),
              const SizedBox(height: 20),
              Text(
                'Tambah Habit',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _nameController,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: _habitInputDecoration(
                  label: 'Nama Habit',
                  hint: 'Contoh: Membaca setiap hari',
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Nama habit wajib diisi.'
                    : null,
              ),
              const SizedBox(height: 18),
              const Text(
                'Pilih jenis habit',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _HabitTypeOption(
                      title: 'Habit Baik',
                      subtitle: 'Hijau · tambah upaya',
                      icon: Icons.eco_rounded,
                      isSelected: _selectedType == HabitModel.goodType,
                      color: const Color(0xFF16A34A),
                      background: const Color(0xFFDCFCE7),
                      onTap: () =>
                          setState(() => _selectedType = HabitModel.goodType),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _HabitTypeOption(
                      title: 'Habit Buruk',
                      subtitle: 'Merah · kurangi upaya',
                      icon: Icons.warning_amber_rounded,
                      isSelected: _selectedType == HabitModel.badType,
                      color: const Color(0xFFDC2626),
                      background: const Color(0xFFFEE2E2),
                      onTap: () =>
                          setState(() => _selectedType = HabitModel.badType),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.electricBlue,
                    minimumSize: const Size.fromHeight(50),
                  ),
                  child: const Text('Simpan Habit'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HabitTypeOption extends StatelessWidget {
  const _HabitTypeOption({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isSelected,
    required this.color,
    required this.background,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool isSelected;
  final Color color;
  final Color background;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected ? color : color.withValues(alpha: 0.18),
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(height: 8),
              Text(
                title,
                style: TextStyle(
                  color: color,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: TextStyle(
                  color: color.withValues(alpha: 0.85),
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecordEffortSheet extends StatefulWidget {
  const _RecordEffortSheet({required this.isGood});

  final bool isGood;

  @override
  State<_RecordEffortSheet> createState() => _RecordEffortSheetState();
}

class _RecordEffortSheetState extends State<_RecordEffortSheet> {
  final _formKey = GlobalKey<FormState>();
  final _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(_reasonController.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.isGood
        ? const Color(0xFF16A34A)
        : const Color(0xFFDC2626);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SheetHandle(),
            const SizedBox(height: 20),
            Text(
              'Catat upaya',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _reasonController,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              maxLines: 3,
              decoration: _habitInputDecoration(
                label: 'Alasan (wajib diisi)',
                hint: widget.isGood
                    ? 'Contoh: Menabung 5000 rupiah'
                    : 'Contoh: Deadline tugas',
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Alasan wajib diisi.'
                  : null,
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Simpan upaya'),
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  minimumSize: const Size.fromHeight(50),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HabitHistorySheet extends StatelessWidget {
  const _HabitHistorySheet({required this.habit, required this.logs});

  final HabitModel habit;
  final List<HabitLogModel> logs;

  @override
  Widget build(BuildContext context) {
    final accent = habit.isGood
        ? const Color(0xFF16A34A)
        : const Color(0xFFDC2626);

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.72,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: _SheetHandle(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Riwayat upaya',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  habit.name,
                  style: TextStyle(color: accent, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          Expanded(
            child: logs.isEmpty
                ? const Center(
                    child: Text(
                      'Belum ada riwayat upaya.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    itemCount: logs.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final log = logs[index];
                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: habit.isGood
                                    ? const Color(0xFFDCFCE7)
                                    : const Color(0xFFFEE2E2),
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Text(
                                'Upaya ${log.effortNumber}',
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    log.reason,
                                    style: const TextStyle(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    DateFormat(
                                      'd MMM yyyy, HH:mm',
                                    ).format(log.createdAt.toLocal()),
                                    style: const TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 42,
        height: 4,
        decoration: BoxDecoration(
          color: AppColors.border,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
  }
}

InputDecoration _habitInputDecoration({
  required String label,
  required String hint,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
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
      borderSide: const BorderSide(color: AppColors.electricBlue, width: 1.5),
    ),
  );
}
