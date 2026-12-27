import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'lineup.dart';

String _apiBaseUrl = '';

Future<void> initApiConfig() async {
  final config = jsonDecode(
    await rootBundle.loadString('assets/app_config.json'),
  );
  if (config is! Map<String, dynamic> || config['apiBaseUrl'] is! String) {
    throw const FormatException(
      'assets/app_config.json must contain a string apiBaseUrl.',
    );
  }
  _apiBaseUrl = (config['apiBaseUrl'] as String).trim().replaceAll(
    RegExp(r'/+$'),
    '',
  );
  if (_apiBaseUrl.isNotEmpty) {
    final uri = Uri.tryParse(_apiBaseUrl);
    final localHttpHost =
        uri != null && ['localhost', '127.0.0.1', '::1'].contains(uri.host);
    if (uri == null ||
        !uri.hasAuthority ||
        (uri.scheme != 'https' && !(uri.scheme == 'http' && localHttpHost))) {
      throw const FormatException(
        'apiBaseUrl must use HTTPS, except for localhost development.',
      );
    }
  }
}

// kode: nama, API-Football, Sportmonks, TheSportsDB
const leagues = {
  'PL': ('Premier League', 39, 8, '4328'),
  'PD': ('La Liga', 140, 564, '4335'),
  'SA': ('Serie A', 135, 384, '4332'),
  'BL1': ('Bundesliga', 78, 82, '4331'),
  'FL1': ('Ligue 1', 61, 301, '4334'),
};

enum St { upcoming, live, done, off }

class Game {
  Game(
    this.league,
    this.time,
    this.home,
    this.away,
    this.st, {
    this.hg,
    this.ag,
    this.afId,
    this.homeLogo,
    this.awayLogo,
    required this.source,
  });
  final String league, home, away, source;
  final DateTime time;
  St st;
  int? hg, ag, afId;
  String? homeLogo, awayLogo;
  String get key => '$league|${ymd(time)}|${norm(home)}|${norm(away)}';
}

String? _logoUrl(dynamic value) {
  if (value is! String) return null;
  final uri = Uri.tryParse(value);
  return uri != null && uri.scheme == 'https' && uri.hasAuthority
      ? value
      : null;
}

String? footballDataCrestUrl(dynamic value, String workerUrl) {
  final url = _logoUrl(value);
  if (url == null) return null;
  final uri = Uri.parse(url);
  final crestId = RegExp(r'^/(\d+)\.png$').firstMatch(uri.path);
  if (uri.host != 'crests.football-data.org' ||
      crestId == null ||
      workerUrl.isEmpty) {
    return url;
  }
  return Uri.parse(workerUrl)
      .resolve('/v1/crests/football-data/${crestId[1]}.png')
      .toString();
}

String? teamLogoUrl(dynamic value, String workerUrl) {
  final url = _logoUrl(value);
  if (url == null) return null;
  final uri = Uri.parse(url);
  final footballDataCrest =
      uri.host == 'crests.football-data.org' &&
      RegExp(r'^/\d{1,8}\.png$').hasMatch(uri.path);
  final apiFootballCrest =
      uri.host == 'media.api-sports.io' &&
      RegExp(
        r'^/football/teams/\d+\.(png|jpe?g|webp)$',
        caseSensitive: false,
      ).hasMatch(uri.path);
  final sportmonksCrest =
      uri.host == 'cdn.sportmonks.com' &&
      RegExp(
        r'^/images/soccer/teams/.+\.(png|jpe?g|webp)$',
        caseSensitive: false,
      ).hasMatch(uri.path);
  final sportsDbCrest =
      uri.host == 'www.thesportsdb.com' &&
      RegExp(
        r'^/images/media/team/badge/[a-zA-Z0-9_-]+\.png(?:/(?:small|medium|large))?$',
      ).hasMatch(uri.path);
  if (!footballDataCrest &&
      !apiFootballCrest &&
      !sportmonksCrest &&
      !sportsDbCrest) {
    return url;
  }
  return Uri.parse(workerUrl)
      .resolve('/v1/team-logo')
      .replace(queryParameters: {'url': url})
      .toString();
}

