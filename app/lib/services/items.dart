// Items bought with achievement points (items.json in the data folder, so
// they move with the data). Points are earned by achievements and never go
// down; what items cost is kept apart, so the balance is earned - spent,
// plus the points given apart from achievements: the daily bonus and viewer
// cheers (bonus) and gift codes from the developer (granted, each code
// recorded so it is taken once; see grant_code.dart).
// Every sing day (from 5:00) the items held are topped up to a daily
// allowance: unused ones do not pile up, and more than that is kept.
//
// The file is signed (signed_json.dart) and kept twice, items.json and
// items.json.bak, the same each save. On load an edited or unreadable
// items.json gives way to the backup when that one is sound; with neither,
// the items start over (the edited file is kept aside as
// items.json.edited). A file from before signing is trusted once and signed;
// after that, on this computer, a file without a signature counts as edited.

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../advice/mentor_relay.dart';
import 'achievements.dart';
import 'grant_code.dart';
import 'signed_json.dart';
import 'sing_history.dart' show dayOf, kDayStartHour;

/// The Auto Mix Ticket can be redeemed and used (the auto mix is not built yet).
const kMixTicketOpen = false;

/// An item that can be redeemed for points.
enum ItemKind {
  /// Makes one note's pitch and timing perfect, then scores the take again.
  tuningWand(5, 5),

  /// Cast before singing: the whole take is judged with pitch and timing
  /// twice as lenient.
  resonanceField(20, 2),

  /// Asks the AI Mentor for singing tips on a take, through the Karaoke
  /// Battle relay (no API key of one's own needed).
  mentorTicket(50, 1),

  /// Kept once had (not used up): the note analysis shows how much a wand
  /// on each note would add.
  weaknessGlasses(500, 0, kept: true),

  /// Auto mix: one take mixed into a finished track (voice levelled, EQ,
  /// compression and reverb over the accompaniment) by algorithms and
  /// neural networks.
  /// Not open yet: only its card is in the shop ([kMixTicketOpen]).
  mixTicket(100, 0);

  const ItemKind(this.cost, this.daily, {this.kept = false});

  /// Kept for good once redeemed (one is all one needs), not used up.
  final bool kept;

  /// Whether it can be had and used now (the AI Mentor waits for its relay,
  /// the mix for its feature).
  bool get available => switch (this) {
        mentorTicket => mentorAvailable,
        mixTicket => kMixTicketOpen,
        _ => true,
      };

  /// Points to redeem one.
  final int cost;

  /// How many are held at least after each daily reset.
  final int daily;
}

/// What loading found wrong with items.json (shown to the user once).
enum ItemsIntegrity {
  /// It was edited or unreadable: the last saved copy was put back.
  restored,

  /// It was edited and no sound copy was left: the items started over.
  reset,
}

/// A gift code redeemed (grant_code.dart), kept so it is not taken twice.
class GrantRecord {
  const GrantRecord({required this.id, required this.points, required this.at, this.note = ''});
  final String id;
  final int points;
  final DateTime at;
  final String note;

  Map<String, dynamic> toJson() => {'id': id, 'points': points, 'at': at.toIso8601String(), if (note.isNotEmpty) 'note': note};

  static GrantRecord? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], points = j['points'], at = DateTime.tryParse('${j['at']}');
    if (id is! String || points is! num || at == null) return null;
    return GrantRecord(id: id, points: points.toInt(), at: at, note: '${j['note'] ?? ''}');
  }
}

/// What a pasted gift code is, before or after redeeming it.
enum GrantProblem {
  /// Not a code, or cut short.
  malformed,

  /// Not signed by the developer (or changed).
  forged,

  /// Made for another player.
  notYours,
  expired,

  /// Already redeemed here.
  used,
}

class GrantCheck {
  const GrantCheck(this.code, [this.problem]);
  final GrantCode? code;

  /// Null: it can be redeemed.
  final GrantProblem? problem;
  bool get ok => problem == null && code != null;
}

/// Items just gained: redeemed ([daily] false) or the daily top-up (with
/// the day's bonus [points]).
class ItemGain {
  const ItemGain(this.items, {this.daily = false, this.cost = 0, this.points = 0, this.gift = false, this.note = ''});

