import 'dart:convert';

import 'package:flutter/services.dart';

/// Local, key-free fallback logos for the five supported leagues.
///
/// Provider URLs always take precedence. This catalog is consulted only when
/// a provider omits a crest or its image cannot be loaded.
class TeamLogoCatalog {
  TeamLogoCatalog._();

  static const _assetPath = 'assets/team_logo_fallbacks.json';
  static const _leagueIds = {
    'PL': 'eng.1',
    'PD': 'esp.1',
    'SA': 'ita.1',
    'BL1': 'ger.1',
    'FL1': 'fra.1',
  };

  static Future<List<_TeamLogoEntry>>? _entriesFuture;
  static final _lookupCache = <String, Future<String?>>{};

  static Future<String?> find(String league, String team) {
    final leagueId = _leagueIds[league.toUpperCase()] ?? league.toLowerCase();
    final normalizedTeam = _normalize(team);
    if (normalizedTeam.isEmpty) return Future<String?>.value();
    final key = '$leagueId|$normalizedTeam';
    return _lookupCache.putIfAbsent(
      key,
      () => _findInCatalog(leagueId, normalizedTeam),
    );
  }

  static Future<String?> _findInCatalog(String league, String team) async {
    final entries = await (_entriesFuture ??= _loadEntries());
    final scoped = entries.where((entry) => entry.league == league).toList();

    for (final entry in scoped) {
      if (entry.aliases.any((alias) => _normalize(alias) == team)) {
        return entry.logo;
      }
    }

    // Some providers shorten a club name differently. Accept a fuzzy match
    // only when it points to exactly one club, so generic words cannot select
    // the wrong badge.
    final queryTokens = _tokens(team);
    if (queryTokens.isEmpty) return null;
    final candidates = <String>{};
    for (final entry in scoped) {
      final matches = entry.aliases.any((alias) {
        final aliasTokens = _tokens(_normalize(alias));
        return queryTokens.any(aliasTokens.contains);
      });
      if (matches) candidates.add(entry.logo);
    }
    return candidates.length == 1 ? candidates.single : null;
  }

  static Future<List<_TeamLogoEntry>> _loadEntries() async {
    final decoded = jsonDecode(await rootBundle.loadString(_assetPath));
    if (decoded is! Map<String, dynamic> || decoded['teams'] is! List) {
      throw const FormatException('Invalid team logo fallback catalog.');
    }
    return (decoded['teams'] as List)
        .whereType<Map<String, dynamic>>()
        .map(_TeamLogoEntry.fromJson)
        .where((entry) => entry != null)
        .cast<_TeamLogoEntry>()
        .toList(growable: false);
  }

  static Set<String> _tokens(String value) => _normalize(value)
      .split(' ')
      .where((token) => token.length >= 4 && !_genericTokens.contains(token))
      .toSet();

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll('&', ' and ')
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static const _genericTokens = {
    'afc',
    'athletic',
    'club',
    'city',
    'deportivo',
    'football',
    'olympique',
    'real',
    'united',
  };
}

class _TeamLogoEntry {
  const _TeamLogoEntry({
    required this.league,
    required this.aliases,
    required this.logo,
  });

  final String league;
  final List<String> aliases;
  final String logo;

  static _TeamLogoEntry? fromJson(Map<String, dynamic> value) {
    final league = value['league'];
    final logo = value['logo'];
    final aliases = value['aliases'];
    if (league is! String ||
        logo is! String ||
        !logo.startsWith('https://a.espncdn.com/i/teamlogos/soccer/') ||
        aliases is! List) {
      return null;
    }
    return _TeamLogoEntry(
      league: league,
      aliases: aliases.whereType<String>().toList(growable: false),
      logo: logo,
    );
  }
}
