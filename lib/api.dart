import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'lineup.dart';
import 'match_cache.dart';

String _apiBaseUrl = '';
final _inFlightJson = <String, Future<dynamic>>{};
DateTime? _backendCooldownUntil;
final _publicJsonCache = <String, (DateTime, dynamic)>{};
final _publicJsonInFlight = <String, Future<dynamic>>{};

dynamic _decodeJsonPayload(String body) => jsonDecode(body);

const _espnLeagues = {
  'PL': 'eng.1',
  'PD': 'esp.1',
  'SA': 'ita.1',
  'BL1': 'ger.1',
  'FL1': 'fra.1',
};
const _sportsDbLeagueIds = {
  'PL': '4328',
  'PD': '4335',
  'SA': '4332',
  'BL1': '4331',
  'FL1': '4334',
};

Duration _retryAfterDuration(String? value, {int fallbackSeconds = 60}) {
  final seconds = int.tryParse(value ?? '');
  final date = value == null ? null : DateTime.tryParse(value);
  final resolved =
      seconds ??
      (date == null
          ? fallbackSeconds
          : date.difference(DateTime.now()).inSeconds);
  return Duration(seconds: resolved.clamp(1, 3600));
}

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
    this.sources = const [],
    required this.source,
  });
  final String league, home, away, source;
  final DateTime time;
  St st;
  int? hg, ag, afId;
  String? homeLogo, awayLogo;
  List<String> sources;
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

DateTime? parseProviderTime(dynamic value) {
  if (value is! String || value.trim().isEmpty) return null;
  final parsed = DateTime.tryParse(value.trim());
  return parsed == null ? null : jakartaTime(parsed);
}

DateTime? _parseEpochSeconds(dynamic value) {
  final seconds = int.tryParse('$value');
  if (seconds == null || seconds <= 0) return null;
  return jakartaTime(
    DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true),
  );
}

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
  http.Client? client,
]) {
  if (_apiBaseUrl.isEmpty) {
    return Future<dynamic>.error(
      'Backend API belum dikonfigurasi. Isi apiBaseUrl di assets/app_config.json.',
    );
  }
  final uri = Uri.parse('$_apiBaseUrl/')
      .resolve(endpoint)
      .replace(queryParameters: queryParameters);
  final remainingCooldown = _backendCooldownUntil?.difference(DateTime.now());
  if (remainingCooldown != null && remainingCooldown > Duration.zero) {
    return Future<dynamic>.error(
      'Backend membatasi permintaan sementara. Coba lagi dalam ${remainingCooldown.inSeconds.clamp(1, 3600)} detik.',
    );
  }
  final key = uri.toString();
  final pending = _inFlightJson[key];
  if (pending != null) return pending;
  final operation = _sendJson(uri, client: client);
  _inFlightJson[key] = operation;
  return operation.whenComplete(() {
    if (identical(_inFlightJson[key], operation)) _inFlightJson.remove(key);
  });
}

Future<dynamic> _sendJson(Uri uri, {http.Client? client}) async {
  final response = await (client?.get(uri) ?? http.get(uri)).timeout(
    const Duration(seconds: 35),
  );
  if (response.statusCode == 429) {
    final duration = _retryAfterDuration(response.headers['retry-after']);
    _backendCooldownUntil = DateTime.now().add(duration);
    throw 'Permintaan terlalu sering. Coba lagi dalam ${duration.inSeconds} detik.';
  }
  dynamic payload;
  try {
    final body = response.body;
    // Large historical responses can block the first interactive frames on
    // entry-level phones. Decode them off the UI isolate; keep small payloads
    // on the fast path to avoid spawning an isolate for every routine request.
    payload = body.length >= 32 * 1024
        ? await compute(_decodeJsonPayload, body)
        : jsonDecode(body);
  } on FormatException {
    payload = null;
  }
  if (response.statusCode == 200) {
    if (payload == null) {
      throw const FormatException('Backend returned invalid JSON.');
    }
    return payload;
  }
  final message = payload is Map && payload['error'] is String
      ? payload['error'] as String
      : 'HTTP ${response.statusCode}';
  throw message;
}

