// A shared replay dropped on the library is imported on the replays page,
// not added as a song.
import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/ui/replays/replays_screen.dart';
import 'package:karaoke_battle/ui/shell.dart';

void main() {
  test('replay files are told apart from songs', () {
    expect(ReplaysScreen.isReplayFile('/x/冬天 67.2.ZIP'), isTrue);
    expect(ReplaysScreen.isReplayFile('/x/take.json'), isTrue);
    expect(ReplaysScreen.isReplayFile('/x/song.mp3'), isFalse);
  });

  test('opening replay files shows the replays page and hands them over', () {
    addTearDown(() {
      ReplaysScreen.importRequest.value = null;
      AppShell.tabRequest.value = null;
    });
    expect(openReplayFiles(const []), isFalse);
    expect(AppShell.tabRequest.value, isNull);
    expect(openReplayFiles(['/x/a.zip']), isTrue);
    expect(ReplaysScreen.importRequest.value, ['/x/a.zip']);
    expect(AppShell.tabRequest.value, AppShell.replaysIndex);
  });
}
