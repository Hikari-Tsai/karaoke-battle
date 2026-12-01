// Exchange rates to New Taiwan dollars, for YouTube Super Chats paid in
// other currencies (觀眾應援). Fetched from ExchangeRate-API's open access
// endpoint (no key; daily rates; attribution required: "Rates By Exchange
// Rate API") when first needed, kept in fx_twd.json in the data folder for
// 24 hours, then fetched again; an older copy is used when fetching fails.
// No fee is taken off: the amount the viewer paid, converted.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

const kFxSource = 'https://open.er-api.com/v6/latest/TWD';
const kFxMaxAge = Duration(hours: 24);

/// Rates as `1 TWD = rate × currency`, and when they were fetched.
typedef FxTable = ({Map<String, double> rates, DateTime fetchedAt});

class FxRates {
  FxRates(this.dataRoot, {Future<Map<String, double>> Function()? fetch, DateTime Function()? clock})
      : _fetch = fetch ?? _fetchOpenErApi,
        _clock = clock ?? DateTime.now;

  /// Where fx_twd.json is kept (null: in memory only).
  final String? dataRoot;
  final Future<Map<String, double>> Function() _fetch;
  final DateTime Function() _clock;
  FxTable? _table;
  Future<FxTable?>? _refreshing;

  File? get _file => dataRoot == null ? null : File(p.join(dataRoot!, 'fx_twd.json'));

  /// [amount] of [currency] (ISO 4217) in NT$, or null when no rate is known.
  Future<double?> toTwd(String currency, double amount) async {
    final c = currency.toUpperCase();
    if (c == 'TWD') return amount;
    final t = await table();
    final r = t?.rates[c];
    if (r == null || r <= 0) return null;
    return amount / r;
  }

  /// The rates: the kept ones while under 24 hours old, else fetched again
  /// (the old ones when that fails).
  Future<FxTable?> table() async {
    _table ??= await _load();
    final t = _table;
    if (t != null && _clock().difference(t.fetchedAt) < kFxMaxAge) return t;
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  Future<FxTable?> _refresh() async {
    try {
      final rates = await _fetch();
      if (rates.isEmpty) return _table;
      final t = (rates: rates, fetchedAt: _clock());
      _table = t;
      await _save(t);
      return t;
    } catch (_) {
      return _table;
    }
  }

  Future<FxTable?> _load() async {
    try {
      final f = _file;
      if (f == null || !await f.exists()) return null;
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      final at = DateTime.tryParse('${j['fetched_at']}');
      final rates = (j['rates'] as Map?)?.map((k, v) => MapEntry('$k', (v as num).toDouble()));
      if (at == null || rates == null) return null;
      return (rates: rates, fetchedAt: at);
    } catch (_) {
      return null;
    }
  }

  Future<void> _save(FxTable t) async {
    final f = _file;
    if (f == null) return;
    try {
      await f.parent.create(recursive: true);
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode({'source': kFxSource, 'fetched_at': t.fetchedAt.toUtc().toIso8601String(), 'rates': t.rates}), flush: true);
      await tmp.rename(f.path);
    } catch (_) {}
  }

  static Future<Map<String, double>> _fetchOpenErApi() async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final res = await (await c.getUrl(Uri.parse(kFxSource))).close().timeout(const Duration(seconds: 15));
      final j = jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
      if (j['result'] != 'success') throw HttpException('fx: ${j['result']}');
      return (j['rates'] as Map).map((k, v) => MapEntry('$k', (v as num).toDouble()));
    } finally {
      c.close();
    }
  }
}

/// Currency symbols YouTube shows (zh-TW), longest first; a three-letter
/// code before or after the number is read as it is.
const _symbols = <String, String>{
  'NT\$': 'TWD', 'US\$': 'USD', 'HK\$': 'HKD', 'CA\$': 'CAD', 'AU\$': 'AUD', 'NZ\$': 'NZD', 'MX\$': 'MXN', 'SG\$': 'SGD',
  'JP¥': 'JPY', 'CN¥': 'CNY', 'A\$': 'AUD', 'R\$': 'BRL', 'S\$': 'SGD', 'RM': 'MYR', 'Rp': 'IDR',
  '￥': 'JPY', '¥': 'JPY', '€': 'EUR', '£': 'GBP', '₩': 'KRW', '₹': 'INR', '₱': 'PHP', '฿': 'THB', '₫': 'VND',
  '₪': 'ILS', '₺': 'TRY', '₴': 'UAH', '₽': 'RUB', '\$': 'USD',
};

/// "US$1.99" → (USD, 1.99), "ARS 3,000.00" → (ARS, 3000), "NT$150.00" →
/// (TWD, 150); null when it cannot be read.
({String currency, double amount})? parseMoney(String text) {
  final s = text.replaceAll(' ', ' ').trim();
  double? num(String n) => double.tryParse(n.replaceAll(',', '').replaceAll(' ', ''));
  final code = RegExp(r'^([A-Z]{3})\s*([\d.,\s]+)$').firstMatch(s) ?? RegExp(r'^([\d.,\s]+?)\s*([A-Z]{3})$').firstMatch(s);
  if (code != null) {
    final first = code[1]!;
    final (c, n) = RegExp(r'^[A-Z]{3}$').hasMatch(first) ? (first, code[2]!) : (code[2]!, first);
    final a = num(n);
    return a == null ? null : (currency: c, amount: a);
  }
  for (final e in _symbols.entries) {
    if (s.startsWith(e.key)) {
      final a = num(s.substring(e.key.length));
      if (a != null) return (currency: e.value, amount: a);
    }
  }
  return null;
}
