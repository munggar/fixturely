import 'dart:convert';
import 'dart:io';

import 'package:fixturely/lineup.dart';
import 'package:http/http.dart' as http;

Future<void> main(List<String> args) async {
  if (args.length != 1 || !RegExp(r'^\d+$').hasMatch(args.single)) {
    stderr.writeln(
      'Usage: dart run tool/verify_live_lineup.dart ESPN_EVENT_ID',
    );
    exitCode = 64;
    return;
  }

  final uri = Uri.https(
    'site.api.espn.com',
    '/apis/site/v2/sports/soccer/eng.1/summary',
    {'event': args.single},
  );
  final response = await http.get(uri).timeout(const Duration(seconds: 20));
  if (response.statusCode != 200) {
    stderr.writeln('ESPN returned HTTP ${response.statusCode}.');
    exitCode = 2;
    return;
  }
  final payload = jsonDecode(response.body);
  if (payload is! Map) throw const FormatException('Invalid ESPN response.');

  var verifiedTeams = 0;
  for (final team in payload['rosters'] as List? ?? const []) {
    final starters = <Map<String, dynamic>>[];
    for (final athlete in team['roster'] as List? ?? const []) {
      if (athlete['starter'] != true) continue;
      final player = athlete['athlete'];
      starters.add({
        'player': {
          'id': player?['id'],
          'number': athlete['jersey'] ?? '',
          'name': player?['displayName'] ?? '',
          'position':
              athlete['position']?['displayName'] ??
              athlete['position']?['abbreviation'] ??
              player?['position']?['displayName'] ??
              '',
          'photo': player?['headshot']?['href'] ?? '',
          if (athlete['grid'] != null) 'grid': athlete['grid'],
          if (athlete['coordinates'] != null)
            'coordinates': athlete['coordinates'],
        },
      });
    }
    final players = normalizeLineupPlayers(starters);
    final formation = '${team['formation'] ?? ''}';
    final layout = buildLineupLayout(players, formation);
    final name = '${team['team']?['displayName'] ?? 'Unknown'}';
    stdout.writeln(
      '$name | $formation | starters=${players.length} | '
      'rows=${layout.rows.map((row) => row.length).join('-')} | '
      'goalkeeper=${layout.hasGoalkeeper} | visual=${layout.canVisualize}',
    );
    if (layout.message != null) stdout.writeln('  ${layout.message}');
    if (players.length == 11 && layout.hasGoalkeeper && layout.canVisualize) {
      verifiedTeams++;
    }
  }

  if (verifiedTeams < 2) {
    stderr.writeln('Expected two verified eleven-player lineups.');
    exitCode = 1;
  }
}
