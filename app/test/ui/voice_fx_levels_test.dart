// Voice levels. The voice panel over the stage sets the vocal return's level
// (greyed out while the return is off). In a battle the "Voices" button sets
// both voices: the singer's return and the opponent's voice, with the reverb
// on it, in a duet battle only. Moving a slider previews the level; letting
// go saves it; a reverb change mixes their voice again.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/services/settings.dart';
import 'package:karaoke_battle/state/i18n.dart';
import 'package:karaoke_battle/ui/widgets/voice_fx.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppSettings settings;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = await AppSettings.load();
  });

  Future<void> open(WidgetTester tester, Widget button) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AppSettings>.value(
        value: settings,
        child: MaterialApp(
          home: Scaffold(
            body: Align(alignment: Alignment.topCenter, child: button),
          ),
        ),
      ),
    );
    await tester.tap(find.byWidget(button));
    await tester.pumpAndSettle();
  }

  testWidgets('the voice panel has the vocal return\'s level, greyed out while it is off', (tester) async {
    await open(tester, const VoiceFxButton());
    expect(find.text(tr('voiceFx.level')), findsOneWidget);
    expect(tester.widget<Slider>(find.byType(Slider).first).onChanged, isNull);
  });

  testWidgets('outside a duet battle the opponent\'s voice cannot be set', (tester) async {
    await open(tester, const BattleVoicesButton(partnerVoice: false));
    expect(find.text(tr('battleVoices.mine')), findsOneWidget);
    expect(find.text(tr('battleVoices.noPartner')), findsOneWidget);
    // Return level (return off), their level, the reverb mix: all greyed out.
    expect(find.byType(Slider), findsNWidgets(3));
    for (final s in tester.widgetList<Slider>(find.byType(Slider))) {
      expect(s.onChanged, isNull);
    }
  });

  testWidgets('in a duet battle their level previews while dragged and is saved when let go', (tester) async {
    final heard = <double>[];
    await open(tester, BattleVoicesButton(partnerVoice: true, onPartnerGain: heard.add));
    await tester.drag(find.byType(Slider).at(1), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(heard, isNotEmpty);
    expect(heard.last, 0);
    expect(settings.partnerVoiceGain, 0);
  });

  testWidgets('turning their reverb off saves it and mixes their voice again', (tester) async {
    var remixed = 0;
    await open(tester, BattleVoicesButton(partnerVoice: true, onPartnerReverb: () => remixed++));
    expect(settings.partnerReverbOn, isTrue);
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect(settings.partnerReverbOn, isFalse);
    expect(remixed, 1);
  });

  testWidgets('while recording the reverb is locked', (tester) async {
    await open(tester, const BattleVoicesButton(partnerVoice: true, locked: true));
    expect(tester.widget<Switch>(find.byType(Switch).last).onChanged, isNull);
    expect(find.text(tr('battleVoices.reverbLocked')), findsOneWidget);
  });
}