Future<dynamic> _getOpenFeedJson(
  Uri uri, {
  required Duration cacheFor,
  http.Client? client,
}) async {
  if (!const {'site.api.espn.com', 'www.thesportsdb.com'}.contains(uri.host)) {
    throw const FormatException('Untrusted open match data host.');
  }
  final key = uri.toString();
  final cached = _publicJsonCache[key];
  if (cached != null && DateTime.now().difference(cached.$1) < cacheFor) {
    return cached.$2;
  }
  final pending = _publicJsonInFlight[key];
  if (pending != null) return pending;

  final operation = () async {
    final request =
        client?.get(uri, headers: const {'Accept': 'application/json'}) ??
        http.get(uri, headers: const {'Accept': 'application/json'});
    final response = await request.timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw StateError(
        'Open match source returned HTTP ${response.statusCode}.',
      );
    }
    final payload = jsonDecode(response.body);
    _publicJsonCache[key] = (DateTime.now(), payload);
    while (_publicJsonCache.length > 64) {
      _publicJsonCache.remove(_publicJsonCache.keys.first);
    }
    return payload;
  }();
  _publicJsonInFlight[key] = operation;
  try {
    return await operation;
  } finally {
    if (identical(_publicJsonInFlight[key], operation)) {
      _publicJsonInFlight.remove(key);
    }
  }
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
  return _apiFootballGames(j);
}

Future<List<Game>> apiFootballRange(DateTime from, DateTime to) async {
  final leagueResults = await Future.wait(
    leagues.entries.map((league) async {
      final games = <Game>[];
      var page = 1;
      while (page <= 100) {
        final payload = await getJson('v1/api-football/fixtures', {
          'from': ymd(from),
          'to': ymd(to),
          'league': '${league.value.$2}',
          'page': '$page',
        });
        games.addAll(_apiFootballGames(payload));
        final total = int.tryParse('${payload['paging']?['total'] ?? 1}') ?? 1;
        if (page >= total) break;
        if (page == 100) {
          throw const FormatException('API-Football pagination limit reached.');
        }
        page++;
      }
      return games;
    }),
  );
  return leagueResults.expand((games) => games).toList();
}

