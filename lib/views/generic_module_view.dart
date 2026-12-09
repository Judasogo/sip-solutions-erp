import 'package:flutter/material.dart';

class AppColors {
  static const bg = Color(0xFF070B14);
  static const navBg = Color(0xFF090E1A);
  static const surface = Color(0xFF101827);
  static const surfaceAlt = Color(0xFF152033);
  static const inputBg = Color(0xFF0B1220);
  static const border = Color(0xFF1E293B);
  static const primary = Color(0xFF2563EB);
  static const primaryBright = Color(0xFF3B82F6);
  static const emerald = Color(0xFF10B981);
  static const teal = Color(0xFF14B8A6);
  static const amber = Color(0xFFF59E0B);
  static const danger = Color(0xFFEF4444);
  static const textMuted = Color(0xFF94A3B8);
}

InputDecoration uiInput({
  String? label,
  String? hint,
  Widget? prefixIcon,
  Color fillColor = AppColors.inputBg,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 13),
    labelStyle: const TextStyle(color: AppColors.textMuted, fontSize: 12),
    prefixIcon: prefixIcon,
    filled: true,
    fillColor: fillColor,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
      borderSide: const BorderSide(color: AppColors.primaryBright, width: 1.4),
    ),
  );
}

BoxDecoration cardBox({
  Color color = AppColors.surface,
  Color border = AppColors.border,
  double radius = 16,
}) {
  return BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: border),
  );
}