String ymd(DateTime d) =>
    '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

DateTime jakartaTime(DateTime instant) {
  final shifted = instant.toUtc().add(const Duration(hours: 7));
  return DateTime(
    shifted.year,
    shifted.month,
    shifted.day,
    shifted.hour,
    shifted.minute,
    shifted.second,
    shifted.millisecond,
    shifted.microsecond,
  );
}

DateTime jakartaNow() => jakartaTime(DateTime.now());

String norm(String s) {
  s = s.toLowerCase();
  const from = 'áàäâãéèëêíìïîóòöôõúùüûñç', to = 'aaaaaeeeeiiiiooooouuuunc';
  for (var i = 0; i < from.length; i++) {
    s = s.replaceAll(from[i], to[i]);
  }
  return s
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .split(' ')
      .where((w) => w.length > 2 && !['afc', 'club', 'calcio'].contains(w))
      .join(' ');
}

bool sameTeam(String a, String b) {
  final x = norm(a), y = norm(b);
  if (x == y) return true;
  // "manchester city" dan "manchester united" harus tetap berbeda
  const clash = ['city', 'united'];
  if (clash.any((c) => x.contains(c) != y.contains(c)) &&
      x.contains('manchester')) {
    return false;
  }
  return x
      .split(' ')
      .any(
        (w) =>
            w.length >= 4 &&
            y
                .split(' ')
                .any(
                  (v) => v.startsWith(w) || (v.length >= 4 && w.startsWith(v)),
                ),
      );
}

Future<dynamic> getJson(
  String endpoint, [
  Map<String, String>? queryParameters,
]) async {
  if (_apiBaseUrl.isEmpty) {
    throw 'Backend API belum dikonfigurasi. Isi apiBaseUrl di assets/app_config.json.';
  }
  final uri = Uri.parse('$_apiBaseUrl/')
      .resolve(endpoint)
      .replace(queryParameters: queryParameters);
  for (var attempt = 0; attempt < 2; attempt++) {
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 12));
      if (response.statusCode == 200) return jsonDecode(response.body);
      final error = jsonDecode(response.body);
      if (response.statusCode >= 500 && attempt == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
        continue;
      }
      throw error is Map && error['error'] is String
          ? error['error']
          : 'HTTP ${response.statusCode}';
    } on TimeoutException {
      if (attempt == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
        continue;
      }
      rethrow;
    }
  }
  throw 'Backend API tidak merespons.';
}

String? codeBy(dynamic id, int i) {
  for (final e in leagues.entries) {
    final v = [e.value.$2, e.value.$3, e.value.$4];
    if ('${v[i]}' == '$id') return e.key;
  }
  return null;
}

St status(String s) {
  if ([
    'FINISHED',
    'AWARDED',
    'FT',
    'AET',
    'PEN',
    'FT_PEN',
    'Match Finished',
  ].contains(s)) {
    return St.done;
  }
  if ([
        'IN_PLAY',
        'PAUSED',
        '1H',
        '2H',
        'HT',
        'ET',
        'BT',
        'P',
        'LIVE',
        'BREAK',
      ].contains(s) ||
      s.startsWith('INPLAY') ||
      s.startsWith('EXTRA')) {
    return St.live;
  }
  if ([
    'POSTPONED',
    'CANCELLED',
    'SUSPENDED',
    'PST',
    'CANC',
    'ABD',
  ].contains(s)) {
    return St.off;
  }
  return St.upcoming;
}

Future<List<Game>> apiFootball(DateTime day) async {
  final j = await getJson('v1/api-football/fixtures', {'date': ymd(day)});
  final err = j['errors'];
  if (err is Map && err.isNotEmpty) throw err.values.first;
  return [
    for (final m in j['response'])
      if (codeBy(m['league']['id'], 0) != null)
        Game(
          codeBy(m['league']['id'], 0)!,
          jakartaTime(DateTime.parse(m['fixture']['date'])),
          m['teams']['home']['name'],
          m['teams']['away']['name'],
          status(m['fixture']['status']['short']),
          hg: m['goals']['home'],
          ag: m['goals']['away'],
          afId: m['fixture']['id'],
          homeLogo: teamLogoUrl(m['teams']['home']['logo'], _apiBaseUrl),
          awayLogo: teamLogoUrl(m['teams']['away']['logo'], _apiBaseUrl),
          source: 'API-Football',
        ),
  ];
}