List<Game> _apiFootballGames(dynamic j) {
  final err = j['errors'];
  if (err is Map && err.isNotEmpty) throw err.values.first;
  final response = j['response'];
  if (response is! List) {
    throw const FormatException('API-Football returned invalid fixtures.');
  }
  final games = <Game>[];
  for (final m in response) {
    if (m is! Map) continue;
    final leagueCode = codeBy(m['league']?['id'], 0);
    final kickoff = parseProviderTime(m['fixture']?['date']);
    if (leagueCode == null || kickoff == null) continue;
    final home = m['teams']?['home'];
    final away = m['teams']?['away'];
    if (home?['name'] == null || away?['name'] == null) continue;
    games.add(
      Game(
        leagueCode,
        kickoff,
        '${home['name']}',
        '${away['name']}',
        status('${m['fixture']?['status']?['short'] ?? ''}'),
        hg: m['goals']?['home'] as int?,
        ag: m['goals']?['away'] as int?,
        afId: m['fixture']?['id'] as int?,
        homeLogo: teamLogoUrl(home['logo'], _apiBaseUrl),
        awayLogo: teamLogoUrl(away['logo'], _apiBaseUrl),
        source: 'API-Football',
      ),
    );
  }
  return games;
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
  final games = <Game>[];
  for (final m in matches) {
    if (m is! Map) continue;
    final code = '${m['competition']?['code'] ?? ''}';
    final kickoff = parseProviderTime(m['utcDate']);
    final home = m['homeTeam'];
    final away = m['awayTeam'];
    if (!leagues.containsKey(code) ||
        kickoff == null ||
        home == null ||
        away == null) {
      continue;
    }
    games.add(
      Game(
        code,
        kickoff,
        '${home['shortName'] ?? home['name'] ?? '?'}',
        '${away['shortName'] ?? away['name'] ?? '?'}',
        status('${m['status'] ?? ''}'),
        hg: m['score']?['fullTime']?['home'] as int?,
        ag: m['score']?['fullTime']?['away'] as int?,
        homeLogo: teamLogoUrl(home['crest'], _apiBaseUrl),
        awayLogo: teamLogoUrl(away['crest'], _apiBaseUrl),
        source: 'Football-Data.org',
      ),
    );
  }
  return games;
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
      final rows = j['data'];
      if (rows is! List) {
        throw const FormatException('Sportmonks returned invalid fixtures.');
      }
      for (final m in rows) {
        if (m is! Map) continue;
        final code = codeBy(m['league_id'], 1);
        final kickoff = _parseEpochSeconds(m['starting_at_timestamp']);
        final participants = m['participants'] as List? ?? const [];
        dynamic participant(String side) {
          for (final item in participants) {
            if (item is Map && item['meta']?['location'] == side) return item;
          }
          return null;
        }

        final home = participant('home');
        final away = participant('away');
        if (code == null ||
            kickoff == null ||
            home?['name'] == null ||
            away?['name'] == null) {
          continue;
        }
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
            kickoff,
            '${home['name']}',
            '${away['name']}',
            status(m['state']?['developer_name'] ?? 'NS'),
            hg: goals('home'),
            ag: goals('away'),
            homeLogo: teamLogoUrl(home['image_path'], _apiBaseUrl),
            awayLogo: teamLogoUrl(away['image_path'], _apiBaseUrl),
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

DateTime? _trySportsDbTimestamp(dynamic value) {
  if (value is! String || value.trim().isEmpty) return null;
  var text = value.trim();
  if (text.endsWith('+00:00')) {
    text = '${text.substring(0, text.length - 6)}Z';
  }
  final hasZone = RegExp(r'(?:Z|[+-]\d{2}:?\d{2})$').hasMatch(text);
  final parsed = DateTime.tryParse(hasZone ? text : '${text}Z');
  return parsed == null ? null : jakartaTime(parsed);
}

Future<List<Game>> sportsDb(DateTime day) async {
  final j = await getJson('v1/sportsdb/events', {'date': ymd(day)});
  return _sportsDbGames(j);
}

List<Game> _sportsDbGames(dynamic j) {
  final events = j['events'];
  if (events != null && events is! List) {
    throw const FormatException('TheSportsDB returned invalid events.');
  }
  final games = <Game>[];
  for (final m in events as List? ?? const []) {
    if (m is! Map) continue;
    final code = codeBy(m['idLeague'], 2);
    final kickoff = _trySportsDbTimestamp(m['strTimestamp']);
    final home = m['strHomeTeam'];
    final away = m['strAwayTeam'];
    if (code == null || kickoff == null || home == null || away == null) {
      continue;
    }
    games.add(
      Game(
        code,
        kickoff,
        '$home',
        '$away',
        status('${m['strStatus'] ?? 'NS'}'),
        hg: int.tryParse('${m['intHomeScore']}'),
        ag: int.tryParse('${m['intAwayScore']}'),
        homeLogo: teamLogoUrl(m['strHomeTeamBadge'], _apiBaseUrl),
        awayLogo: teamLogoUrl(m['strAwayTeamBadge'], _apiBaseUrl),
        source: 'TheSportsDB',
      ),
    );
  }
  return games;
}

Future<List<Game>> openSportsDbRange(
  DateTime from,
  DateTime to, {
  http.Client? client,
}) async {
  final requests = <Future<List<Game>?>>[];
  final daySpan = to.difference(from).inDays;
  if (daySpan <= 6) {
    for (var offset = 0; offset <= daySpan; offset++) {
      final date = addDays(from, offset);
      final uri = Uri.https(
        'www.thesportsdb.com',
        '/api/v1/json/123/eventsday.php',
        {'d': ymd(date), 's': 'Soccer'},
      );
      requests.add(_openSportsDbRequest(uri, client: client));
    }
  } else {
    final firstSeason = _footballSeasonStartYear(from);
    final lastSeason = _footballSeasonStartYear(to);
    for (var year = firstSeason; year <= lastSeason; year++) {
      final season = '$year-${year + 1}';
      for (final entry in _sportsDbLeagueIds.entries) {
        final uri = Uri.https(
          'www.thesportsdb.com',
          '/api/v1/json/123/eventsseason.php',
          {'id': entry.value, 's': season},
        );
        requests.add(_openSportsDbRequest(uri, client: client));
      }
    }
  }

  final results = await Future.wait(requests);
  if (results.isNotEmpty && results.every((result) => result == null)) {
    throw const FormatException('TheSportsDB schedule is unavailable.');
  }
  return results
      .expand((games) => games ?? const <Game>[])
      .where((game) => _insideMatchRange(game, from, to))
      .toList();
}

Future<List<Game>?> _openSportsDbRequest(Uri uri, {http.Client? client}) async {
  try {
    final payload = await _getOpenFeedJson(
      uri,
      cacheFor: const Duration(minutes: 10),
      client: client,
    );
    return _sportsDbGames(payload);
  } catch (_) {
    return null;
  }
}

int _footballSeasonStartYear(DateTime date) =>
    date.month >= 7 ? date.year : date.year - 1;

Future<List<Game>> openEspnRange(
  DateTime from,
  DateTime to, {
  http.Client? client,
}) async {
  final requests = <Future<List<Game>?>>[];
  for (var year = from.year; year <= to.year; year++) {
    for (final entry in _espnLeagues.entries) {
      final dateParameter = from == to
          ? ymd(from).replaceAll('-', '')
          : '$year';
      final uri = Uri.https(
        'site.api.espn.com',
        '/apis/site/v2/sports/soccer/${entry.value}/scoreboard',
        {'dates': dateParameter, 'limit': '500'},
      );
      requests.add(_openEspnRequest(uri, entry.key, client: client));
    }
  }
  final results = await Future.wait(requests);
  if (results.isNotEmpty && results.every((games) => games == null)) {
    throw const FormatException('ESPN schedule is unavailable.');
  }
  return results
      .expand((games) => games ?? const <Game>[])
      .where((game) => _insideMatchRange(game, from, to))
      .toList();
}

bool _insideMatchRange(Game game, DateTime from, DateTime to) {
  final day = DateTime(game.time.year, game.time.month, game.time.day);
  final first = DateTime(from.year, from.month, from.day);
  final last = DateTime(to.year, to.month, to.day);
  return !day.isBefore(first) && !day.isAfter(last);
}

Future<List<Game>?> _openEspnRequest(
  Uri uri,
  String league, {
  http.Client? client,
}) async {
  try {
    final payload = await _getOpenFeedJson(
      uri,
      cacheFor: const Duration(minutes: 2),
      client: client,
    );
    return _espnGames(payload, league);
  } catch (_) {
    return null;
  }
}

List<Game> _espnGames(dynamic payload, String league) {
  final events = payload is Map ? payload['events'] : null;
  if (events is! List) {
    throw const FormatException('ESPN returned invalid scoreboard data.');
  }
  final games = <Game>[];
  for (final event in events) {
    if (event is! Map) continue;
    final competitions = event['competitions'] as List? ?? const [];
    if (competitions.isEmpty) continue;
    final competition = competitions.first;
    if (competition is! Map) continue;
    final competitors = competition['competitors'] as List? ?? const [];
    Map? home;
    Map? away;
    for (final competitor in competitors) {
      if (competitor is! Map) continue;
      if (competitor['homeAway'] == 'home') home = competitor;
      if (competitor['homeAway'] == 'away') away = competitor;
    }
    final kickoff = parseProviderTime(event['date'] ?? competition['date']);
    final homeTeam = home?['team'];
    final awayTeam = away?['team'];
    if (kickoff == null ||
        home == null ||
        away == null ||
        homeTeam is! Map ||
        awayTeam is! Map ||
        homeTeam['displayName'] == null ||
        awayTeam['displayName'] == null) {
      continue;
    }
    final type = competition['status']?['type'];
    final rawState = '${type is Map ? type['state'] ?? '' : ''}'.toLowerCase();
    final matchStatus = type is Map && type['completed'] == true
        ? 'FINISHED'
        : rawState == 'in'
        ? 'LIVE'
        : rawState == 'post'
        ? 'FINISHED'
        : 'SCHEDULED';
    games.add(
      Game(
        league,
        kickoff,
        '${homeTeam['displayName']}',
        '${awayTeam['displayName']}',
        status(matchStatus),
        hg: int.tryParse('${home['score'] ?? ''}'),
        ag: int.tryParse('${away['score'] ?? ''}'),
        homeLogo: teamLogoUrl(homeTeam['logo'], _apiBaseUrl),
        awayLogo: teamLogoUrl(awayTeam['logo'], _apiBaseUrl),
        source: 'ESPN',
      ),
    );
  }
  return games;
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
    preferred.sources = {
      ...preferred.sources,
      if (preferred.sources.isEmpty) preferred.source,
      ...(game.sources.isEmpty ? [game.source] : game.sources),
    }.toList();
  }
  final end = addDays(to, 1);
  all.removeWhere(
    (game) => game.time.isBefore(from) || !game.time.isBefore(end),
  );
  all.sort((a, b) => b.time.compareTo(a.time));
  return all;
}

class Result {
  Result(
    this.games,
    this.errors, {
    this.successfulSources = 0,
    this.availableSources = const [],
    this.syncedAt,
    this.cacheState,
  });
  final List<Game> games;
  final List<String> errors;
  final int successfulSources;
  final List<String> availableSources;
  final DateTime? syncedAt;
  final String? cacheState;
}

typedef FetchProgress = void Function(int completed, int total, String source);

final _cache = <String, (DateTime, Result)>{};
final _networkFetches = <String, Future<Result>>{};
final _matchCacheFuture = MatchCache.open();
final _matchUpdates = StreamController<MatchUpdate>.broadcast();

class MatchUpdate {
  const MatchUpdate(this.key, this.result);
  final String key;
  final Result result;
}

Stream<MatchUpdate> get matchUpdates => _matchUpdates.stream;

class MatchFeedWatch {
  MatchFeedWatch._(this._from, this._to) {
    unawaited(_connect());
  }

  final DateTime _from;
  final DateTime _to;
  http.Client? _client;
  StreamSubscription<String>? _subscription;
  Timer? _retry;
  bool _closed = false;
  bool _unsupported = false;

  Future<void> _connect() async {
    if (_closed || _apiBaseUrl.isEmpty) return;
    if (_to.difference(_from).inDays > 365) {
      _unsupported = true;
      _scheduleFallback();
      return;
    }
    _client?.close();
    final client = http.Client();
    _client = client;
    final uri = Uri.parse('$_apiBaseUrl/')
        .resolve('v1/matches/stream')
        .replace(queryParameters: {'from': ymd(_from), 'to': ymd(_to)});
    try {
      final request = http.Request('GET', uri)
        ..headers['Accept'] = 'text/event-stream';
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 15));
      if (_closed) return;
      if (response.statusCode == 404) {
        _unsupported = true;
        client.close();
        _scheduleFallback();
        return;
      }
      if (response.statusCode != 200) {
        client.close();
        _scheduleReconnect();
        return;
      }
      _subscription = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              if (!line.startsWith('data:')) return;
              try {
                final payload = jsonDecode(line.substring(5).trim());
                if (payload is Map && payload['games'] is List) {
                  final key = gameQueryKey(_from, _to);
                  unawaited(
                    _storeAndPublish(
                      key,
                      _decodeResult(Map<String, dynamic>.from(payload)),
                    ),
                  );
                }
              } catch (_) {
                // Ignore a malformed event and keep the stream alive.
              }
            },
            onError: (_) {
              client.close();
              _scheduleReconnect();
            },
            onDone: () {
              client.close();
              _scheduleReconnect();
            },
            cancelOnError: true,
          );
    } catch (_) {
      client.close();
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_closed || _unsupported) return;
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 12), () => unawaited(_connect()));
  }

  void _scheduleFallback() {
    if (_closed) return;
    _retry?.cancel();
    _retry = Timer.periodic(const Duration(seconds: 60), (_) {
      unawaited(fetchGames(_from, _to, force: true));
    });
  }

  Future<void> close() async {
    _closed = true;
    _retry?.cancel();
    await _subscription?.cancel();
    _client?.close();
  }
}

