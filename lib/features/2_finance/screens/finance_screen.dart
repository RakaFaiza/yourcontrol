import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_data_refresh_notifier.dart';
import '../../../core/utils/formatters.dart';
import '../models/finance_model.dart';
import '../services/finance_service.dart';

class FinanceScreen extends StatefulWidget {
  const FinanceScreen({this.financeService, super.key});

  final FinanceService? financeService;

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  late final FinanceService _financeService;

  List<SavingsAccountModel> _accounts = const [];
  List<TransactionModel> _transactions = const [];
  Map<int, List<TransactionModel>> _allTransactionsMap = {};
  int? _selectedAccountId;
  int _totalBalance = 0;
  bool _isLoading = true;
  Object? _loadError;
  bool _showAllMutations = false;

  SavingsAccountModel? get _selectedAccount {
    for (final account in _accounts) {
      if (account.id == _selectedAccountId) return account;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _financeService = widget.financeService ?? FinanceService();
    AppDataRefreshNotifier.instance.addListener(_handleDataChanged);
    unawaited(_loadData());
  }

  void _handleDataChanged() {
    if (mounted) {
      unawaited(_loadData(preferredAccountId: _selectedAccountId));
    }
  }

  @override
  void dispose() {
    AppDataRefreshNotifier.instance.removeListener(_handleDataChanged);
    super.dispose();
  }

  Future<void> _loadData({int? preferredAccountId}) async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final results = await Future.wait<Object>([
        _financeService.getAllAccounts(),
        _financeService.getTotalAllBalances(),
      ]);
      final accounts = results[0] as List<SavingsAccountModel>;
      final totalBalance = results[1] as int;
      final transactionEntries = await Future.wait(
        accounts.where((account) => account.id != null).map((account) async {
          final accountId = account.id!;
          return MapEntry(
            accountId,
            await _financeService.getTransactionsByAccount(accountId),
          );
        }),
      );
      final allTransactionsMap = Map<int, List<TransactionModel>>.fromEntries(
        transactionEntries,
      );
      final selectedId =
          accounts.any((account) => account.id == preferredAccountId)
          ? preferredAccountId
          : accounts.any((account) => account.id == _selectedAccountId)
          ? _selectedAccountId
          : accounts.isEmpty
          ? null
          : accounts.first.id;
      final transactions = selectedId == null
          ? const <TransactionModel>[]
          : allTransactionsMap[selectedId] ?? const <TransactionModel>[];

      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _allTransactionsMap = allTransactionsMap;
        _totalBalance = totalBalance;
        _selectedAccountId = selectedId;
        _transactions = transactions;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error;
        _isLoading = false;
      });
    }
  }

  void _selectAccount(SavingsAccountModel account) {
    final accountId = account.id;
    if (accountId == null || accountId == _selectedAccountId) return;

    setState(() {
      _selectedAccountId = accountId;
      _loadError = null;
      _transactions = _allTransactionsMap[accountId] ?? const [];
      _showAllMutations = false;
    });
  }

  Future<void> _createAccount() async {
    final input = await showModalBottomSheet<_NewAccountInput>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => const _CreateAccountSheet(),
    );
    if (input == null || !mounted) return;

    try {
      final accountId = await _financeService.createAccount(
        input.name,
        initialBalance: input.initialBalance,
        initialReason: input.initialReason,
      );
      if (!mounted) return;
      await _loadData(preferredAccountId: accountId);
      if (mounted) _showMessage('Tabungan berhasil dibuat.');
    } catch (error) {
      if (mounted) _showMessage('Tabungan gagal dibuat: $error');
    }
  }

  Future<void> _deleteAccount(SavingsAccountModel account) async {
    final accountId = account.id;
    if (accountId == null) return;

    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus tabungan?'),
        content: Text(
          'Tabungan "${account.name}" beserta seluruh riwayat transaksinya '
          'akan dihapus.',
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
      await _financeService.deleteAccount(accountId);
      if (!mounted) return;
      await _loadData();
      if (mounted) _showMessage('Tabungan berhasil dihapus.');
    } catch (error) {
      if (mounted) _showMessage('Tabungan gagal dihapus: $error');
    }
  }

  Future<void> _addTransaction({required bool isIncome}) async {
    final account = _selectedAccount;
    final accountId = account?.id;
    if (account == null || accountId == null) return;

    final input = await showModalBottomSheet<_TransactionInput>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => _TransactionSheet(
        isIncome: isIncome,
        availableBalance: account.balance,
      ),
    );
    if (input == null || !mounted) return;

    try {
      if (isIncome) {
        await _financeService.addIncome(accountId, input.amount, input.reason);
      } else {
        await _financeService.addExpense(accountId, input.amount, input.reason);
      }
      if (!mounted) return;
      await _loadData(preferredAccountId: accountId);
      if (mounted) {
        _showMessage(
          isIncome
              ? 'Saldo berhasil ditambahkan.'
              : 'Pengeluaran berhasil dicatat.',
        );
      }
    } catch (error) {
      if (mounted) {
        _showMessage('Transaksi gagal disimpan: $error');
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Keuangan & Tabungan',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        top: false,
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.electricBlue),
              )
            : _loadError != null
            ? _FinanceError(error: _loadError!, onRetry: _loadData)
            : _accounts.isEmpty
            ? _EmptySavingsState(
                totalBalance: _totalBalance,
                onCreate: _createAccount,
              )
            : _buildFinanceContent(),
      ),
    );
  }

  Widget _buildFinanceContent() {
    final activeAccount = _selectedAccount;
    final visibleTransactions = _showAllMutations
        ? _transactions
        : _transactions.take(5).toList(growable: false);

    return RefreshIndicator(
      color: AppColors.electricBlue,
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          _TotalBalanceBanner(totalBalance: _totalBalance),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Tabungan Saya',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '${_accounts.length} tabungan',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 150,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _accounts.length + 1,
              itemBuilder: (context, index) {
                if (index == _accounts.length) {
                  return _CreateAccountCard(onTap: _createAccount);
                }
                final account = _accounts[index];
                return _SavingsAccountCard(
                  account: account,
                  isSelected: account.id == _selectedAccountId,
                  onTap: () => _selectAccount(account),
                  onDelete: () => _deleteAccount(account),
                );
              },
            ),
          ),
          if (activeAccount != null) ...[
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: _ActionButton(
                    label: 'Tambah Saldo',
                    icon: Icons.add_circle_outline_rounded,
                    color: const Color(0xFF119B68),
                    onTap: () => _addTransaction(isIncome: true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ActionButton(
                    label: 'Catat Pengeluaran',
                    icon: Icons.remove_circle_outline_rounded,
                    color: const Color(0xFFE56B5D),
                    onTap: () => _addTransaction(isIncome: false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Riwayat Mutasi',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  activeAccount.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_transactions.isEmpty)
              const _EmptyTransactions()
            else
              ...visibleTransactions.map(
                (transaction) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _TransactionTile(transaction: transaction),
                ),
              ),
            if (_transactions.length > 5)
              Align(
                alignment: Alignment.center,
                child: TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _showAllMutations = !_showAllMutations;
                    });
                  },
                  icon: Icon(
                    _showAllMutations
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                  ),
                  label: Text(
                    _showAllMutations
                        ? 'Sembunyikan'
                        : 'Lihat Semua (${_transactions.length})',
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _TotalBalanceBanner extends StatelessWidget {
  const _TotalBalanceBanner({required this.totalBalance});

  final int totalBalance;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.electricBlue.withValues(alpha: 0.16),
            blurRadius: 22,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.savings_rounded, color: Colors.white, size: 20),
              SizedBox(width: 8),
              Text(
                'Total Seluruh Tabungan',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            formatRupiah(totalBalance),
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _SavingsAccountCard extends StatelessWidget {
  const _SavingsAccountCard({
    required this.account,
    required this.isSelected,
    required this.onTap,
    required this.onDelete,
  });

  final SavingsAccountModel account;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Material(
        color: isSelected ? const Color(0xFFF0F7FF) : AppColors.background,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            width: 218,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isSelected
                  ? const Color(0xFFF0F7FF)
                  : AppColors.background,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isSelected ? AppColors.electricBlue : AppColors.border,
                width: isSelected ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        account.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (isSelected)
                      IconButton(
                        tooltip: 'Hapus tabungan',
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
                const Spacer(),
                const Text(
                  'SALDO',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 10,
                    letterSpacing: 0.8,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  formatRupiah(account.balance),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.electricBlue,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CreateAccountCard extends StatelessWidget {
  const _CreateAccountCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.softWhite,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: 150,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add_circle_outline, color: AppColors.electricBlue),
              SizedBox(height: 8),
              Text(
                'Buat Tabungan',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.electricBlue,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 19),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({required this.transaction});

  final TransactionModel transaction;

  @override
  Widget build(BuildContext context) {
    final isIncome = transaction.isIncome;
    final amountColor = isIncome
        ? const Color(0xFF119B68)
        : const Color(0xFFE56B5D);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: amountColor.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isIncome ? Icons.south_west_rounded : Icons.north_east_rounded,
              color: amountColor,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  transaction.reason,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  DateFormat(
                    'd MMM yyyy, HH:mm',
                  ).format(transaction.createdAt.toLocal()),
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${isIncome ? '+' : '-'}${formatRupiah(transaction.amount)}',
            style: TextStyle(
              color: amountColor,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyTransactions extends StatelessWidget {
  const _EmptyTransactions();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.softWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: const Row(
        children: [
          Icon(Icons.receipt_long_outlined, color: AppColors.skyBlue),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Belum ada mutasi untuk tabungan ini.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptySavingsState extends StatelessWidget {
  const _EmptySavingsState({
    required this.totalBalance,
    required this.onCreate,
  });

  final int totalBalance;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        _TotalBalanceBanner(totalBalance: totalBalance),
        const SizedBox(height: 32),
        Container(
          padding: const EdgeInsets.fromLTRB(24, 30, 24, 30),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              Container(
                width: 92,
                height: 92,
                decoration: const BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.savings_outlined,
                  size: 44,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 22),
              Text(
                'Mulai atur tabungan Anda',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Buat kantong tabungan pertama untuk mencatat saldo dan mutasi.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Buat Tabungan Pertama'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.electricBlue,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 15,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FinanceError extends StatelessWidget {
  const _FinanceError({required this.error, required this.onRetry});

  final Object error;
  final Future<void> Function({int? preferredAccountId}) onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 44,
              color: Colors.redAccent,
            ),
            const SizedBox(height: 14),
            const Text(
              'Data keuangan gagal dimuat.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '$error',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba lagi'),
            ),
          ],
        ),
      ),
    );
  }
}

class _NewAccountInput {
  const _NewAccountInput({
    required this.name,
    required this.initialBalance,
    this.initialReason,
  });

  final String name;
  final int initialBalance;
  final String? initialReason;
}

class _TransactionInput {
  const _TransactionInput({required this.amount, required this.reason});

  final int amount;
  final String reason;
}

class _CreateAccountSheet extends StatefulWidget {
  const _CreateAccountSheet();

  @override
  State<_CreateAccountSheet> createState() => _CreateAccountSheetState();
}

class _CreateAccountSheetState extends State<_CreateAccountSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _initialBalanceController = TextEditingController();
  final _initialReasonController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _initialBalanceController.dispose();
    _initialReasonController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    final initialBalance = int.tryParse(_initialBalanceController.text) ?? 0;
    final reason = _initialReasonController.text.trim();
    Navigator.of(context).pop(
      _NewAccountInput(
        name: _nameController.text.trim(),
        initialBalance: initialBalance,
        initialReason: reason.isEmpty ? null : reason,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _SheetFrame(
      title: 'Buat tabungan',
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nameController,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: _financeInputDecoration(
                label: 'Nama tabungan',
                hint: 'Contoh: Dana darurat',
                icon: Icons.account_balance_wallet_outlined,
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Nama tabungan wajib diisi.'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _initialBalanceController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: _financeInputDecoration(
                label: 'Saldo awal (opsional)',
                hint: '0',
                icon: Icons.payments_outlined,
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) return null;
                final amount = int.tryParse(value);
                return amount == null ? 'Nominal tidak valid.' : null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _initialReasonController,
              textCapitalization: TextCapitalization.sentences,
              decoration: _financeInputDecoration(
                label: 'Alasan saldo awal',
                hint: 'Wajib diisi jika saldo awal lebih dari 0',
                icon: Icons.notes_rounded,
              ),
              validator: (value) {
                final amount =
                    int.tryParse(_initialBalanceController.text) ?? 0;
                if (amount > 0 && (value == null || value.trim().isEmpty)) {
                  return 'Alasan saldo awal wajib diisi.';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            _SubmitButton(label: 'Buat tabungan', onPressed: _submit),
          ],
        ),
      ),
    );
  }
}

class _TransactionSheet extends StatefulWidget {
  const _TransactionSheet({
    required this.isIncome,
    required this.availableBalance,
  });

  final bool isIncome;
  final int availableBalance;

  @override
  State<_TransactionSheet> createState() => _TransactionSheetState();
}

class _TransactionSheetState extends State<_TransactionSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _reasonController = TextEditingController();
  String? _validationMessage;

  @override
  void dispose() {
    _amountController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    final amount = int.tryParse(_amountController.text) ?? 0;
    if (!widget.isIncome && amount > widget.availableBalance) {
      setState(() {
        _validationMessage =
            'Pengeluaran melebihi saldo ${formatRupiah(widget.availableBalance)}.';
      });
      return;
    }

    Navigator.of(context).pop(
      _TransactionInput(amount: amount, reason: _reasonController.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isIncome = widget.isIncome;

    return _SheetFrame(
      title: isIncome ? 'Tambah saldo' : 'Catat pengeluaran',
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isIncome) ...[
              Text(
                'Saldo tersedia: ${formatRupiah(widget.availableBalance)}',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _amountController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: _financeInputDecoration(
                label: 'Nominal (Rp)',
                hint: 'Contoh: 50000',
                icon: Icons.payments_outlined,
              ),
              validator: (value) {
                final amount = int.tryParse(value ?? '');
                if (amount == null || amount <= 0) {
                  return 'Nominal harus lebih dari 0.';
                }
                return null;
              },
              onChanged: (_) {
                if (_validationMessage != null) {
                  setState(() => _validationMessage = null);
                }
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _reasonController,
              textCapitalization: TextCapitalization.sentences,
              maxLines: 2,
              decoration: _financeInputDecoration(
                label: 'Alasan (wajib diisi)',
                hint: isIncome ? 'Contoh: Gaji bulanan' : 'Contoh: Belanja',
                icon: Icons.notes_rounded,
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Alasan wajib diisi.'
                  : null,
            ),
            if (_validationMessage != null) ...[
              const SizedBox(height: 10),
              Text(
                _validationMessage!,
                style: const TextStyle(
                  color: Colors.redAccent,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 20),
            _SubmitButton(
              label: isIncome ? 'Simpan saldo' : 'Simpan pengeluaran',
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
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
            title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 18),
          child,
        ],
      ),
    );
  }
}

class _SubmitButton extends StatelessWidget {
  const _SubmitButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.electricBlue,
          minimumSize: const Size.fromHeight(50),
        ),
        child: Text(label),
      ),
    );
  }
}

InputDecoration _financeInputDecoration({
  required String label,
  required String hint,
  required IconData icon,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon: Icon(icon, color: AppColors.textSecondary),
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
