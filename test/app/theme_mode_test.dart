import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartmarket/app/providers/theme_provider.dart';
import 'package:smartmarket/core/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => AppTheme.isDark = false);

  test('empieza en claro y recuerda el modo oscuro', () async {
    SharedPreferences.setMockInitialValues({});
    final first = ProviderContainer();
    addTearDown(first.dispose);
    expect(first.read(darkModeProvider), isFalse);
    await first.read(darkModeProvider.notifier).set(true);
    expect(AppTheme.isDark, isTrue);

    final reopened = ProviderContainer();
    addTearDown(reopened.dispose);
    reopened.listen(darkModeProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero);
    expect(reopened.read(darkModeProvider), isTrue);
  });
}