MatchFeedWatch watchMatchRange(DateTime from, DateTime to) =>
    MatchFeedWatch._(from, to);

String gameQueryKey(DateTime from, DateTime to) => '${ymd(from)}|${ymd(to)}';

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
  final k = gameQueryKey(from, to);
  if (_apiBaseUrl.isEmpty) {
    final cached = _cache[k];
    if (cached != null) {
      return Result(
        cached.$2.games,
        cached.$2.errors,
        successfulSources: cached.$2.successfulSources,
        availableSources: cached.$2.availableSources,
        syncedAt: cached.$2.syncedAt,
        cacheState: 'local-stale',
      );
    }
    return Result(const [], [
      'Backend API belum dikonfigurasi. Isi apiBaseUrl di assets/app_config.json.',
    ]);
  }
  Result? stale;
  final memory = _cache[k];
  if (memory != null) stale = memory.$2;
  if (stale == null) {
    try {
      final record = await (await _matchCacheFuture).read(k);
      final encoded = record?['result'];
      if (encoded is Map) {
        stale = _decodeResult(Map<String, dynamic>.from(encoded));
        final savedAt = DateTime.tryParse('${record?['fetchedAt']}');
        if (savedAt != null) _cache[k] = (savedAt, stale);
      }
    } catch (_) {
      // A missing or temporarily unavailable local store must not block the API.
    }
  }
  final cachedAt = _cache[k]?.$1;
  final hasFreshCache =
      stale != null &&
      cachedAt != null &&
      DateTime.now().difference(cachedAt) < _cacheTtl(stale);
  if (!force && hasFreshCache) {
    onProgress?.call(1, 1, 'cache');
    return stale;
  }
  if (!force && stale != null) {
    unawaited(_refreshAndStore(k, from, to, onProgress: onProgress));
    return Result(
      stale.games,
      stale.errors,
      successfulSources: stale.successfulSources,
      availableSources: stale.availableSources,
      syncedAt: stale.syncedAt,
      cacheState: 'local-stale',
    );
  }
  final pending = _networkFetches[k];
  if (!force && pending != null) return pending;
  if (force && pending != null) return pending;
  return _refreshAndStore(k, from, to, onProgress: onProgress, stale: stale);
}