  /// Points from a gift code, with its [note].
  final bool gift;
  final String note;

  /// Points given with it (the daily bonus).
  final int points;

  /// What was gained and how many of each.
  final Map<ItemKind, int> items;
  final bool daily;

  /// Points spent on it (0 for the daily top-up).
  final int cost;
}

class ItemService extends ChangeNotifier {
  /// [earnedPoints] reads the points achievements have earned; [points]
  /// tells when they change.
  /// [signedBefore] tells whether this computer has saved a signed file
  /// already, [markSigned] records that it has.
  ItemService({
    required this.dataRoot,
    required this.earnedPoints,
    required this.points,
    DateTime Function()? clock,
    this.dailyBonus = 50,
    bool Function()? signedBefore,
    this.markSigned,
    this.playerId,
    this.grantPublicKeyHex,
  })  : clock = clock ?? DateTime.now,
        _signedBefore = signedBefore ?? (() => false) {
    points.addListener(notifyListeners);
  }

  /// The time now (a fixed one in tests).
  final DateTime Function() clock;

  /// Points given on the first open of each sing day, whatever is held.
  final int dailyBonus;

  /// Points given by the daily bonus so far (they add to the balance).
  int bonus = 0;

  /// The sing day of the last daily top-up.
  DateTime? refilledDay;
  Timer? _refillTimer;

  /// When the next daily top-up comes: 5:00 after the current sing day.
  DateTime get nextReset {
    final d = dayOf(clock());
    return DateTime(d.year, d.month, d.day + 1, kDayStartHour);
  }

  /// Once per sing day: tops the items up to their daily allowance (more
  /// held than that is kept) and gives the day's bonus points. Checked at
  /// start and every minute.
  Future<void> refillIfDue() async {
    final today = dayOf(clock());
    final last = refilledDay;
    if (last != null && !today.isAfter(last)) return;
    final got = <ItemKind, int>{};
    for (final k in ItemKind.values) {
      if (k.available && ownedOf(k) < k.daily) {
        got[k] = k.daily - ownedOf(k);
        owned[k] = k.daily;
      }
    }
    refilledDay = today;
    bonus += dailyBonus;
    await _save();
    notifyListeners();
    if (got.isNotEmpty || dailyBonus > 0) _gained(ItemGain(got, daily: true, points: dailyBonus));
  }

  /// With the points of [achievements].
  factory ItemService.of(String dataRoot, AchievementService achievements, {String? Function()? playerId}) => ItemService(
        dataRoot: dataRoot,
        earnedPoints: () => achievements.points,
        points: achievements,
        signedBefore: () => achievements.settings.itemsSigned,
        markSigned: () => achievements.settings.setItemsSigned(true),
        playerId: playerId,
      );

  final bool Function() _signedBefore;
  final Future<void> Function()? markSigned;

  /// The player's UUID (identity.json), for gift codes made for one player.
  final String? Function()? playerId;

  /// The key gift codes are checked with (tests); null: the developer's.
  final String? grantPublicKeyHex;

  /// Points from gift codes so far (they add to the balance).
  int granted = 0;

  /// The gift codes redeemed, oldest first.
  final List<GrantRecord> grants = [];

  /// What the last load found wrong (null: nothing); see [takeIntegrity].
  ItemsIntegrity? integrity;

  /// [integrity], once (for the notice at start).
  ItemsIntegrity? takeIntegrity() {
    final i = integrity;
    integrity = null;
    return i;
  }

  final String dataRoot;
  final int Function() earnedPoints;
  final Listenable points;

  File get _file => File(p.join(dataRoot, 'items.json'));
  File get _backup => File(p.join(dataRoot, 'items.json.bak'));
  static const _purpose = 'items';

  /// Points spent on items so far.
  int spent = 0;

  /// Items held, by kind.
  final Map<ItemKind, int> owned = {};

  /// Items used so far, by kind (for the profile).
  final Map<ItemKind, int> used = {};

  bool loaded = false;

  final _gains = StreamController<ItemGain>.broadcast();

  /// Items gained, each time (for the celebration).
  Stream<ItemGain> get gains => _gains.stream;
  final _missed = <ItemGain>[];

  /// Gains from before anyone listened (the top-up at start), once.
  List<ItemGain> takeMissed() {
    final out = List.of(_missed);
    _missed.clear();
    return out;
  }