Future<List<Game>> footballData(DateTime from, DateTime to) async {
  final matches = <dynamic>[];
  var chunkFrom = addDays(from, -1);
  final lastDate = addDays(to, 1);
  while (!chunkFrom.isAfter(lastDate)) {
    var chunkTo = addDays(chunkFrom, 9);
    if (chunkTo.isAfter(lastDate)) chunkTo = lastDate;
    final j = await getJson('v1/football-data/matches', {
      'competitions': leagues.keys.join(','),
      'dateFrom': ymd(chunkFrom),
      'dateTo': ymd(chunkTo),
    });
    final response = j['matches'];
    if (response is! List) {
      throw const FormatException(
        'Football-Data returned an invalid matches response.',
      );
    }
    matches.addAll(response);
    chunkFrom = addDays(chunkTo, 1);
  }
  return [
    for (final m in matches)
      Game(
        m['competition']['code'],
        jakartaTime(DateTime.parse(m['utcDate'])),
        m['homeTeam']['shortName'] ?? m['homeTeam']['name'] ?? '?',
        m['awayTeam']['shortName'] ?? m['awayTeam']['name'] ?? '?',
        status(m['status']),
        hg: m['score']['fullTime']['home'],
        ag: m['score']['fullTime']['away'],
        homeLogo: teamLogoUrl(m['homeTeam']['crest'], _apiBaseUrl),
        awayLogo: teamLogoUrl(m['awayTeam']['crest'], _apiBaseUrl),
        source: 'Football-Data.org',
      ),
  ];
}

Future<List<Game>> sportmonks(DateTime from, DateTime to) async {
  final out = <Game>[];
  var chunkFrom = addDays(from, -1);
  while (!chunkFrom.isAfter(to)) {
    var chunkTo = addDays(chunkFrom, 9);
    if (chunkTo.isAfter(to)) chunkTo = to;
    var page = 1;
    while (page <= 20) {
      final j = await getJson('v1/sportmonks/fixtures', {
        'from': ymd(chunkFrom),
        'to': ymd(chunkTo),
        'page': '$page',
      });
      for (final m in j['data'] ?? []) {
        final code = codeBy(m['league_id'], 1);
        if (code == null) continue;
        dynamic participant(String side) => (m['participants'] as List)
            .firstWhere((p) => p['meta']['location'] == side);
        String team(String side) => participant(side)['name'];
        int? goals(String side) {
          for (final s in m['scores'] ?? []) {
            if (s['description'] == 'CURRENT' &&
                s['score']['participant'] == side) {
              return s['score']['goals'];
            }
          }
          return null;
        }

        out.add(
          Game(
            code,
            jakartaTime(
              DateTime.fromMillisecondsSinceEpoch(
                m['starting_at_timestamp'] * 1000,
                isUtc: true,
              ),
            ),
            team('home'),
            team('away'),
            status(m['state']?['developer_name'] ?? 'NS'),
            hg: goals('home'),
            ag: goals('away'),
            homeLogo: teamLogoUrl(
              participant('home')['image_path'],
              _apiBaseUrl,
            ),
            awayLogo: teamLogoUrl(
              participant('away')['image_path'],
              _apiBaseUrl,
            ),
            source: 'Sportmonks',
          ),
        );
      }
      if (j['pagination']?['has_more'] != true) break;
      if (page == 20) {
        throw const FormatException('Sportmonks pagination limit reached.');
      }
      page++;
    }
    chunkFrom = addDays(chunkTo, 1);
  }
  return out;
}