Map<String, dynamic> _encodeResult(Result result) => {
  'games': [
    for (final game in result.games)
      {
        'league': game.league,
        'time': game.time.toIso8601String(),
        'home': game.home,
        'away': game.away,
        'status': game.st.name,
        'hg': game.hg,
        'ag': game.ag,
        'afId': game.afId,
        'homeLogo': game.homeLogo,
        'awayLogo': game.awayLogo,
        'source': game.source,
        'sources': game.sources.isEmpty ? [game.source] : game.sources,
      },
  ],
  'errors': result.errors,
  'successfulSources': result.successfulSources,
  'availableSources': result.availableSources,
  'syncedAt': result.syncedAt?.toIso8601String(),
  'cacheState': result.cacheState,
};

Result _decodeResult(Map<String, dynamic> payload) {
  final games = <Game>[];
  for (final value in payload['games'] as List? ?? const []) {
    if (value is! Map) continue;
    final time = parseProviderTime(value['time']);
    final league = value['league'];
    final home = value['home'];
    final away = value['away'];
    final source = value['source'];
    if (time == null ||
        league is! String ||
        home is! String ||
        away is! String ||
        source is! String) {
      continue;
    }
    final statusName = '${value['status']}';
    final gameStatus =
        St.values.where((item) => item.name == statusName).isEmpty
        ? status(statusName)
        : St.values.firstWhere((item) => item.name == statusName);
    games.add(
      Game(
        league,
        time,
        home,
        away,
        gameStatus,
        hg: int.tryParse('${value['hg']}'),
        ag: int.tryParse('${value['ag']}'),
        afId: int.tryParse('${value['afId']}'),
        homeLogo: _logoUrl(value['homeLogo']),
        awayLogo: _logoUrl(value['awayLogo']),
        sources: (value['sources'] as List? ?? const [])
            .whereType<String>()
            .toList(),
        source: source,
      ),
    );
  }
  games.sort((a, b) => b.time.compareTo(a.time));
  final syncedAt = parseProviderTime(payload['syncedAt']);
  return Result(
    games,
    (payload['errors'] as List? ?? const []).whereType<String>().toList(),
    successfulSources: int.tryParse('${payload['successfulSources']}') ?? 0,
    availableSources: (payload['availableSources'] as List? ?? const [])
        .whereType<String>()
        .toList(),
    syncedAt: syncedAt,
    cacheState: payload['cacheState'] as String?,
  );
}