  void _gained(ItemGain g) => _gains.hasListener ? _gains.add(g) : _missed.add(g);

  /// Points earned by achievements (never goes down).
  int get earned => earnedPoints();

  /// Points left to spend.
  int get balance => earned + bonus + granted - spent;

  int ownedOf(ItemKind k) => owned[k] ?? 0;
  int usedOf(ItemKind k) => used[k] ?? 0;
  bool canRedeem(ItemKind k) => k.available && balance >= k.cost && !(k.kept && ownedOf(k) > 0);

  /// Whether [k] is held (for kept items: whether it works).
  bool has(ItemKind k) => ownedOf(k) > 0;

  static Future<Map<String, dynamic>?> _read(File f) async {
    try {
      if (!await f.exists()) return null;
      final j = jsonDecode(await f.readAsString());
      return j is Map<String, dynamic> ? j : null;
    } catch (_) {
      return null;
    }
  }

  /// The content to load: items.json when it is sound, else its backup
  /// (see the top of this file); sets [integrity] when something was wrong.
  Future<Map<String, dynamic>?> _pickSound() async {
    final mainExists = await _file.exists();
    final main = await _read(_file);
    if (main != null) {
      final ok = signatureValid(main, _purpose);
      if (ok == true) return main;
      // From before signing: trusted once (signed on the save after load).
      if (ok == null && !_signedBefore()) return main;
    }
    final bak = await _read(_backup);
    if (bak != null && signatureValid(bak, _purpose) == true) {
      // No items.json at all: a save stopped between its two files.
      if (mainExists) integrity = ItemsIntegrity.restored;
      return bak;
    }
    if (!mainExists) return null; // a first start
    integrity = ItemsIntegrity.reset;
    try {
      await _file.rename('${_file.path}.edited');
    } catch (_) {}
    return null;
  }

  Future<void> start() async {
    final j = await _pickSound();
    if (j != null) {
      try {
        spent = (j['spent'] as num?)?.toInt() ?? 0;
        bonus = (j['bonus'] as num?)?.toInt() ?? 0;
        granted = (j['granted'] as num?)?.toInt() ?? 0;
        grants
          ..clear()
          ..addAll([for (final g in (j['grants'] as List? ?? const [])) ?GrantRecord.fromJson(g)]);
        refilledDay = DateTime.tryParse('${j['refilled_day']}');
        for (final k in ItemKind.values) {
          final o = (j['owned'] as Map?)?[k.name], u = (j['used'] as Map?)?[k.name];
          if (o is num && o > 0) owned[k] = o.toInt();
          if (u is num && u > 0) used[k] = u.toInt();
        }
      } catch (_) {}
    }
    // Signed (or put right) at once, whatever was loaded.
    if (j != null || integrity != null) await _save();
    loaded = true;
    await refillIfDue();
    _refillTimer = Timer.periodic(const Duration(minutes: 1), (_) => refillIfDue());
    notifyListeners();
  }

  /// Spends [ItemKind.cost] points for one [k]; false when there are not enough.
  Future<bool> redeem(ItemKind k) async {
    if (!canRedeem(k)) return false;
    spent += k.cost;
    owned[k] = ownedOf(k) + 1;
    await _save();
    notifyListeners();
    _gained(ItemGain({k: 1}, cost: k.cost));
    return true;
  }

  /// Spends the points for [n] of [k] at once (one celebration); false when
  /// there are not enough.
  Future<bool> redeemMany(ItemKind k, int n) async {
    if (n <= 0) return true;
    if (!k.available || balance < k.cost * n) return false;
    spent += k.cost * n;
    owned[k] = ownedOf(k) + n;
    await _save();
    notifyListeners();
    _gained(ItemGain({k: n}, cost: k.cost * n));
    return true;
  }

  /// Uses up [n] of [k]; false (and nothing used) when fewer are held.
  Future<bool> consumeMany(ItemKind k, int n) async {
    if (ownedOf(k) < n) return false;
    owned[k] = ownedOf(k) - n;
    used[k] = usedOf(k) + n;
    await _save();
    notifyListeners();
    return true;
  }

