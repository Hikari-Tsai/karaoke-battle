import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_battle/services/donation.dart';
import 'package:karaoke_battle/services/fx_rates.dart';
import 'package:karaoke_battle/services/youtube_chat.dart';

void main() {
  group('the live video', () {
    test('from the URLs a streamer has at hand, or the ID alone', () {
      for (final u in [
        'https://www.youtube.com/watch?v=asjxAxhjr1g',
        'https://youtube.com/watch?v=asjxAxhjr1g&t=30s',
        'https://youtu.be/asjxAxhjr1g',
        'https://www.youtube.com/live/asjxAxhjr1g?si=x',
        'https://studio.youtube.com/video/asjxAxhjr1g/livestreaming',
        'https://www.youtube.com/live_chat?is_popout=1&v=asjxAxhjr1g',
        'm.youtube.com/watch?v=asjxAxhjr1g',
        ' asjxAxhjr1g ',
      ]) {
        expect(youtubeVideoId(u), 'asjxAxhjr1g', reason: u);
      }
      expect(youtubeVideoId('https://www.youtube.com/@somechannel'), isNull);
      expect(youtubeVideoId('helloworlds'), isNull, reason: 'a plain word is not an ID');
      final box = AlertBox.parse('https://youtu.be/asjxAxhjr1g', provider: 'youtube')!;
      expect((box.provider, box.alertUrl), ('youtube', 'https://www.youtube.com/watch?v=asjxAxhjr1g'));
      expect(AlertBox.parse('https://youtu.be/asjxAxhjr1g', provider: 'ecpay'), isNull);
    });

    test('what else may be pasted in its field', () {
      expect(alertInputProblem('https://youtu.be/asjxAxhjr1g', 'youtube'), isNull);
      expect(alertInputProblem('AIzaSyD-1234567890abcdefghijklmnopqrstu', 'youtube'), AlertInputProblem.secretKey);
      expect(alertInputProblem('https://www.youtube.com/@somechannel', 'youtube'), AlertInputProblem.otherPage);
      expect(alertInputProblem('https://payment.ecpay.com.tw/Broadcaster/AlertBox/C1B8B9E32C2467466E4A8B4CE4A99378', 'youtube'), AlertInputProblem.otherProvider);
      expect(alertInputProblem('https://youtu.be/asjxAxhjr1g', 'ecpay'), AlertInputProblem.otherProvider);
    });
  });

  test('money as YouTube shows it', () {
    expect(parseMoney('US\$1.99'), (currency: 'USD', amount: 1.99));
    expect(parseMoney('ARS 3,000.00'), (currency: 'ARS', amount: 3000.0));
    expect(parseMoney('R\$2.00'), (currency: 'BRL', amount: 2.0));
    expect(parseMoney('PEN 20.00'), (currency: 'PEN', amount: 20.0));
    expect(parseMoney('NT\$150.00'), (currency: 'TWD', amount: 150.0));
    expect(parseMoney('¥500'), (currency: 'JPY', amount: 500.0));
    expect(parseMoney('HK\$20.00'), (currency: 'HKD', amount: 20.0));
    expect(parseMoney('€5.00'), (currency: 'EUR', amount: 5.0));
    expect(parseMoney('₩1,000'), (currency: 'KRW', amount: 1000.0));
    expect(parseMoney('100.00 PHP'), (currency: 'PHP', amount: 100.0));
    expect(parseMoney('free'), isNull);
  });

  group('rates', () {
    late Directory tmp;
    setUp(() async => tmp = await Directory.systemTemp.createTemp('fx_test'));
    tearDown(() => tmp.delete(recursive: true));

    test('fetched when first needed, kept 24 hours, then fetched again', () async {
      var now = DateTime(2026, 11, 28, 10);
      var fetches = 0;
      var usd = 0.03;
      FxRates fx() => FxRates(tmp.path, clock: () => now, fetch: () async {
            fetches++;
            return {'USD': usd, 'JPY': 4.8};
          });
      final a = fx();
      expect(await a.toTwd('TWD', 150), 150, reason: 'no rate needed');
      expect(fetches, 0);
      expect((await a.toTwd('USD', 3))!.round(), 100);
      expect(fetches, 1);
      now = now.add(const Duration(hours: 23));
      expect((await fx().toTwd('JPY', 480))!.round(), 100, reason: 'kept in fx_twd.json');
      expect(fetches, 1);
      now = now.add(const Duration(hours: 2));
      usd = 0.0301;
      await a.toTwd('USD', 1);
      expect(fetches, 2, reason: 'over 24 hours old');
      expect(await a.toTwd('XXX', 1), isNull);
    });

    test('a failed fetch keeps the older rates', () async {
      var now = DateTime(2026, 11, 28);
      var fail = false;
      final fx = FxRates(tmp.path, clock: () => now, fetch: () async {
        if (fail) throw const SocketException('offline');
        return {'USD': 0.03};
      });
      expect((await fx.toTwd('USD', 3))!.round(), 100);
      fail = true;
      now = now.add(const Duration(days: 3));
      expect((await fx.toTwd('USD', 3))!.round(), 100);
    });
  });

  group('the chat', () {
    const id = 'asjxAxhjr1g';
    Map<String, dynamic> response(List<Map<String, dynamic>> items, {bool more = true}) => {
          'continuationContents': {
            'liveChatContinuation': {
              if (more)
                'continuations': [
                  {
                    'invalidationContinuationData': {'continuation': 'NEXT', 'timeoutMs': 4000},
                  },
                ],
              'actions': [
                for (final i in items)
                  {
                    'addChatItemAction': {'item': i},
                  },
              ],
            },
          },
        };
    Map<String, dynamic> paid(String id, String amount, {String? msg, int ts = 2000000000000000, bool sticker = false}) => {
          sticker ? 'liveChatPaidStickerRenderer' : 'liveChatPaidMessageRenderer': {
            'id': id,
            'timestampUsec': '$ts',
            'authorName': {'simpleText': '@小明'},
            'purchaseAmountText': {'simpleText': amount},
            if (msg != null)
              'message': {
                'runs': [
                  {'text': msg},
                ],
              },
          },
        };

    test('Super Chats and Super Stickers are read; plain messages are not', () {
      final r = readChatResponse(response([
        paid('A', 'US\$1.99', msg: '應援'),
        paid('B', 'NT\$150.00', sticker: true),
        {
          'liveChatTextMessageRenderer': {'id': 'C'},
        },
      ]));
      expect([for (final p in r.paid) '${p.id} ${p.name} ${p.amountText} ${p.message} ${p.sticker}'], ['A 小明 US\$1.99 應援 false', 'B 小明 NT\$150.00  true']);
      expect((r.next, r.waitMs, r.ended), ('NEXT', 4000, false));
    });

    test('over only when the watch page has an end time (not started: wait)', () {
      expect(youtubeStreamEnded('{"liveBroadcastDetails":{"isLiveNow":false,"startTimestamp":"2026-11-28T01:04:59+00:00","endTimestamp":"2026-11-28T02:35:03+00:00"}}'), isTrue);
      expect(youtubeStreamEnded('{"liveBroadcastDetails":{"isLiveNow":true,"startTimestamp":"2026-11-27T22:00:58+00:00"}}'), isFalse);
      expect(youtubeStreamEnded('{"isUpcoming":true,"scheduledStartTime":"1795900000"}'), isFalse);
      expect(youtubeStreamEnded('<html>members only</html>'), isFalse);
    });

    test('new from when it was set up, not from when the chat could first be read', () {
      var now = DateTime(2026, 11, 28, 20);
      final c = YoutubeChatClient(AlertBox('youtube', 'https://www.youtube.com', 'asjxAxhjr1g'), FxRates(null), clock: () => now);
      now = now.add(const Duration(minutes: 10)); // waited for the stream
      expect(c.sinceUsec, DateTime(2026, 11, 28, 20).microsecondsSinceEpoch);
    });

    test('no continuation: the chat is over', () {
      expect(readChatResponse(response(const [], more: false)).ended, isTrue);
      expect(readChatResponse(const {}).ended, isTrue);
    });

    test('in NT\$, keeping what was paid', () async {
      final fx = FxRates(null, fetch: () async => {'USD': 0.03});
      final r = readChatResponse(response([paid('A', 'US\$1.99'), paid('B', 'NT\$150.00')]));
      final a = (await toDonation(r.paid[0], fx))!;
      expect((a.source, a.id, a.amount, a.original), ('youtube', 'A', 66, 'US\$1.99'));
      final b = (await toDonation(r.paid[1], fx))!;
      expect((b.amount, b.original), (150, null));
      final none = (await toDonation(readChatResponse(response([paid('X', 'ZZZ 5.00')])).paid.single, fx))!;
      expect((none.amount, none.original), (0, 'ZZZ 5.00'), reason: 'no rate: shown, no points');
    });

    test('the pop-out page: the client version and the all-messages chat', () {
      final data = {
        'contents': {
          'liveChatRenderer': {
            'continuations': [
              {
                'invalidationContinuationData': {'continuation': 'TOP'},
              },
            ],
            'header': {
              'liveChatHeaderRenderer': {
                'viewSelector': {
                  'sortFilterSubMenuRenderer': {
                    'subMenuItems': [
                      {
                        'title': 'Top chat',
                        'continuation': {
                          'reloadContinuationData': {'continuation': 'TOP'},
                        },
                      },
                      {
                        'title': 'Live chat',
                        'continuation': {
                          'reloadContinuationData': {'continuation': 'ALL'},
                        },
                      },
                    ],
                  },
                },
              },
            },
          },
        },
      };
      final html = '<script>ytcfg.set({"INNERTUBE_CONTEXT":{"client":{"clientVersion":"2.20261125.00.00"}}});</script><script>window["ytInitialData"] = ${jsonEncode(data)};</script>';
      final page = YoutubeChatPage.parse(html)!;
      expect((page.clientVersion, page.continuation), ('2.20261125.00.00', 'ALL'));
      expect(YoutubeChatPage.parse('<html>not live</html>'), isNull);
      expect(id.length, 11);
    });
  });

  group('only the streamer\'s own channel', () {
    const owner = 'UCownerownerownerowner1';
    String watch({String title = 'My stream', bool ended = false}) =>
        '<script>var ytInitialPlayerResponse = {"videoDetails":{"videoId":"asjxAxhjr1g","title":${jsonEncode(title)},"channelId":"$owner","author":"小光 Hikari","shortDescription":"a {brace} \\"quote\\""},"microformat":{"x":1${ended ? ',"endTimestamp":"2026-11-28T02:35:03+00:00"' : ''}}};</script>';
    final chatPage = '<script>ytcfg.set({"INNERTUBE_CONTEXT":{"client":{"clientVersion":"2.2026"}}});</script><script>window["ytInitialData"] = ${jsonEncode({
      'contents': {
        'liveChatRenderer': {
          'continuations': [
            {
              'invalidationContinuationData': {'continuation': 'C0'},
            },
          ],
        },
      },
    })};</script>';
    Map<String, dynamic> resp(List<Map<String, dynamic>> items) => {
          'continuationContents': {
            'liveChatContinuation': {
              'continuations': [
                {
                  'invalidationContinuationData': {'continuation': 'N', 'timeoutMs': 1000},
                },
              ],
              'actions': [
                for (final i in items)
                  {
                    'addChatItemAction': {'item': i},
                  },
              ],
            },
          },
        };
    Map<String, dynamic> text(String channel, String msg) => {
          'liveChatTextMessageRenderer': {
            'id': 'T$msg$channel',
            'authorExternalChannelId': channel,
            'message': {
              'runs': [
                {'text': msg},
              ],
            },
          },
        };
    final future = DateTime.now().add(const Duration(minutes: 1)).microsecondsSinceEpoch;
    Map<String, dynamic> paid(String id) => {
          'liveChatPaidMessageRenderer': {
            'id': id,
            'timestampUsec': '$future',
            'authorName': {'simpleText': '@v'},
            'purchaseAmountText': {'simpleText': 'NT\$300.00'},
          },
        };

    YoutubeChatClient client(List<Map<String, dynamic>> chat, {bool trusted = false, String title = 'My stream'}) {
      var i = 0;
      return YoutubeChatClient(
        AlertBox('youtube', 'https://www.youtube.com', 'asjxAxhjr1g'),
        FxRates(null),
        trusted: (id) => trusted && id == owner,
        code: 'KB-7F3A',
        get: (url) async => url.contains('live_chat') ? chatPage : watch(title: title),
        post: (url, body) async => i < chat.length ? chat[i++] : resp(const []),
      );
    }

    test('the watch page says whose stream it is', () {
      final w = youtubeWatchInfo(watch())!;
      expect((w.channelId, w.channelName, w.title), (owner, '小光 Hikari', 'My stream'));
      expect(youtubeWatchInfo('<html></html>'), isNull);
      expect(RegExp(r'^KB-[A-HJKMNP-Z2-9]{4}$').hasMatch(newYoutubeCode()), isTrue);
    });

    test('plain messages come with their authors\' channels', () {
      final r = readChatResponse(resp([text(owner, 'hi kb-7f3a'), paid('P')]));
      expect(r.texts.single, (channelId: owner, text: 'hi kb-7f3a'));
      expect(r.paid.single.id, 'P');
    });

    test('Super Chats wait until the owner types the code; others typing it do not count', () async {
      final c = client([
        resp([paid('A')]),
        resp([text('UCsomeoneelsesomeone12', 'KB-7F3A')]),
        resp([text(owner, '驗證 kb-7f3a'), paid('B')]),
      ]);
      String? kept;
      c.onVerified = (id, name) => kept = '$id $name';
      final got = <String>[];
      final statuses = <AlertStatus>[];
      c.status.addListener(() => statuses.add(c.status.value));
      c.donations.listen((d) => got.add(d.id!));
      c.start();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect((c.verified, c.pendingCount), (false, 1));
      expect(got, isEmpty);
      expect(c.status.value, AlertStatus.unverified);
      expect(c.channelName, '小光 Hikari');
      await Future<void>.delayed(const Duration(milliseconds: 2400));
      expect(c.verified, isTrue);
      expect(kept, '$owner 小光 Hikari');
      expect(got, ['A', 'B'], reason: 'the one that waited, then the next');
      expect(c.status.value, AlertStatus.connected);
      await c.dispose();
    });

    test('a kept channel counts straight away', () async {
      final c = client([
        resp([paid('A')]),
      ], trusted: true);
      final got = <String>[];
      c.donations.listen((d) => got.add(d.id!));
      c.start();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect((c.verified, c.status.value), (true, AlertStatus.connected));
      expect(got, ['A']);
      await c.dispose();
    });

    test('or the code in the stream\'s title', () async {
      final c = client(const [], title: '今晚唱歌 KB-7F3A');
      var kept = false;
      c.onVerified = (_, _) => kept = true;
      c.start();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect((c.verified, kept), (true, true));
      await c.dispose();
    });
  });
}
