import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/services/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('buffer size: 0 means miniaudio\'s 10 ms default, shown in samples', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await AppSettings.load();
    expect(s.bufferSamples, 0);
    expect(AppSettings.defaultBufferSamples(48000), 480);
    expect(AppSettings.defaultBufferSamples(44100), 441);
    expect(AppSettings.bufferSampleChoices.first, 0);
    await s.setBufferSamples(1024);
    expect(s.bufferSamples, 1024);
  });
}
