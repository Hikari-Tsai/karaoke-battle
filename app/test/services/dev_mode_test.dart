// Battles are not out yet: their entry buttons work only in 開發模式, which
// release builds never have (kDebugMode is false there).
import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/services/dev_mode.dart';
import 'package:karaoke_battle/services/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('battles are open only in 開發模式', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = await AppSettings.load();
    await settings.setDevMode(false);
    expect(battleEnabled(settings), isFalse);
    await settings.setDevMode(true);
    expect(battleEnabled(settings), isTrue);
  });
}
