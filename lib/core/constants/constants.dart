import 'package:flutter/material.dart';

class AppColors {
  // Ultra-premium dark theme palette
  static const Color background = Color(0xFF0D0F12); // Deep obsidian
  static const Color surface = Color(0xFF15181E);    // Dark slate card
  static const Color surfaceCard = Color(0xFF1E232B); // Lighter slate for elevation
  
  // Vibrant harmonious accent gradients
  static const Color primary = Color(0xFF6366F1);     // Premium indigo
  static const Color primaryGlow = Color(0x336366F1); // Indigo glow opacity
  static const Color accent = Color(0xFF8B5CF6);      // Premium violet
  
  // Status Colors (Curated HSL-tailored)
  static const Color statusActive = Color(0xFF10B981);      // Emerald green
  static const Color statusExpiring = Color(0xFFF59E0B);    // Premium amber orange
  static const Color statusRenewed = Color(0xFF3B82F6);     // Royal blue
  static const Color statusDiscontinued = Color(0xFFEF4444); // Curated red
  
  // Neutral Text hierarchy
  static const Color textPrimary = Color(0xFFF3F4F6);   // Slate 50
  static const Color textSecondary = Color(0xFF9CA3AF); // Slate 400
  static const Color textMuted = Color(0xFF6B7280);     // Slate 500
  
  // Structural borders
  static const Color border = Color(0xFF262B35);        // Sleek border line
}

class AppPadding {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 16.0;
  static const double lg = 24.0;
  static const double xl = 32.0;
}

class AppRadius {
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 20.0;
  static const double xl = 28.0;
}