Future<Result> _refreshAndStore(
  String key,
  DateTime from,
  DateTime to, {
  FetchProgress? onProgress,
  Result? stale,
}) async {
  final existing = _networkFetches[key];
  if (existing != null) return existing;
  final operation = _downloadGames(from, to, onProgress: onProgress)
      .then((result) async {
        if (result.successfulSources == 0 && stale != null) return stale;
        if (result.successfulSources > 0) {
          await _storeAndPublish(key, result);
        }
        return result;
      })
      .catchError((Object error) {
        if (stale != null) return stale;
        return Result(const [], ['$error']);
      })
      .whenComplete(() => _networkFetches.remove(key));
  _networkFetches[key] = operation;
  return operation;
}

Future<void> _storeAndPublish(String key, Result result) async {
  if (result.successfulSources == 0) return;
  final savedAt = result.syncedAt ?? DateTime.now();
  _cache[key] = (savedAt, result);
  while (_cache.length > 64) {
    _cache.remove(_cache.keys.first);
  }
  try {
    await (await _matchCacheFuture).write(key, {
      'fetchedAt': savedAt.toIso8601String(),
      'result': _encodeResult(result),
    });
  } catch (_) {
    // Local persistence is best-effort; the in-memory result remains valid.
  }
  _matchUpdates.add(MatchUpdate(key, result));
}

