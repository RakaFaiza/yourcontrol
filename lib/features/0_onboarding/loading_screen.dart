import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_routes.dart';
import '../../core/database/database_helper.dart';
import '../5_settings/services/backup_service.dart';

class LoadingScreen extends StatefulWidget {
  const LoadingScreen({super.key});

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen> {
  Object? _initializationError;
  bool _isInitializing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_prepareWorkspace());
  }

  Future<void> _prepareWorkspace() async {
    if (_isInitializing) return;
    setState(() {
      _isInitializing = true;
      _initializationError = null;
    });

    try {
      await Future.wait<void>([
        Future<void>.delayed(const Duration(milliseconds: 1500)),
        DatabaseHelper.instance.initialize(),
        SettingsAndBackupService().clearTemporaryCache(),
      ]);
      if (!mounted) return;
      await Navigator.of(context).pushReplacementNamed(AppRoutes.home);
    } catch (error) {
      if (!mounted) return;
      setState(() => _initializationError = error);
    } finally {
      if (mounted) {
        setState(() => _isInitializing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _initializationError;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/icons/icon.png',
                width: 72,
                height: 72,
                fit: BoxFit.contain,
              ),
              const SizedBox(height: 32),
              if (error == null) ...[
                const SizedBox(
                  width: 40,
                  height: 40,
                  child: CircularProgressIndicator(
                    strokeWidth: 3.5,
                    color: AppColors.electricBlue,
                    backgroundColor: AppColors.border,
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Menyiapkan ruang kontrol lokal...',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ] else ...[
                const Icon(
                  Icons.error_outline,
                  size: 36,
                  color: Colors.redAccent,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Database lokal gagal disiapkan.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textPrimary),
                ),
                const SizedBox(height: 8),
                Text(
                  '$error',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _isInitializing ? null : _prepareWorkspace,
                  child: const Text('Coba lagi'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
