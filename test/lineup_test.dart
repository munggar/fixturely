import 'package:flutter_test/flutter_test.dart';

import 'package:fixturely/lineup.dart';

void main() {
  group('lineup provider normalization', () {
    test('recognizes common position abbreviations and provider labels', () {
      expect(classifyFootballPosition(['G']).$1, LineupRole.goalkeeper);
      expect(classifyFootballPosition(['GK']).$1, LineupRole.goalkeeper);
      expect(
        classifyFootballPosition(['Goalkeeper']).$1,
        LineupRole.goalkeeper,
      );
      expect(classifyFootballPosition(['CB']).$1, LineupRole.defender);
      expect(classifyFootballPosition(['CDM']).$1, LineupRole.midfielder);
      expect(classifyFootballPosition(['CAM']).$2, MidfieldBand.attacking);
      expect(classifyFootballPosition(['ST']).$1, LineupRole.forward);
    });

    test('unwraps providers and deduplicates player IDs', () {
      final players = normalizeLineupPlayers([
        {
          'player': {
            'id': 7,
            'name': 'Keeper',
            'number': 1,
            'position': {'name': 'Goalkeeper'},
            'photo': 'https://img.example/7.png',
          },
        },
        {
          'athlete': {
            'id': 7,
            'displayName': 'Keeper duplicate',
            'position': {'abbreviation': 'G'},
          },
        },
      ]);
      expect(players, hasLength(1));
      expect(players.single.name, 'Keeper');
      expect(players.single.role, LineupRole.goalkeeper);
      expect(players.single.photoUrl, 'https://img.example/7.png');
    });
  });

  group('formation layout', () {
    test(
      'puts a 4-3-3 attack at the top and a known goalkeeper at the bottom',
      () {
        final layout = buildLineupLayout(_players('4-3-3'), '4-3-3');
        expect(layout.canVisualize, isTrue);
        expect(layout.hasGoalkeeper, isTrue);
        expect(layout.rows.map((row) => row.length), [3, 3, 4, 1]);
        expect(
          layout.rows.first.every((p) => p.role == LineupRole.forward),
          isTrue,
        );
        expect(layout.rows.last.single.role, LineupRole.goalkeeper);
      },
    );

    test('supports common four and five line formations', () {
      for (final formation in [
        '4-2-3-1',
        '4-4-2',
        '3-5-2',
        '3-4-3',
        '5-3-2',
        '5-4-1',
        '4-1-4-1',
      ]) {
        final layout = buildLineupLayout(_players(formation), formation);
        expect(layout.canVisualize, isTrue, reason: formation);
        expect(layout.rows.fold<int>(0, (sum, row) => sum + row.length), 11);
        expect(layout.rows.last.single.role, LineupRole.goalkeeper);
        expect(
          layout.rows.expand((row) => row).map((p) => p.id).toSet(),
          hasLength(11),
        );
      }
    });

    test('does not map an incomplete lineup into a complete formation', () {
      final layout = buildLineupLayout(
        _players('4-3-3').take(9).toList(),
        '4-3-3',
      );
      expect(layout.canVisualize, isTrue);
      expect(layout.message, contains('tidak cocok'));
      expect(layout.rows.expand((row) => row), hasLength(9));
    });

    test(
      'never assumes the first player is goalkeeper when role data is missing',
      () {
        final players = [
          LineupPlayer.fromProvider({'name': 'Unknown', 'number': 1}),
          ..._players('4-3-3').skip(1),
        ];
        final layout = buildLineupLayout(players, '4-3-3');
        expect(layout.canVisualize, isFalse);
        expect(layout.hasGoalkeeper, isFalse);
        expect(layout.message, contains('tanpa menebak'));
      },
    );

    test('uses known positions without fabricating a goalkeeper', () {
      final players = _players('4-3-3')
          .where((p) => p.role != LineupRole.goalkeeper)
          .toList();
      final layout = buildLineupLayout(players, '4-3-3');
      expect(layout.canVisualize, isTrue);
      expect(layout.hasGoalkeeper, isFalse);
      expect(
        layout.rows.last.every((p) => p.role == LineupRole.defender),
        isTrue,
      );
    });

    test('maps provider grid from own goal toward attack', () {
      final players = [
        LineupPlayer.fromProvider({
          'name': 'GK',
          'position': 'G',
          'grid': '1:1',
        }),
        LineupPlayer.fromProvider({
          'name': 'ST',
          'position': 'ST',
          'grid': '4:1',
        }),
      ];
      expect(normalizedPitchPoint(players.first, players)!.$2, greaterThan(.7));
      expect(normalizedPitchPoint(players.last, players)!.$2, lessThan(.3));
      final reversedProviderRows = [
        LineupPlayer.fromProvider({
          'name': 'Keeper',
          'position': 'G',
          'grid': '4:1',
        }),
        LineupPlayer.fromProvider({
          'name': 'Striker',
          'position': 'ST',
          'grid': '1:1',
        }),
      ];
      expect(
        normalizedPitchPoint(
          reversedProviderRows.first,
          reversedProviderRows,
        )!.$2,
        greaterThan(.7),
      );
      expect(
        normalizedPitchPoint(
          reversedProviderRows.last,
          reversedProviderRows,
        )!.$2,
        lessThan(.3),
      );
    });

    test('normalizes direct coordinates from either team attack direction', () {
      for (final (keeperY, strikerY) in [(.08, .92), (.93, .06)]) {
        final players = [
          LineupPlayer.fromProvider({
            'name': 'Keeper',
            'position': 'G',
            'coordinates': {'x': 50, 'y': keeperY * 100},
          }),
          LineupPlayer.fromProvider({
            'name': 'Striker',
            'position': 'ST',
            'coordinates': {'x': 50, 'y': strikerY * 100},
          }),
        ];
        final keeper = normalizedPitchPoint(players.first, players)!;
        final striker = normalizedPitchPoint(players.last, players)!;
        expect(keeper.$2, greaterThan(.7));
        expect(striker.$2, lessThan(.3));
      }
      final differentPitchAxes = [
        LineupPlayer.fromProvider({
          'name': 'Keeper',
          'position': 'G',
          'coordinates': {'x': 120, 'y': 80},
        }),
        LineupPlayer.fromProvider({
          'name': 'Striker',
          'position': 'ST',
          'coordinates': {'x': 10, 'y': 20},
        }),
      ];
      expect(
        normalizedPitchPoint(differentPitchAxes.first, differentPitchAxes)!.$2,
        greaterThan(.7),
      );
      expect(
        normalizedPitchPoint(differentPitchAxes.last, differentPitchAxes)!.$2,
        lessThan(.3),
      );
    });

    test(
      'rejects coordinate rendering without exactly one identified keeper',
      () {
        final withoutKeeper = [
          LineupPlayer.fromProvider({
            'name': 'Defender',
            'position': 'D',
            'coordinates': {'x': 50, 'y': 90},
          }),
          LineupPlayer.fromProvider({
            'name': 'Forward',
            'position': 'ST',
            'coordinates': {'x': 50, 'y': 10},
          }),
        ];
        final layout = buildLineupLayout(withoutKeeper, '1-1');
        expect(layout.usesCoordinates, isFalse);
        expect(layout.hasGoalkeeper, isFalse);
        expect(
          normalizedPitchPoint(withoutKeeper.first, withoutKeeper),
          isNull,
        );
      },
    );

    test('maps wide forwards into the attacking midfield row in 4-2-3-1', () {
      final players = [
        LineupPlayer.fromProvider({
          'name': 'Keeper',
          'number': 1,
          'position': 'G',
        }),
        for (var i = 0; i < 4; i++)
          LineupPlayer.fromProvider({'name': 'Def $i', 'position': 'D'}),
        for (var i = 0; i < 2; i++)
          LineupPlayer.fromProvider({'name': 'DM $i', 'position': 'CDM'}),
        LineupPlayer.fromProvider({'name': 'LW', 'position': 'LW'}),
        LineupPlayer.fromProvider({'name': 'CAM', 'position': 'CAM'}),
        LineupPlayer.fromProvider({'name': 'RW', 'position': 'RW'}),
        LineupPlayer.fromProvider({'name': 'ST', 'position': 'ST'}),
      ];
      final layout = buildLineupLayout(players, '4-2-3-1');
      expect(layout.canVisualize, isTrue);
      expect(layout.rows.map((row) => row.length), [1, 3, 2, 4, 1]);
      expect(layout.rows.first.single.position, 'ST');
      expect(layout.rows[1].map((player) => player.position), [
        'LW',
        'CAM',
        'RW',
      ]);
    });

    test('maps real ESPN position labels for 4-2-3-1 and 3-4-2-1', () {
      List<LineupPlayer> fromEspnLabels(List<String> labels) => [
        for (var i = 0; i < labels.length; i++)
          LineupPlayer.fromProvider({
            'player': {
              'id': 'espn-$i',
              'name': 'ESPN player $i',
              'position': {'displayName': labels[i]},
            },
          }),
      ];

      final villa = buildLineupLayout(
        fromEspnLabels([
          'Goalkeeper',
          'Center Left Defender',
          'Center Right Defender',
          'Left Back',
          'Right Back',
          'Attacking Midfielder',
          'Left Midfielder',
          'Right Midfielder',
          'Forward',
          'Attacking Midfielder Left',
          'Attacking Midfielder Right',
        ]),
        '4-2-3-1',
      );
      final leeds = buildLineupLayout(
        fromEspnLabels([
          'Goalkeeper',
          'Center Defender',
          'Center Left Defender',
          'Center Right Defender',
          'Center Left Midfielder',
          'Center Right Midfielder',
          'Left Midfielder',
          'Right Midfielder',
          'Forward',
          'Center Left Forward',
          'Center Right Forward',
        ]),
        '3-4-2-1',
      );

      expect(villa.canVisualize, isTrue);
      expect(villa.rows.map((row) => row.length), [1, 3, 2, 4, 1]);
      expect(leeds.canVisualize, isTrue);
      expect(leeds.rows.map((row) => row.length), [1, 2, 4, 3, 1]);
      expect(villa.rows.last.single.role, LineupRole.goalkeeper);
      expect(leeds.rows.last.single.role, LineupRole.goalkeeper);
    });
  });
}

List<LineupPlayer> _players(String formation) {
  final counts = parseFormation(formation)!;
  final players = <LineupPlayer>[
    LineupPlayer.fromProvider({
      'id': 'gk',
      'name': 'Keeper',
      'number': '1',
      'position': 'G',
    }),
  ];
  var id = 0;
  for (var row = 0; row < counts.length; row++) {
    final position = row == 0
        ? 'D'
        : row == counts.length - 1
        ? 'F'
        : counts[row] <= 2 && counts.length == 4 && row == 1
        ? 'CDM'
        : row == counts.length - 2 && counts.length == 4
        ? 'AM'
        : 'CM';
    for (var i = 0; i < counts[row]; i++) {
      players.add(
        LineupPlayer.fromProvider({
          'id': 'player-${id++}',
          'name': 'Player $id',
          'number': '${id + 1}',
          'position': position,
        }),
      );
    }
  }
  return players;
}