// Sumber pelengkap. Kunci gratis membatasi jumlah hasil.
DateTime sportsDbTimestampToJakarta(String value) {
  var text = value.trim();
  if (text.endsWith('+00:00')) {
    text = '${text.substring(0, text.length - 6)}Z';
  }
  final hasZone = RegExp(r'(?:Z|[+-]\d{2}:?\d{2})$').hasMatch(text);
  return jakartaTime(DateTime.parse(hasZone ? text : '${text}Z'));
}

Future<List<Game>> sportsDb(DateTime day) async {
  final j = await getJson('v1/sportsdb/events', {'date': ymd(day)});
  return [
    for (final m in j['events'] ?? [])
      if (codeBy(m['idLeague'], 2) != null && m['strTimestamp'] != null)
        Game(
          codeBy(m['idLeague'], 2)!,
          sportsDbTimestampToJakarta('${m['strTimestamp']}'),
          m['strHomeTeam'],
          m['strAwayTeam'],
          status(m['strStatus'] ?? 'NS'),
          hg: int.tryParse('${m['intHomeScore']}'),
          ag: int.tryParse('${m['intAwayScore']}'),
          homeLogo: teamLogoUrl(m['strHomeTeamBadge'], _apiBaseUrl),
          awayLogo: teamLogoUrl(m['strAwayTeamBadge'], _apiBaseUrl),
          source: 'TheSportsDB',
        ),
  ];
}

List<Game> mergeProviderGames(
  List<List<Game>> providerResults, {
  required DateTime from,
  required DateTime to,
}) {
  final all = <Game>[];
  for (final game in providerResults.expand((result) => result)) {
    final index = all.indexWhere(
      (existing) =>
          existing.league == game.league &&
          existing.time.difference(game.time).inMinutes.abs() <= 15 &&
          sameTeam(existing.home, game.home) &&
          sameTeam(existing.away, game.away),
    );
    if (index < 0) {
      all.add(game);
      continue;
    }

    // Provider ordering is intentional: the first provider is authoritative.
    // Fallbacks only fill missing fields. Scores and status remain owned by
    // the first available provider for this fixture and refresh from that
    // provider on the next fetch.
    final preferred = all[index];
    preferred.hg ??= game.hg;
    preferred.ag ??= game.ag;
    preferred.homeLogo ??= game.homeLogo;
    preferred.awayLogo ??= game.awayLogo;
  }
  final end = addDays(to, 1);
  all.removeWhere(
    (game) => game.time.isBefore(from) || !game.time.isBefore(end),
  );
  all.sort((a, b) => a.time.compareTo(b.time));
  return all;
}

class Result {
  Result(this.games, this.errors, {this.successfulSources = 0});
  final List<Game> games;
  final List<String> errors;
  final int successfulSources;
}

typedef FetchProgress = void Function(int completed, int total, String source);

final _cache = <String, (DateTime, Result)>{};

Duration _cacheTtl(Result result) {
  if (result.games.any((game) => game.st == St.live)) {
    return const Duration(seconds: 30);
  }
  if (result.games.any((game) => game.st == St.upcoming)) {
    return const Duration(minutes: 2);
  }
  return const Duration(minutes: 15);
}

