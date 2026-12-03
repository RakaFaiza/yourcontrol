import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_routes.dart';
import '../../core/utils/formatters.dart';
import '../2_finance/services/finance_service.dart';
import '../1_todo/services/todo_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({this.todoCountLoader, this.totalSavingsLoader, super.key});

  final Future<int> Function()? todoCountLoader;
  final Future<int> Function()? totalSavingsLoader;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<int> _totalActiveTodosCount;
  late Future<int> _totalSavings;

  @override
  void initState() {
    super.initState();
    _loadTotalActiveTodosCount();
    _loadTotalSavings();
  }

  void _loadTotalActiveTodosCount() {
    _totalActiveTodosCount =
        widget.todoCountLoader?.call() ??
        TodoService().getTotalActiveTodosCount();
  }

  void _loadTotalSavings() {
    _totalSavings =
        widget.totalSavingsLoader?.call() ??
        FinanceService().getTotalAllBalances();
  }

  Future<void> _openRoute(String route) async {
    await Navigator.of(context).pushNamed(route);
    if (mounted && (route == AppRoutes.todo || route == AppRoutes.finance)) {
      await _loadSummaryData();
    }
  }

  Future<void> _loadSummaryData() async {
    setState(() {
      _loadTotalActiveTodosCount();
      _loadTotalSavings();
    });
    await Future.wait([_totalActiveTodosCount, _totalSavings]);
  }

  static const _features = <_FeatureDestination>[
    _FeatureDestination(
      title: 'To-Do List',
      subtitle: 'Atur tugas harian',
      asset: 'assets/icons/todolist.png',
      route: AppRoutes.todo,
    ),
    _FeatureDestination(
      title: 'Keuangan',
      subtitle: 'Pantau tabungan',
      asset: 'assets/icons/keuangan.png',
      route: AppRoutes.finance,
    ),
    _FeatureDestination(
      title: 'Habit Tracker',
      subtitle: 'Bangun kebiasaan',
      asset: 'assets/icons/habbit.png',
      route: AppRoutes.habit,
    ),
    _FeatureDestination(
      title: 'Catatan Rahasia',
      subtitle: 'Simpan catatan',
      asset: 'assets/icons/catatan.png',
      route: AppRoutes.notes,
    ),
    _FeatureDestination(
      title: 'Pengaturan',
      subtitle: 'Atur aplikasi',
      asset: 'assets/icons/setting.png',
      route: AppRoutes.settings,
    ),
    _FeatureDestination(
      title: 'Identitas & Profil',
      subtitle: 'Atur profil aktif',
      asset: 'assets/icons/pengguna.png',
      route: AppRoutes.userIdentity,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text(
          'Your Control',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.3),
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _WelcomeBanner(
                todoCount: _totalActiveTodosCount,
                totalSavings: _totalSavings,
              ),
              const SizedBox(height: 26),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Ruang kerja',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  Text(
                    '6 modul',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              GridView.builder(
                itemCount: _features.length,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 1.12,
                ),
                itemBuilder: (context, index) {
                  final feature = _features[index];
                  return _FeatureCard(
                    feature: feature,
                    onTap: () => _openRoute(feature.route),
                  );
                },
              ),
              const SizedBox(height: 18),
              _AiAssistantCard(onTap: () => _openRoute(AppRoutes.aiAssistant)),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _WelcomeBanner extends StatelessWidget {
  const _WelcomeBanner({required this.todoCount, required this.totalSavings});

  final Future<int> todoCount;
  final Future<int> totalSavings;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.electricBlue.withValues(alpha: 0.16),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Halo, Selamat Datang!',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Icon(Icons.waving_hand_rounded, color: Colors.white),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(
                Icons.cloud_done_rounded,
                size: 16,
                color: Colors.white,
              ),
              const SizedBox(width: 6),
              Text(
                'Mode Offline Aktif',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: FutureBuilder<int>(
                  future: totalSavings,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Tooltip(
                        message:
                            'Gagal memuat total tabungan: ${snapshot.error}',
                        child: const _BannerSummary(
                          label: 'Total Tabungan',
                          value: '—',
                          icon: Icons.savings_outlined,
                        ),
                      );
                    }
                    return _BannerSummary(
                      label: 'Total Tabungan',
                      value: snapshot.hasData
                          ? formatRupiah(snapshot.data!)
                          : '...',
                      icon: Icons.savings_outlined,
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FutureBuilder<int>(
                  future: todoCount,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Tooltip(
                        message: 'Gagal memuat jumlah tugas: ${snapshot.error}',
                        child: const _BannerSummary(
                          label: 'Tugas Belum Selesai',
                          value: '—',
                          icon: Icons.task_alt_rounded,
                        ),
                      );
                    }
                    return _BannerSummary(
                      label: 'Tugas Belum Selesai',
                      value: snapshot.hasData ? '${snapshot.data}' : '...',
                      icon: Icons.task_alt_rounded,
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BannerSummary extends StatelessWidget {
  const _BannerSummary({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Colors.white),
          const SizedBox(height: 9),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.86),
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _FeatureDestination {
  const _FeatureDestination({
    required this.title,
    required this.subtitle,
    required this.asset,
    required this.route,
  });

  final String title;
  final String subtitle;
  final String asset;
  final String route;
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({required this.feature, required this.onTap});

  final _FeatureDestination feature;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: AppColors.electricBlue.withValues(alpha: 0.06),
                blurRadius: 16,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Image.asset(
                feature.asset,
                width: 46,
                height: 46,
                fit: BoxFit.contain,
              ),
              const Spacer(),
              Text(
                feature.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                feature.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AiAssistantCard extends StatelessWidget {
  const _AiAssistantCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(20),
      child: Ink(
        decoration: BoxDecoration(
          gradient: AppColors.primaryGradient,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: AppColors.electricBlue.withValues(alpha: 0.18),
              blurRadius: 18,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  padding: const EdgeInsets.all(5),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Image.asset(
                    'assets/icons/ai.png',
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: 13),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Chatbot AI Lokal',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Asisten pribadi Anda',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward_rounded, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