Future<Result> _downloadGames(
  DateTime from,
  DateTime to, {
  FetchProgress? onProgress,
}) async {
  if (to.difference(from).inDays <= 365) {
    return _downloadSingleRange(from, to, onProgress: onProgress);
  }
  final chunks = <Result>[];
  final ranges = <(DateTime, DateTime)>[];
  var cursor = from;
  while (!cursor.isAfter(to)) {
    final last = addDays(cursor, 365).isAfter(to) ? to : addDays(cursor, 365);
    ranges.add((cursor, last));
    cursor = addDays(last, 1);
  }
  for (var start = 0; start < ranges.length; start += 2) {
    final batch = ranges.skip(start).take(2);
    chunks.addAll(
      await Future.wait(
        batch.map((range) => _downloadSingleRange(range.$1, range.$2)),
      ),
    );
  }
  final games = mergeProviderGames(
    [for (final chunk in chunks) chunk.games],
    from: from,
    to: to,
  );
  final errors = chunks.expand((chunk) => chunk.errors).toSet().toList();
  final sources = chunks.fold<int>(
    0,
    (count, chunk) => count + chunk.successfulSources,
  );
  final availableSources = chunks
      .expand((chunk) => chunk.availableSources)
      .toSet()
      .toList();
  onProgress?.call(1, 1, 'backend');
  return Result(
    games,
    errors,
    successfulSources: sources,
    availableSources: availableSources,
    syncedAt: DateTime.now(),
  );
}