Future<Result> fetchGames(
  DateTime from,
  DateTime to, {
  bool force = false,
  FetchProgress? onProgress,
}) async {
  if (_apiBaseUrl.isEmpty) {
    return Result(const [], [
      'Backend API belum dikonfigurasi. Isi apiBaseUrl di assets/app_config.json.',
    ]);
  }
  final k = '${ymd(from)}${ymd(to)}';
  final c = _cache[k];
  if (!force &&
      c != null &&
      DateTime.now().difference(c.$1) < _cacheTtl(c.$2)) {
    onProgress?.call(4, 4, 'cache');
    return c.$2;
  }
  final errors = <String>[];
  var successfulSources = 0;
  var completedSources = 0;
  const sourceCount = 4;
  Future<List<Game>> safe(String name, Future<List<Game>> Function() f) async {
    try {
      final games = await f();
      successfulSources++;
      return games;
    } catch (e) {
      // jangan tampilkan URL karena bisa memuat token
      errors.add('$name: ${e is String ? e : 'gagal terhubung'}');
      return [];
    } finally {
      onProgress?.call(++completedSources, sourceCount, name);
    }
  }

  // API-Football hanya untuk satu tanggal (hari ini bila rentang) agar hemat kuota
  final now = jakartaNow();
  final day = from == to ? from : DateTime(now.year, now.month, now.day);
  // Urutan = prioritas data
  final lists = await Future.wait([
    safe('API-Football', () => apiFootball(day)),
    safe('Football-Data', () => footballData(from, to)),
    safe('Sportmonks', () => sportmonks(from, to)),
    safe('TheSportsDB', () => sportsDb(day)),
  ]);
  final all = mergeProviderGames(lists, from: from, to: to);
  final res = Result(all, errors, successfulSources: successfulSources);
  if (errors.isEmpty || successfulSources > 0) {
    final cutoff = DateTime.now().subtract(const Duration(hours: 1));
    _cache.removeWhere((_, entry) => entry.$1.isBefore(cutoff));
    _cache[k] = (DateTime.now(), res);
    while (_cache.length > 32) {
      _cache.remove(_cache.keys.first);
    }
  }
  return res;
}

Future<Map<String, dynamic>?> detail(int id) async {
  final j = await getJson('v1/api-football/fixtures', {'id': '$id'});
  final l = j['response'] as List;
  return l.isEmpty ? null : l.first;
}

Future<Map<String, dynamic>?> matchDetail(
  Game game, {
  http.Client? client,
}) async {
  Map<String, dynamic>? preferred;
  if (game.afId != null) {
    try {
      final data = await detail(game.afId!);
      if (data != null && _detailHasContent(data)) {
        preferred = data;
        if (_detailHasAllSections(data)) {
          return mergeMatchDetailData(
            preferred: data,
            preferredSource: 'API-Football',
          );
        }
      }
    } catch (_) {
      // Free public sources below can still provide a useful match report.
    }
  }

  final alternatives = await Future.wait([
    _sportsDbMatchDetail(game, client),
    _espnMatchDetail(game, client),
  ]);
  final candidates = [
    ('TheSportsDB', alternatives[0]),
    ('ESPN', alternatives[1]),
  ]..sort((a, b) => _detailScore(b.$2).compareTo(_detailScore(a.$2)));
  for (final (source, data) in candidates) {
    if (data != null && _detailHasContent(data)) {
      return mergeMatchDetailData(
        preferred: preferred,
        preferredSource: preferred == null ? null : 'API-Football',
        fallback: data,
        fallbackSource: source,
      );
    }
  }
  return preferred == null
      ? null
      : mergeMatchDetailData(
          preferred: preferred,
          preferredSource: 'API-Football',
        );
}

bool _detailHasAllSections(Map<String, dynamic> value) =>
    (value['events'] as List?)?.isNotEmpty == true &&
    (value['statistics'] as List?)?.any(
          (team) => (team['statistics'] as List?)?.isNotEmpty == true,
        ) ==
        true &&
    (value['lineups'] as List?)?.any(
          (team) =>
              (team['startXI'] as List?)?.isNotEmpty == true ||
              (team['substitutes'] as List?)?.isNotEmpty == true,
        ) ==
        true;

