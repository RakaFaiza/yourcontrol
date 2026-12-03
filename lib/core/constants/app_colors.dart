import 'package:flutter/material.dart';

abstract final class AppColors {
  static const Color background = Color(0xFFFFFFFF);
  static const Color softWhite = Color(0xFFF8FAFC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceElevated = Color(0xFFF8FAFC);
  static const Color border = Color(0xFFE2EEFF);
  static const Color electricBlue = Color(0xFF001EFF);
  static const Color midBlue = Color(0xFF1E6BFF);
  static const Color skyBlue = Color(0xFF5CB3FF);
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF475569);
  static const Color success = Color(0xFF16A36A);

  static const LinearGradient primaryGradient = LinearGradient(
    colors: [electricBlue, skyBlue],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