Future<Result> _downloadSingleRange(
  DateTime from,
  DateTime to, {
  FetchProgress? onProgress,
}) async {
  try {
    final payload = await getJson('v1/matches', {
      'from': ymd(from),
      'to': ymd(to),
    });
    if (payload is! Map) {
      throw const FormatException('Backend returned invalid match data.');
    }
    final result = await _supplementOpenSources(
      _decodeResult(Map<String, dynamic>.from(payload)),
      from,
      to,
    );
    onProgress?.call(1, 1, 'backend');
    return result;
  } catch (error) {
    final legacyWorker =
        error.toString().contains('Unknown API endpoint') ||
        error.toString().contains('HTTP 404');
    if (!legacyWorker) {
      onProgress?.call(1, 1, 'backend');
      return Result(const [], [error.toString()]);
    }
    return _downloadLegacyProviders(from, to, onProgress: onProgress);
  }
}

Future<Result> _supplementOpenSources(
  Result result,
  DateTime from,
  DateTime to,
) async {
  final additions = <List<Game>>[];
  final errors = [...result.errors];
  final sources = [...result.availableSources];
  final originalErrorCount = errors.length;
  final originalSourceCount = sources.length;
  var successfulSources = result.successfulSources;

  Future<void> addSource(
    String name,
    Future<List<Game>> Function() fetch,
  ) async {
    if (sources.contains(name)) return;
    try {
      additions.add(await fetch());
      sources.add(name);
      successfulSources++;
    } catch (_) {
      errors.add('$name: sumber data sedang tidak tersedia');
    }
  }

  await Future.wait([
    addSource('TheSportsDB', () => openSportsDbRange(from, to)),
    addSource('ESPN', () => openEspnRange(from, to)),
  ]);
  if (errors.length == originalErrorCount &&
      sources.length == originalSourceCount) {
    return result;
  }
  return Result(
    mergeProviderGames([result.games, ...additions], from: from, to: to),
    errors.toSet().toList(),
    successfulSources: successfulSources,
    availableSources: sources.toSet().toList(),
    syncedAt: result.syncedAt ?? DateTime.now(),
    cacheState: result.cacheState,
  );
}

Future<Result> _downloadLegacyProviders(
  DateTime from,
  DateTime to, {
  FetchProgress? onProgress,
}) async {
  final errors = <String>[];
  final availableSources = <String>[];
  var successfulSources = 0;
  var completedSources = 0;
  const sourceCount = 5;
  Future<List<Game>> safe(String name, Future<List<Game>> Function() f) async {
    try {
      final games = await f();
      successfulSources++;
      availableSources.add(name);
      return games;
    } catch (e) {
      // jangan tampilkan URL karena bisa memuat token
      errors.add('$name: ${e is String ? e : 'gagal terhubung'}');
      return [];
    } finally {
      onProgress?.call(++completedSources, sourceCount, name);
    }
  }

  // Provider utama tetap diutamakan. ESPN dan TheSportsDB melengkapi rentang
  // luas ketika endpoint agregasi Worker lama belum mengembalikan keduanya.
  final lists = await Future.wait([
    safe('API-Football', () => apiFootballRange(from, to)),
    safe('Football-Data', () => footballData(from, to)),
    safe('Sportmonks', () => sportmonks(from, to)),
    safe('TheSportsDB', () => openSportsDbRange(from, to)),
    safe('ESPN', () => openEspnRange(from, to)),
  ]);
  final all = mergeProviderGames(lists, from: from, to: to);
  final res = Result(
    all,
    errors,
    successfulSources: successfulSources,
    availableSources: availableSources,
    syncedAt: DateTime.now(),
  );
  if (errors.isEmpty || successfulSources > 0) {
    return res;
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