Map<String, dynamic> mergeMatchDetailData({
  required Map<String, dynamic>? preferred,
  required String? preferredSource,
  Map<String, dynamic>? fallback,
  String? fallbackSource,
}) {
  final merged = <String, dynamic>{...?preferred, ...?fallback};
  if (preferred != null) {
    for (final field in const ['matchStatus', 'fixture', 'goals', 'score']) {
      if (preferred[field] != null) merged[field] = preferred[field];
    }
  }
  final provenance = <String, String>{};
  for (final field in const ['events', 'statistics', 'lineups']) {
    final preferredData = preferred?[field];
    final fallbackData = fallback?[field];
    final preferredHasData = preferredData is List && preferredData.isNotEmpty;
    final fallbackHasData = fallbackData is List && fallbackData.isNotEmpty;
    if (preferredHasData) {
      merged[field] = preferredData;
      if (preferredSource != null) provenance[field] = preferredSource;
    } else if (fallbackHasData) {
      merged[field] = fallbackData;
      if (fallbackSource != null) provenance[field] = fallbackSource;
    }
  }
  final selectedSources = <String>[
    if (preferredSource != null && provenance.containsValue(preferredSource))
      preferredSource,
    if (fallbackSource != null && provenance.containsValue(fallbackSource))
      fallbackSource,
  ];
  final hasPreferredData = provenance.values.contains(preferredSource);
  merged['_source'] = selectedSources.join(' + ');
  merged['_confidence'] = hasPreferredData && selectedSources.length > 1
      ? 'campuran; data utama dipertahankan'
      : hasPreferredData
      ? 'utama'
      : 'pelengkap publik';
  merged['_provenance'] = provenance;
  merged['lineups'] = normalizeLineupTeams(
    merged['lineups'],
    source: provenance['lineups'],
  );
  merged['_verifiedAt'] = DateTime.now().toIso8601String();
  return merged;
}

bool _detailHasContent(Map<String, dynamic> value) {
  if ((value['events'] as List?)?.isNotEmpty == true) return true;
  final statistics = value['statistics'] as List? ?? const [];
  if (statistics.any(
    (team) => (team['statistics'] as List?)?.isNotEmpty == true,
  )) {
    return true;
  }
  final lineups = value['lineups'] as List? ?? const [];
  return lineups.any(
    (team) =>
        (team['startXI'] as List?)?.isNotEmpty == true ||
        (team['substitutes'] as List?)?.isNotEmpty == true,
  );
}

int _detailScore(Map<String, dynamic>? value) {
  if (value == null) return 0;
  final statistics = value['statistics'] as List? ?? const [];
  final lineups = value['lineups'] as List? ?? const [];
  return ((value['events'] as List?)?.length ?? 0) +
      statistics.fold<int>(
        0,
        (total, team) =>
            total + ((team['statistics'] as List?)?.length ?? 0) * 2,
      ) +
      lineups.fold<int>(
            0,
            (total, team) =>
                total +
                (team['startXI'] as List? ?? const []).length +
                (team['substitutes'] as List? ?? const []).length,
          ) *
          3;
}

Future<dynamic> _publicJson(String url, [http.Client? client]) async {
  final uri = Uri.parse(url);
  final request = client == null
      ? http.get(uri, headers: const {'Accept': 'application/json'})
      : client.get(uri, headers: const {'Accept': 'application/json'});
  final response = await request.timeout(const Duration(seconds: 9));
  if (response.statusCode != 200) {
    throw 'Public match source returned HTTP ${response.statusCode}.';
  }
  return jsonDecode(response.body);
}

String _string(dynamic value) => value == null ? '' : '$value'.trim();

List<String> _detailParts(dynamic value) =>
    _string(value)
        .split(RegExp(r'[;\n]+'))
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty && part != 'null')
        .toList();

Map<String, dynamic> _eventItem(String type, String team, String description) {
  final minute = RegExp(r"(\d{1,3})(?:\+\d+)?'").firstMatch(description);
  return {
    'type': type,
    'time': {'elapsed': minute?.group(1) ?? '-'},
    'team': {'name': team},
    'player': {'name': description},
    'detail': description,
    'assist': {'name': null},
  };
}