  /// Uses up one [k]; false when none is held.
  Future<bool> consume(ItemKind k) async {
    if (ownedOf(k) <= 0) return false;
    owned[k] = ownedOf(k) - 1;
    used[k] = usedOf(k) + 1;
    await _save();
    notifyListeners();
    return true;
  }

  /// Points given for something other than achievements (觀眾應援: one per
  /// NT\$10 of a viewer's donation); they add to the balance like the
  /// daily bonus.
  Future<void> addBonus(int points) async {
    if (points <= 0) return;
    bonus += points;
    await _save();
    notifyListeners();
  }

  /// Whether [text] is a gift code that can be redeemed here, and what it
  /// gives (shown before redeeming).
  Future<GrantCheck> checkGrant(String text) async {
    final GrantCode code;
    final List<int> sig;
    try {
      (code, sig) = GrantCode.decode(text);
    } on GrantCodeFormatException {
      return const GrantCheck(null, GrantProblem.malformed);
    }
    if (!await code.verify(sig, publicKeyHex: grantPublicKeyHex)) return GrantCheck(code, GrantProblem.forged);
    final me = playerId?.call();
    if (code.player != null && code.player!.toLowerCase() != me?.toLowerCase()) return GrantCheck(code, GrantProblem.notYours);
    if (code.expires != null && clock().isAfter(code.expires!)) return GrantCheck(code, GrantProblem.expired);
    if (grants.any((g) => g.id == code.idHex)) return GrantCheck(code, GrantProblem.used);
    return GrantCheck(code);
  }

  /// Redeems the gift code in [text]: its points go to the balance, with a
  /// celebration. Nothing changes when it cannot be redeemed.
  Future<GrantCheck> redeemGrant(String text) async {
    final c = await checkGrant(text);
    final code = c.code;
    if (!c.ok || code == null) return c;
    granted += code.amount;
    grants.add(GrantRecord(id: code.idHex, points: code.amount, at: clock(), note: code.note));
    await _save();
    notifyListeners();
    _gained(ItemGain(const {}, gift: true, points: code.amount, note: code.note));
    return c;
  }

  /// Dev mode: the points to spend, set by what counts as spent (earned
  /// points stay as achievements give them).
  Future<void> setBalance(int points) async {
    spent = earned + bonus + granted - points;
    await _save();
    notifyListeners();
  }

  /// Dev mode: undoes every trade (the points spent come back, nothing is
  /// counted as used, no item is held) and starts the day over as if the
  /// app were opened for the first time today: the top-up and the day's
  /// bonus come again, with their celebration.
  Future<void> resetTrades() async {
    spent = 0;
    used.clear();
    owned.clear();
    final today = dayOf(clock());
    final last = refilledDay;
    // Today's bonus is given again below, not twice.
    if (last != null && !today.isAfter(last)) bonus = math.max(0, bonus - dailyBonus);
    refilledDay = null;
    await refillIfDue();
  }

  /// Dev mode: how many [k] are held.
  Future<void> setOwned(ItemKind k, int n) async {
    owned[k] = n < 0 ? 0 : n;
    await _save();
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      await _file.parent.create(recursive: true);
      final text = const JsonEncoder.withIndent('  ').convert(withSignature({
        'spent': spent,
        'bonus': bonus,
        if (granted != 0) 'granted': granted,
        if (grants.isNotEmpty) 'grants': [for (final g in grants) g.toJson()],
        if (refilledDay != null) 'refilled_day': '${refilledDay!.year.toString().padLeft(4, '0')}-${refilledDay!.month.toString().padLeft(2, '0')}-${refilledDay!.day.toString().padLeft(2, '0')}',
        'owned': {for (final e in owned.entries) e.key.name: e.value},
        'used': {for (final e in used.entries) e.key.name: e.value},
      }, _purpose));
      // The file, then the same as its backup, each written whole first.
      for (final f in [_file, _backup]) {
        final tmp = File('${f.path}.tmp');
        await tmp.writeAsString(text, flush: true);
        await tmp.rename(f.path);
      }
      if (!_signedBefore()) await markSigned?.call();
    } catch (_) {}
  }

  @override
  void dispose() {
    _refillTimer?.cancel();
    _gains.close();
    points.removeListener(notifyListeners);
    super.dispose();
  }
}
