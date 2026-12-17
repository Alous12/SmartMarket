import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_theme.dart';

/// Modo oscuro elegido en Perfil. Se guarda en el teléfono; por defecto, claro.
final darkModeProvider = NotifierProvider<DarkModeNotifier, bool>(
  DarkModeNotifier.new,
);

class DarkModeNotifier extends Notifier<bool> {
  static const _key = 'smartmarket.theme.dark';
  bool _chosen = false;

  @override
  bool build() {
    AppTheme.isDark = false;
    _restore();
    return false;
  }

  Future<void> _restore() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = preferences.getBool(_key) ?? false;
      // Si ya se tocó el interruptor, la elección nueva manda.
      if (ref.mounted && !_chosen) _apply(saved);
    } on Object {
      // Sin preferencias guardadas la app queda en modo claro.
    }
  }

  Future<void> set(bool dark) async {
    _chosen = true;
    _apply(dark);
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(_key, dark);
    } on Object {
      // El modo cambia igual; solo no se recuerda al reabrir.
    }
  }

  void _apply(bool dark) {
    AppTheme.isDark = dark;
    state = dark;
  }
}