Future<Map<String, dynamic>?> _sportsDbMatchDetail(
  Game game,
  http.Client? client,
) async {
  try {
    final response = await _publicJson(
      'https://www.thesportsdb.com/api/v1/json/123/eventsday.php'
      '?d=${ymd(game.time)}&s=Soccer',
      client,
    );
    final events = response['events'] as List? ?? const [];
    dynamic match;
    for (final event in events) {
      if (sameTeam(_string(event['strHomeTeam']), game.home) &&
          sameTeam(_string(event['strAwayTeam']), game.away)) {
        match = event;
        break;
      }
    }
    if (match == null) return null;

    final normalizedEvents = <Map<String, dynamic>>[];
    void add(String field, String type, String team) {
      for (final detail in _detailParts(match[field])) {
        normalizedEvents.add(_eventItem(type, team, detail));
      }
    }

    add('strHomeGoalDetails', 'Goal', game.home);
    add('strAwayGoalDetails', 'Goal', game.away);
    add('strHomeYellowCards', 'Card', game.home);
    add('strAwayYellowCards', 'Card', game.away);
    add('strHomeRedCards', 'Card', game.home);
    add('strAwayRedCards', 'Card', game.away);
    add('strHomeSubstitutions', 'subst', game.home);
    add('strAwaySubstitutions', 'subst', game.away);
    normalizedEvents.sort((a, b) => _elapsed(a).compareTo(_elapsed(b)));

    final statTypes = <(String, String)>[
      ('intShots', 'Shots'),
      ('intShotsOnTarget', 'Shots on target'),
      ('intFouls', 'Fouls'),
      ('intCorners', 'Corners'),
      ('intOffsides', 'Offsides'),
      ('intYellowCards', 'Yellow cards'),
      ('intRedCards', 'Red cards'),
      ('intPossession', 'Possession'),
    ];
    final statistics = [
      for (final side in ['Home', 'Away'])
        {
          'team': {'name': side == 'Home' ? game.home : game.away},
          'statistics': [
            for (final (field, label) in statTypes)
              if (_string(match['$side$field']).isNotEmpty)
                {'type': label, 'value': match['$side$field']},
          ],
        },
    ];
    Map<String, dynamic> lineup(String side, String team) => {
      'team': {'name': team},
      'formation': _string(match['str${side}Formation']),
      'startXI': [
        for (final player in _detailParts(match['str${side}Lineup']))
          {
            'player': {'number': '', 'name': player},
          },
      ],
      'substitutes': [
        for (final player in _detailParts(match['str${side}Substitutions']))
          {
            'player': {'name': player},
          },
      ],
    };
    final lineups = [lineup('Home', game.home), lineup('Away', game.away)]
        .where(
          (value) =>
              (value['startXI'] as List).isNotEmpty ||
              (value['substitutes'] as List).isNotEmpty,
        )
        .toList();
    return {
      'events': normalizedEvents,
      'statistics': statistics,
      'lineups': lineups,
      'matchStatus': match['strStatus'] ?? '',
    };
  } catch (_) {
    return null;
  }
}

int _elapsed(Map<String, dynamic> event) =>
    int.tryParse(_string(event['time']?['elapsed'])) ?? 999;

const _espnLeagues = {
  'PL': 'eng.1',
  'PD': 'esp.1',
  'SA': 'ita.1',
  'BL1': 'ger.1',
  'FL1': 'fra.1',
};

Future<Map<String, dynamic>?> _espnMatchDetail(
  Game game,
  http.Client? client,
) async {
  final league = _espnLeagues[game.league];
  if (league == null) return null;
  try {
    final days = [game.time, addDays(game.time, -1), addDays(game.time, 1)];
    dynamic event;
    for (final day in days) {
      final response = await _publicJson(
        'https://site.api.espn.com/apis/site/v2/sports/soccer/$league/'
        'scoreboard?dates=${ymd(day).replaceAll('-', '')}',
        client,
      );
      for (final candidate in response['events'] as List? ?? const []) {
        final competitors =
            candidate['competitions']?[0]?['competitors'] as List? ?? const [];
        final home = competitors
            .where((team) => team['homeAway'] == 'home')
            .firstOrNull;
        final away = competitors
            .where((team) => team['homeAway'] == 'away')
            .firstOrNull;
        if (home != null &&
            away != null &&
            sameTeam(_string(home['team']?['displayName']), game.home) &&
            sameTeam(_string(away['team']?['displayName']), game.away)) {
          event = candidate;
          break;
        }
      }
      if (event != null) break;
    }
    if (event == null) return null;

    final summary = await _publicJson(
      'https://site.api.espn.com/apis/site/v2/sports/soccer/$league/'
      'summary?event=${event['id']}',
      client,
    );
    final plays =
        summary['keyEvents'] as List? ?? summary['plays'] as List? ?? const [];
    final normalizedEvents = <Map<String, dynamic>>[];
    for (final play in plays) {
      final description = _string(
        play['text'] ?? play['shortText'] ?? play['type']?['text'],
      );
      if (description.isEmpty) continue;
      final typeText = _string(play['type']?['text']).toLowerCase();
      final category = typeText.contains('goal')
          ? 'Goal'
          : (typeText.contains('card')
                ? 'Card'
                : (typeText.contains('sub') ? 'subst' : 'Timeline'));
      final team = _string(play['team']?['displayName']);
      final item = _eventItem(category, team, description);
      final displayTime = _string(play['clock']?['displayValue'])
          .replaceAll("'", '');
      if (displayTime.isNotEmpty) item['time']['elapsed'] = displayTime;
      final participants = play['participants'] as List? ?? const [];
      String participantName(dynamic value) => _string(
        value is Map
            ? (value['athlete']?['displayName'] ?? value['displayName'])
            : null,
      );
      String participantRole(dynamic value) => _string(
        value is Map ? (value['type']?['text'] ?? value['role']) : null,
      ).toLowerCase();
      final assists = participants.where(
        (value) => participantRole(value).contains('assist'),
      );
      final outgoing = participants.where(
        (value) => participantRole(value).contains('out'),
      );
      final incoming = participants.where(
        (value) => participantRole(value).contains('in'),
      );
      if (category == 'subst' && outgoing.isNotEmpty && incoming.isNotEmpty) {
        item['player']['name'] = participantName(outgoing.first);
        item['assist']['name'] = participantName(incoming.first);
      } else {
        item['player']['name'] = participants.isEmpty
            ? description
            : participantName(participants.first).isEmpty
            ? description
            : participantName(participants.first);
        if (assists.isNotEmpty) {
          item['assist']['name'] = participantName(assists.first);
        }
      }
      item['eventType'] = typeText;
      normalizedEvents.add(item);
    }

    final teams = summary['boxscore']?['teams'] as List? ?? const [];
    final statistics = [
      for (final team in teams)
        {
          'team': {
            'name': team['team']?['displayName'] ?? team['team']?['name'] ?? '',
          },
          'statistics': [
            for (final stat in team['statistics'] as List? ?? const [])
              {
                'type': stat['label'] ?? stat['name'],
                'value': stat['displayValue'],
              },
          ],
        },
    ];
    final lineups = <Map<String, dynamic>>[];
    for (final team in summary['rosters'] as List? ?? const []) {
      final starters = <Map<String, dynamic>>[];
      final substitutes = <Map<String, dynamic>>[];
      for (final athlete in team['roster'] as List? ?? const []) {
        final player = {
          'player': {
            'id': athlete['athlete']?['id'],
            'number': athlete['jersey'] ?? '',
            'name': athlete['athlete']?['displayName'] ?? '?',
            'position':
                athlete['position']?['displayName'] ??
                athlete['position']?['abbreviation'] ??
                athlete['athlete']?['position']?['displayName'] ??
                '',
            'photo': athlete['athlete']?['headshot']?['href'] ?? '',
            if (athlete['grid'] != null) 'grid': athlete['grid'],
            if (athlete['coordinates'] != null)
              'coordinates': athlete['coordinates'],
          },
        };
        (athlete['starter'] == true ? starters : substitutes).add(player);
      }
      lineups.add({
        'team': {
          'name': team['team']?['displayName'] ?? '?',
          'logo':
              team['team']?['logos']?[0]?['href'] ??
              team['team']?['logo'] ??
              '',
        },
        'formation': team['formation'] ?? '',
        'startXI': starters,
        'substitutes': substitutes,
      });
    }
    return {
      'events': normalizedEvents,
      'statistics': statistics,
      'lineups': lineups,
      'matchStatus':
          event['status']?['type']?['name'] ??
          event['status']?['type']?['detail'] ??
          '',
    };
  } catch (_) {
    return null;
  }
}
