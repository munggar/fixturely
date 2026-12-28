import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:fixturely/api.dart';
import 'package:fixturely/main.dart';
import 'package:fixturely/match_cache.dart';
import 'package:fixturely/match_date_filter.dart';
import 'package:fixturely/notif.dart';
import 'package:fixturely/team_logo_catalog.dart';
import 'package:fixturely/theme.dart';
import 'package:fixturely/ui.dart';

void main() {
  test('missing backend configuration is reported instead of hidden', () async {
    final result = await fetchGames(DateTime(2026, 1, 5), DateTime(2026, 1, 5));

    expect(result.games, isEmpty);
    expect(result.errors, contains(contains('apiBaseUrl')));
  });

  test('format date as yyyy-mm-dd', () {
    expect(ymd(DateTime(2026, 1, 5)), '2026-01-05');
  });

  test(
    'logo fallback catalog resolves teams across all five leagues',
    () async {
      for (final club in [
        ('PL', 'Bournemouth'),
        ('PD', 'Barcelona'),
        ('SA', 'Inter Milan'),
        ('BL1', 'Bayern Munich'),
        ('FL1', 'Paris Saint-Germain'),
      ]) {
        expect(
          await TeamLogoCatalog.find(club.$1, club.$2),
          startsWith('https://a.espncdn.com/i/teamlogos/soccer/'),
          reason: '${club.$2} should have a fast local catalog lookup.',
        );
      }
    },
  );

  test(
    'date filter presets and custom ranges resolve in Jakarta calendar days',
    () {
      final now = DateTime(2026, 12, 26, 20);
      expect(MatchDateFilter.all.resolve(tab: 0, now: now), (
        DateTime(2025, 7, 1),
        DateTime(2027, 1, 9),
      ));
      expect(
        const MatchDateFilter(MatchDatePreset.today).resolve(tab: 0, now: now),
        (DateTime(2026, 12, 26), DateTime(2026, 12, 26)),
      );
      expect(
        const MatchDateFilter(MatchDatePreset.yesterday)
            .resolve(tab: 1, now: now),
        (DateTime(2026, 12, 25), DateTime(2026, 12, 25)),
      );
      expect(
        const MatchDateFilter(MatchDatePreset.last7).resolve(tab: 2, now: now),
        (DateTime(2026, 12, 20), DateTime(2026, 12, 26)),
      );

      final custom = MatchDateFilter.all.dateRange(
        DateTime(2026, 12, 28),
        DateTime(2026, 12, 21),
      );
      expect(custom.resolve(tab: 3, now: now), (
        DateTime(2026, 12, 21),
        DateTime(2026, 12, 28),
      ));
      expect(MatchDateFilter.decode(custom.encode()).encode(), custom.encode());
    },
  );

  test('all dates covers two seasons and the upcoming fortnight', () {
    final range = MatchDateFilter.all.resolve(
      tab: 0,
      now: DateTime(2026, 12, 26, 20),
    );
    expect(range.$1, DateTime(2025, 7, 1));
    expect(range.$2, DateTime(2027, 1, 9));
  });

  test(
    'open ESPN schedule loads both calendar years for a wide range',
    () async {
      final requests = <Uri>[];
      final client = MockClient((request) async {
        requests.add(request.url);
        final year = request.url.queryParameters['dates'];
        Map<String, dynamic> fixture(String date) => {
          'date': date,
          'competitions': [
            {
              'status': {
                'type': {'state': 'post', 'completed': true},
              },
              'competitors': [
                {
                  'homeAway': 'home',
                  'score': '2',
                  'team': {'displayName': 'Arsenal'},
                },
                {
                  'homeAway': 'away',
                  'score': '1',
                  'team': {'displayName': 'Chelsea'},
                },
              ],
            },
          ],
        };
        final events = request.url.path.endsWith('/eng.1/scoreboard')
            ? [
                fixture(
                  year == '2027'
                      ? '2027-12-31T12:00:00Z'
                      : '2028-01-01T12:00:00Z',
                ),
                if (year == '2027') fixture('2027-01-01T12:00:00Z'),
              ]
            : <Map<String, dynamic>>[];
        return http.Response(jsonEncode({'events': events}), 200);
      });

      final games = await openEspnRange(
        DateTime(2027, 12, 30),
        DateTime(2028, 1, 2),
        client: client,
      );

      expect(requests, hasLength(10));
      expect(
        requests.map((request) => request.queryParameters['dates']).toSet(),
        {'2027', '2028'},
      );
      expect(games, hasLength(2));
      expect(games.map((game) => game.home).toSet(), {'Arsenal'});
    },
  );

  test(
    'open TheSportsDB schedule loads a full season, not only today',
    () async {
      final requests = <Uri>[];
      final client = MockClient((request) async {
        requests.add(request.url);
        final events = request.url.queryParameters['id'] == '4328'
            ? [
                {
                  'idLeague': '4328',
                  'strTimestamp': '2028-01-06T12:00:00Z',
                  'strHomeTeam': 'Arsenal',
                  'strAwayTeam': 'Chelsea',
                  'strStatus': 'Finished',
                  'intHomeScore': '2',
                  'intAwayScore': '0',
                },
              ]
            : <Map<String, dynamic>>[];
        return http.Response(jsonEncode({'events': events}), 200);
      });

      final games = await openSportsDbRange(
        DateTime(2027, 12, 26),
        DateTime(2028, 1, 26),
        client: client,
      );

      expect(requests, hasLength(5));
      expect(
        requests.every((request) => request.path.endsWith('eventsseason.php')),
        isTrue,
      );
      expect(requests.map((request) => request.queryParameters['s']).toSet(), {
        '2027-2028',
      });
      expect(games, hasLength(1));
      expect(games.single.ag, 0);
    },
  );

  test(
    'local match cache reads, overwrites, and clears query snapshots',
    () async {
      final cache = await MatchCache.open(
        factory: databaseFactoryMemory,
        databasePath:
            'fixturely-cache-test-${DateTime.now().microsecondsSinceEpoch}',
      );
      addTearDown(cache.close);

      await cache.write('2026-12-26|2026-12-26', {
        'fetchedAt': '2026-12-26T08:00:00.000',
        'result': {'games': <Object?>[]},
      });
      expect((await cache.read('2026-12-26|2026-12-26'))?['result'], {
        'games': <Object?>[],
      });
      await cache.write('2026-12-26|2026-12-26', {
        'fetchedAt': '2026-12-26T08:05:00.000',
        'result': {
          'games': ['new snapshot'],
        },
      });
      expect((await cache.read('2026-12-26|2026-12-26'))?['result'], {
        'games': ['new snapshot'],
      });
      await cache.clear();
      expect(await cache.read('2026-12-26|2026-12-26'), isNull);
    },
  );

  test(
    'TheSportsDB UTC timestamps with or without offset normalize safely',
    () {
      final plain = sportsDbTimestampToJakarta('2026-12-27 18:30:00');
      final utcSuffix = sportsDbTimestampToJakarta('2026-12-27T18:30:00Z');
      final offset = sportsDbTimestampToJakarta('2026-12-27T18:30:00+00:00');

      expect(plain, DateTime(2026, 12, 28, 1, 30));
      expect(utcSuffix, DateTime(2026, 12, 28, 1, 30));
      expect(offset, DateTime(2026, 12, 28, 1, 30));
    },
  );

  test(
    'provider merge deduplicates and preserves preferred score and status',
    () {
      final kickoff = DateTime(2026, 12, 27, 18);
      final preferred = Game(
        'PL',
        kickoff,
        'Manchester City',
        'Arsenal',
        St.live,
        hg: 2,
        ag: 1,
        source: 'API-Football',
      );
      final fallback = Game(
        'PL',
        kickoff.add(const Duration(minutes: 4)),
        'Man City',
        'Arsenal FC',
        St.done,
        hg: 0,
        ag: 0,
        homeLogo: 'https://example.com/city.png',
        source: 'Football-Data.org',
      );

      final merged = mergeProviderGames(
        [
          <Game>[preferred],
          <Game>[fallback],
        ],
        from: DateTime(2026, 12, 27),
        to: DateTime(2026, 12, 27),
      );

      expect(merged, hasLength(1));
      expect(merged.single.st, St.live);
      expect(merged.single.hg, 2);
      expect(merged.single.ag, 1);
      expect(merged.single.homeLogo, fallback.homeLogo);
      expect(merged.single.source, 'API-Football');
    },
  );

  test('provider merge orders the newest valid kickoffs first', () {
    final older = Game(
      'PL',
      DateTime(2026, 12, 20, 12),
      'Older Home',
      'Older Away',
      St.done,
      source: 'Football-Data.org',
    );
    final newer = Game(
      'PD',
      DateTime(2026, 12, 27, 18),
      'Newer Home',
      'Newer Away',
      St.done,
      source: 'API-Football',
    );

    final merged = mergeProviderGames(
      [
        <Game>[older, newer],
      ],
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );

    expect(merged.map((game) => game.home), ['Newer Home', 'Older Home']);
    expect(parseProviderTime('not-a-timestamp'), isNull);
    expect(
      parseProviderTime('2026-12-27T18:00:00Z'),
      DateTime(2026, 12, 28, 1),
    );
  });

  test(
    'detail fallback fills missing sections and preserves primary statistics',
    () {
      final merged = mergeMatchDetailData(
        preferred: {
          'matchStatus': 'LIVE',
          'fixture': {'status': '2H'},
          'events': const [],
          'statistics': [
            {
              'team': {'name': 'Arsenal'},
              'statistics': [
                {'type': 'Shots', 'value': 12},
              ],
            },
          ],
        },
        preferredSource: 'API-Football',
        fallback: {
          'matchStatus': 'FT',
          'events': [
            {
              'type': 'Goal',
              'time': {'elapsed': 12},
            },
          ],
          'statistics': [
            {
              'team': {'name': 'Arsenal'},
              'statistics': [
                {'type': 'Shots', 'value': 2},
              ],
            },
          ],
          'lineups': [
            {
              'team': {'name': 'Arsenal'},
              'startXI': [
                {
                  'player': {'name': 'Player'},
                },
              ],
            },
          ],
        },
        fallbackSource: 'ESPN',
      );

      expect(merged['matchStatus'], 'LIVE');
      expect(merged['statistics'][0]['statistics'][0]['value'], 12);
      expect(merged['events'], hasLength(1));
      expect(merged['lineups'], hasLength(1));
      expect(merged['_source'], 'API-Football + ESPN');
      expect(merged['_provenance'], {
        'events': 'ESPN',
        'statistics': 'API-Football',
        'lineups': 'ESPN',
      });
    },
  );

  test(
    'notification snapshot restores and detects events across missed polls',
    () {
      final game = Game(
        'PL',
        DateTime(2026, 12, 27, 18),
        'Arsenal',
        'Chelsea',
        St.live,
        hg: 2,
        ag: 0,
        source: 'API-Football',
      );
      final persisted = encodeMatchTracking({
        game.key: const MatchEventSnapshot(
          status: St.upcoming,
          goals: 0,
          redCards: 0,
        ),
      });
      final restored = decodeMatchTracking(persisted)[game.key];
      final changes = matchNotificationChanges(
        previous: restored,
        current: game,
        redCards: 1,
      );

      expect(changes.map((change) => change.title), [
        'Kick-off',
        '2 gol sejak pemeriksaan terakhir',
        'Kartu merah',
      ]);
      expect(changes.map((change) => change.eventKey).toSet(), hasLength(3));
      expect(
        matchNotificationChanges(
          previous: const MatchEventSnapshot(
            status: St.live,
            goals: 2,
            redCards: 1,
          ),
          current: game,
          redCards: 1,
        ),
        isEmpty,
      );
      expect(
        notificationIdForEvent(game.key, 'goals:2'),
        notificationIdForEvent(game.key, 'goals:2'),
      );
      expect(
        notificationIdForEvent(game.key, 'goals:2'),
        isNot(notificationIdForEvent(game.key, 'red:1')),
      );
      expect(
        matchNotificationChanges(previous: null, current: game, redCards: 0),
        isEmpty,
      );
    },
  );

  test('team matching distinguishes Manchester clubs', () {
    expect(sameTeam('Manchester City', 'Man City'), isTrue);
    expect(sameTeam('Manchester City', 'Manchester United'), isFalse);
  });

  test('favorite fixtures are filtered by saved team identity', () {
    final games = [
      Game(
        'PL',
        DateTime(2026, 12, 28, 3),
        'Manchester City',
        'Arsenal',
        St.upcoming,
        source: 'test',
      ),
      Game(
        'PL',
        DateTime(2026, 12, 28, 5),
        'Newcastle United',
        'Brighton',
        St.upcoming,
        source: 'test',
      ),
    ];

    expect(favoriteFixtures(games, {'Man City'}), [games.first]);
    expect(favoriteFixtures(games, {}), isEmpty);
  });

  test(
    'favorite toggle updates and persists aliases without duplicates',
    () async {
      SharedPreferences.setMockInitialValues({
        'favs': ['Man City'],
      });
      final preferences = await SharedPreferences.getInstance();
      favs.value = {'Man City'};

      await toggleFav('Manchester City');
      expect(favs.value, isEmpty);
      expect(preferences.getStringList('favs'), isEmpty);

      await toggleFav('Lecce');
      expect(favs.value, {'Lecce'});
      expect(preferences.getStringList('favs'), ['Lecce']);
    },
  );

  test('Football-Data crests use the Worker image route', () {
    expect(
      footballDataCrestUrl(
        'https://crests.football-data.org/58.png',
        'https://fixturely-api.example',
      ),
      'https://fixturely-api.example/v1/crests/football-data/58.png',
    );
    expect(
      footballDataCrestUrl(
        'http://crests.football-data.org/58.png',
        'https://fixturely-api.example',
      ),
      isNull,
    );
  });

  test(
    'live detail falls back to ESPN events, statistics, and lineups',
    () async {
      final client = MockClient((request) async {
        final uri = request.url;
        if (uri.host == 'www.thesportsdb.com') {
          return http.Response('{"events":[]}', 200);
        }
        if (uri.path.endsWith('/scoreboard')) {
          final hasMatch = uri.queryParameters['dates'] == '20261226';
          return http.Response(
            jsonEncode({
              'events': hasMatch
                  ? [
                      {
                        'id': 'espn-match-1',
                        'competitions': [
                          {
                            'competitors': [
                              {
                                'homeAway': 'home',
                                'team': {'displayName': 'Newcastle United'},
                              },
                              {
                                'homeAway': 'away',
                                'team': {'displayName': 'Manchester City'},
                              },
                            ],
                          },
                        ],
                      },
                    ]
                  : [],
            }),
            200,
          );
        }
        if (uri.path.endsWith('/summary')) {
          return http.Response(
            jsonEncode({
              'keyEvents': [
                {
                  'type': {'text': 'Goal'},
                  'text': 'Goal! Erling Haaland scores.',
                  'clock': {'displayValue': "17'"},
                  'team': {'displayName': 'Manchester City'},
                  'participants': [
                    {
                      'athlete': {'displayName': 'Erling Haaland'},
                    },
                  ],
                },
                {
                  'type': {'text': 'Yellow Card'},
                  'text': 'Yellow card shown.',
                  'clock': {'displayValue': "34'"},
                  'team': {'displayName': 'Newcastle United'},
                },
                {
                  'type': {'text': 'Substitution'},
                  'text': 'Substitution made.',
                  'clock': {'displayValue': "63'"},
                  'team': {'displayName': 'Manchester City'},
                },
              ],
              'boxscore': {
                'teams': [
                  {
                    'statistics': [
                      {'label': 'Shots', 'displayValue': '8'},
                    ],
                  },
                  {
                    'statistics': [
                      {'label': 'Shots', 'displayValue': '11'},
                    ],
                  },
                ],
              },
              'rosters': [
                {
                  'team': {'displayName': 'Newcastle United'},
                  'formation': '4-3-3',
                  'roster': [
                    {
                      'starter': true,
                      'jersey': '9',
                      'athlete': {'displayName': 'Alexander Isak'},
                    },
                    {
                      'starter': false,
                      'jersey': '14',
                      'athlete': {'displayName': 'Substitute Player'},
                    },
                  ],
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });
      addTearDown(client.close);

      final data = await matchDetail(
        Game(
          'PL',
          DateTime(2026, 12, 27, 3),
          'Newcastle',
          'Man City',
          St.live,
          hg: 1,
          ag: 2,
          source: 'test',
        ),
        client: client,
      );

      expect(data?['_source'], 'ESPN');
      expect(data?['events'], hasLength(3));
      expect(data?['events'][0]['type'], 'Goal');
      expect(data?['statistics'][0]['statistics'][0]['type'], 'Shots');
      expect(data?['lineups'][0]['formation'], '4-3-3');
      expect(data?['lineups'][0]['startXI'], hasLength(1));
      expect(data?['lineups'][0]['substitutes'], hasLength(1));
    },
  );

  testWidgets('Home renders without app initialization', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Home()));
    expect(find.bySemanticsLabel('Fixturely'), findsOneWidget);
    expect(find.byType(FloatingMatchNavigation), findsOneWidget);
    expect(
      tester
          .widget<FloatingMatchNavigation>(find.byType(FloatingMatchNavigation))
          .selectedIndex,
      0,
    );
    expect(find.text('Beranda'), findsOneWidget);
    expect(find.text('Hasil'), findsOneWidget);
    expect(find.text('Jadwal'), findsOneWidget);
    expect(find.text('Favorit'), findsOneWidget);
    expect(find.text('Pengaturan'), findsOneWidget);
  });

  test('light theme changes the dark palette and keeps the Fixturely mint', () {
    final light = fixturelyTheme(brightness: Brightness.light);

    expect(light.scaffoldBackgroundColor, FixturelyTokens.lightCanvas);
    expect(light.colorScheme.surface, FixturelyTokens.lightSurface);
    expect(light.colorScheme.onSurface, FixturelyTokens.lightInk);
    expect(light.colorScheme.secondary, FixturelyTokens.lightBlue);
    expect(light.colorScheme.primary, FixturelyTokens.mint);
  });

  testWidgets('floating navigation stays in the reserved bottom footer', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: fixturelyTheme(brightness: Brightness.light),
        home: Home(initialResult: Result(const [], const [])),
      ),
    );
    await tester.pump();

    final nav = tester.getRect(find.byType(FloatingMatchNavigation));
    expect(
      nav.top,
      greaterThan(700),
      reason: 'nav=$nav scaffold=${tester.getRect(find.byType(Scaffold))}',
    );
    expect(nav.bottom, lessThanOrEqualTo(844));
    expect(tester.takeException(), isNull);
  });

  testWidgets('liquid navigation fits five tabs at phone and tablet widths', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final width in [320.0, 360.0, 390.0, 430.0, 768.0]) {
      tester.view.physicalSize = Size(width, 760);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: FloatingMatchNavigation(
              selectedIndex: 1,
              liveMatchAvailable: false,
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      for (final label in const [
        'Beranda',
        'Hasil',
        'Jadwal',
        'Favorit',
        'Pengaturan',
      ]) {
        expect(find.text(label), findsOneWidget, reason: '$width px');
      }
      expect(tester.takeException(), isNull, reason: '$width px');
    }
  });

  testWidgets('five navigation destinations open their matching pages', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    favs.value = {};
    addTearDown(() => favs.value = {});
    final today = jakartaNow();
    final games = [
      Game(
        'PL',
        today,
        'Live Home',
        'Live Away',
        St.live,
        hg: 2,
        ag: 1,
        source: 'test',
      ),
      Game(
        'PD',
        today.subtract(const Duration(hours: 2)),
        'Finished Home',
        'Finished Away',
        St.done,
        hg: 1,
        ag: 0,
        source: 'test',
      ),
      Game(
        'SA',
        addDays(today, 1),
        'Upcoming Home',
        'Upcoming Away',
        St.upcoming,
        source: 'test',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(home: Home(initialResult: Result(games, const []))),
    );
    await tester.pump(const Duration(milliseconds: 160));
    expect(find.text('Live Home'), findsOneWidget);
    expect(find.text('Finished Home'), findsOneWidget);
    expect(find.text('Upcoming Home'), findsOneWidget);

    await tester.tap(find.text('Hasil'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Finished Home'), findsOneWidget);
    expect(find.text('Live Home'), findsNothing);
    expect(
      tester
          .widget<FloatingMatchNavigation>(find.byType(FloatingMatchNavigation))
          .selectedIndex,
      1,
    );

    await tester.tap(find.text('Jadwal'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Upcoming Home'), findsOneWidget);
    expect(find.text('Finished Home'), findsNothing);
    await tester.tap(find.text('Favorit'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(FloatingMatchNavigation), findsOneWidget);
    expect(find.text('Belum ada tim favorit'), findsOneWidget);
    await tester.tap(find.text('Pengaturan'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('settings-page')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'live indicator appears only with a live game and respects motion setting',
    (tester) async {
      Widget screen(bool live) => MediaQuery(
        data: MediaQueryData(
          size: const Size(390, 844),
          disableAnimations: true,
        ),
        child: MaterialApp(
          home: Scaffold(
            bottomNavigationBar: FloatingMatchNavigation(
              selectedIndex: 0,
              liveMatchAvailable: live,
              onSelected: (_) {},
            ),
          ),
        ),
      );

      await tester.pumpWidget(screen(false));
      expect(
        find.byKey(const ValueKey('live-navigation-indicator')),
        findsNothing,
      );
      await tester.pumpWidget(screen(true));
      expect(
        find.byKey(const ValueKey('live-navigation-indicator')),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('league selection scrolls the selected league into view', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? selected;

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, update) => Scaffold(
            body: LeagueFilterBar(
              items: const [
                MapEntry('Semua liga', null),
                MapEntry('Premier League', 'PL'),
                MapEntry('La Liga', 'PD'),
                MapEntry('Serie A', 'SA'),
                MapEntry('Bundesliga', 'BL1'),
                MapEntry('Ligue 1', 'FL1'),
              ],
              selected: selected,
              onSelected: (value) => update(() => selected = value),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('La Liga'));
    await tester.tap(find.text('La Liga'));
    await tester.pumpAndSettle();
    expect(selected, 'PD');
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings tab changes between dark and light themes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(home: Home(initialResult: Result(const [], const []))),
    );
    await tester.pump();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-page')), findsOneWidget);
    expect(find.text('Tema gelap sedang aktif'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('theme-mode-switch')));
    await tester.pumpAndSettle();
    expect(find.text('Tema terang sedang aktif'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home restores card layout and date filter preferences', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = jakartaNow();
    final day = DateTime(now.year, now.month, now.day);
    final filter = MatchDateFilter.all.singleDay(day);
    SharedPreferences.setMockInitialValues({
      'fixturely_stacked_cards': false,
      'fixturely_date_filter': filter.encode(),
    });
    final game = Game(
      'PL',
      day.add(const Duration(hours: 18)),
      'Persisted Home',
      'Persisted Away',
      St.upcoming,
      source: 'test',
    );

    await tester.pumpWidget(
      MaterialApp(home: Home(initialResult: Result([game], const []))),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('normal:${game.key}')), findsOneWidget);
    expect(find.byKey(const ValueKey('interactive-match-card')), findsNothing);
    expect(find.text(ymd(day)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('favorites tab shows its empty state', (tester) async {
    tester.view.physicalSize = const Size(320, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => favs.value = {});

    favs.value = {};
    await tester.pumpWidget(
      MaterialApp(home: Home(initialResult: Result(const [], const []))),
    );
    await tester.pump();
    await tester.tap(find.text('Favorit'));
    await tester.pumpAndSettle();

    expect(find.text('Belum ada tim favorit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('match sections switch together between stack and list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final stacked = ValueNotifier(true);
    addTearDown(stacked.dispose);
    final today = jakartaNow();
    final games = [
      Game(
        'PL',
        DateTime(today.year, today.month, today.day, 20),
        'Newer Home',
        'Newer Away',
        St.upcoming,
        source: 'test',
      ),
      Game(
        'PL',
        DateTime(today.year, today.month, today.day - 1, 20),
        'Older Home',
        'Older Away',
        St.upcoming,
        source: 'test',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              ValueListenableBuilder<bool>(
                valueListenable: stacked,
                builder: (context, useStack, _) => MatchSections(
                  games: games,
                  tab: 2,
                  league: null,
                  stackedCards: useStack,
                  onStackedCardsChanged: (value) => stacked.value = value,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('interactive-match-card')),
      findsOneWidget,
    );
    expect(find.text('Newer Home'), findsOneWidget);

    await tester.tap(find.byTooltip('Tampilkan sebagai daftar'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('normal-match-list')), findsOneWidget);
    expect(find.byType(MatchCard), findsNWidgets(2));
    expect(find.text('Older Home'), findsOneWidget);

    await tester.tap(find.byTooltip('Tampilkan sebagai kartu bertumpuk'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('interactive-match-card')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  test('navigation selected labels and icons use green in both themes', () {
    final dark = fixturelyTheme(brightness: Brightness.dark);
    final light = fixturelyTheme(brightness: Brightness.light);
    final selected = {WidgetState.selected};

    expect(
      dark.navigationBarTheme.labelTextStyle?.resolve(selected)?.color,
      FixturelyTokens.mint,
    );
    expect(
      dark.navigationBarTheme.iconTheme?.resolve(selected)?.color,
      FixturelyTokens.mint,
    );
    expect(
      light.navigationBarTheme.labelTextStyle?.resolve(selected)?.color,
      FixturelyTokens.lightMint,
    );
    expect(
      light.navigationBarTheme.iconTheme?.resolve(selected)?.color,
      FixturelyTokens.lightMint,
    );
  });

  testWidgets('Fixturely wordmark loads on the startup screen', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: StartupScreen(
          progress: .42,
          message: 'Memuat data pertandingan',
          failed: false,
          onRetry: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.bySemanticsLabel('Fixturely'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(tester.getSize(find.byType(Image)).width, 132);
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('42%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('startup wordmark scales down on a narrow viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(240, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: StartupScreen(
          progress: .5,
          message: 'Memuat pertandingan',
          failed: false,
          onRetry: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.getSize(find.byType(Image)).width, closeTo(105.6, .1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home remains usable when startup has no provider data', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Home(
          initialResult: Result(const [], const ['API sedang offline']),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(FloatingMatchNavigation), findsOneWidget);
    expect(find.byTooltip('Muat ulang pertandingan'), findsOneWidget);
    expect(
      find.text('Sebagian sumber data sedang tidak tersedia.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('lineup renders pitch, team switch, and responsive substitutes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    List<Map<String, dynamic>> playersFor(
      String team,
      List<String> positions,
    ) => [
      for (var i = 0; i < positions.length; i++)
        {
          'player': {
            'number': '${i + 1}',
            'name': '$team player ${i + 1}',
            'position': positions[i],
          },
        },
    ];
    final homePlayers = playersFor('Home', [
      'G',
      'ST',
      'LW',
      'RW',
      'LB',
      'CB',
      'CB',
      'RB',
      'CM',
      'CM',
      'CM',
    ]);
    final awayPlayers = playersFor('Away', [
      'G',
      'ST',
      'LW',
      'CAM',
      'RW',
      'LB',
      'CB',
      'CB',
      'RB',
      'CDM',
      'CDM',
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MatchLineupView(
            game: Game(
              'PL',
              DateTime(2026, 12, 27),
              'Home XI',
              'Away XI',
              St.done,
              source: 'test',
            ),
            lineups: [
              {
                'team': {'name': 'Home XI'},
                'formation': '4-3-3',
                'startXI': homePlayers,
                'substitutes': [
                  {
                    'player': {
                      'number': '12',
                      'name': 'Home substitute',
                      'position': 'Midfielder',
                    },
                  },
                ],
              },
              {
                'team': {'name': 'Away XI'},
                'formation': '4-2-3-1',
                'startXI': awayPlayers,
                'substitutes': const [],
              },
            ],
          ),
        ),
      ),
    );

    expect(find.text('Formasi 4-3-3'), findsOneWidget);
    expect(find.text('Pemain Cadangan'), findsOneWidget);
    expect(find.text('Home substitute'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
    expect(find.text('Home player 2'), findsOneWidget);
    await tester.tap(find.text('Away XI').first);
    await tester.pumpAndSettle();
    expect(find.text('Formasi 4-2-3-1'), findsOneWidget);
    expect(find.text('Away player 2'), findsOneWidget);
    expect(find.text('Home player 2'), findsNothing);
    expect(tester.takeException(), isNull);
    for (final width in [360.0, 390.0, 600.0, 900.0]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'width=$width');
    }
  });

  testWidgets('statistics normalize percentages and compare home with away', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MatchStatisticsDashboard(
            game: Game(
              'PL',
              DateTime(2026, 12, 27),
              'Newcastle',
              'Man City',
              St.done,
              source: 'test',
            ),
            // Provider order intentionally puts the away team first.
            statistics: [
              {
                'team': {'name': 'Manchester City'},
                'statistics': [
                  {'type': 'Ball Possession', 'value': '58.4%'},
                  {'type': 'Shots on Goal %', 'value': 0.2},
                  {'type': 'Passes %', 'value': 0.8},
                ],
              },
              {
                'team': {'name': 'Newcastle United'},
                'statistics': [
                  {'type': 'Ball Possession', 'value': 41.6},
                  {'type': 'Shots on Goal %', 'value': 0.25},
                  {'type': 'Passes %', 'value': '82%'},
                  {'type': 'Yellow Cards', 'value': 1},
                  {'type': 'Corner Kicks', 'value': 0},
                ],
              },
            ],
          ),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Penguasaan Bola'), findsOneWidget);
    expect(find.text('Serangan'), findsOneWidget);
    expect(find.text('Umpan'), findsOneWidget);
    expect(find.text('Disiplin'), findsOneWidget);
    expect(find.text('Away  58.4%'), findsOneWidget);
    expect(find.text('41.6%'), findsOneWidget);
    expect(find.text('Away  20%'), findsOneWidget);
    expect(find.text('Away  80%'), findsOneWidget);
    expect(find.text('82%'), findsOneWidget);
    await tester.tap(find.text('Away').first);
    await tester.pumpAndSettle();
    expect(find.text('TIM TANDANG'), findsOneWidget);
    expect(find.text('Home  41.6%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'event timeline sorts goals, renders substitutions and filters cards',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final game = Game(
        'IT',
        DateTime(2026, 12, 27),
        'Lecce',
        'Sassuolo',
        St.done,
        hg: 1,
        ag: 0,
        source: 'test',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                MatchEventsTimeline(
                  game: game,
                  lineups: [
                    {
                      'team': {'name': 'Lecce'},
                      'substitutes': [
                        {
                          'player': {'name': 'Josh Doig', 'number': '17'},
                        },
                        {
                          'player': {'name': 'Rafa Obrador', 'number': '25'},
                        },
                      ],
                    },
                  ],
                  events: [
                    {
                      'time': {'elapsed': 69},
                      'type': 'subst',
                      'detail': 'Substitution',
                      'team': {'name': 'Lecce'},
                      'player': {'name': 'Rafa Obrador'},
                      'assist': {'name': 'Josh Doig'},
                    },
                    {
                      'time': {'elapsed': 75},
                      'type': 'Card',
                      'detail': 'Yellow Card: Foul',
                      'team': {'name': 'Sassuolo'},
                      'player': {'name': 'Kristian Thorstvedt'},
                    },
                    {
                      'time': {'elapsed': 34},
                      'type': 'Goal',
                      'detail': 'Normal Goal',
                      'team': {'name': 'Lecce'},
                      'player': {'name': 'Nikola Krstovic'},
                      'assist': {'name': 'Lameck Banda'},
                    },
                    {
                      'time': {'elapsed': '80'},
                      'type': 'subst',
                      'detail': 'Substitution, Lecce. Fresh Player replaces Old Player.',
                      'team': {'name': 'Lecce'},
                      'player': {
                        'name': 'Substitution, Lecce. Fresh Player replaces Old Player.',
                      },
                    },
                  ],
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Nikola Krstovic'), findsOneWidget);
      expect(find.text('Assist  Lameck Banda'), findsOneWidget);
      expect(find.text('Josh Doig'), findsOneWidget);
      expect(find.text('Rafa Obrador'), findsOneWidget);
      expect(find.text('17'), findsOneWidget);
      expect(find.text('25'), findsOneWidget);
      expect(find.text('Fresh Player'), findsOneWidget);
      expect(find.text('Old Player'), findsOneWidget);
      expect(find.text('Skor 1–0'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Nikola Krstovic')).dy,
        lessThan(tester.getTopLeft(find.text('Rafa Obrador')).dy),
      );

      await tester.tap(find.text('Kartu'));
      await tester.pumpAndSettle();
      expect(find.text('Kristian Thorstvedt'), findsOneWidget);
      expect(find.text('Nikola Krstovic'), findsNothing);

      await tester.tap(find.text('Semua').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Home · Lecce'));
      await tester.pumpAndSettle();
      expect(find.text('Nikola Krstovic'), findsOneWidget);
      expect(find.text('Kristian Thorstvedt'), findsNothing);
      await tester.tap(find.text('Away · Sassuolo'));
      await tester.pumpAndSettle();
      expect(find.text('Kristian Thorstvedt'), findsOneWidget);
      expect(find.text('Nikola Krstovic'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'match detail tabs and team selectors respond and return correctly',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      favs.value = {};
      final game = Game(
        'PL',
        DateTime(2026, 12, 27, 20),
        'Arsenal',
        'Chelsea',
        St.done,
        hg: 1,
        ag: 0,
        source: 'test',
      );
      final detail = <String, dynamic>{
        '_source': 'test',
        '_verifiedAt': DateTime(2026, 12, 27, 20).toIso8601String(),
        'statistics': [
          {
            'team': {'name': 'Arsenal'},
            'statistics': [
              {'type': 'Possession', 'value': '60%'},
            ],
          },
          {
            'team': {'name': 'Chelsea'},
            'statistics': [
              {'type': 'Possession', 'value': '40%'},
            ],
          },
        ],
        'lineups': [
          {
            'team': {'name': 'Arsenal'},
            'formation': '4-3-3',
            'startXI': [
              {
                'player': {'name': 'Home keeper', 'number': '1', 'pos': 'GK'},
              },
            ],
            'substitutes': const [],
          },
          {
            'team': {'name': 'Chelsea'},
            'formation': '4-2-3-1',
            'startXI': [
              {
                'player': {'name': 'Away keeper', 'number': '1', 'pos': 'GK'},
              },
            ],
            'substitutes': const [],
          },
        ],
        'events': [
          {
            'time': {'elapsed': 34},
            'type': 'Goal',
            'detail': 'Normal Goal',
            'team': {'name': 'Arsenal'},
            'player': {'name': 'Home scorer'},
          },
          {
            'time': {'elapsed': 70},
            'type': 'Card',
            'detail': 'Yellow Card',
            'team': {'name': 'Chelsea'},
            'player': {'name': 'Away player'},
          },
        ],
      };

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          DetailPage(game, detailFuture: Future.value(detail)),
                    ),
                  ),
                  child: const Text('Open detail'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open detail'));
      await tester.pumpAndSettle();
      expect(find.text('Overview'), findsOneWidget);
      expect(find.text('Home scorer'), findsOneWidget);

      await tester.tap(find.text('Statistik'));
      await tester.pumpAndSettle();
      expect(find.text('TIM KANDANG'), findsOneWidget);
      await tester.tap(find.text('Away').first);
      await tester.pumpAndSettle();
      expect(find.text('TIM TANDANG'), findsOneWidget);

      await tester.tap(find.text('Line-up'));
      await tester.pumpAndSettle();
      expect(find.text('Formasi 4-3-3'), findsOneWidget);
      await tester.tap(find.text('AWAY'));
      await tester.pumpAndSettle();
      expect(find.text('Formasi 4-2-3-1'), findsOneWidget);

      await tester.tap(find.text('Statistik'));
      await tester.pumpAndSettle();
      expect(find.text('TIM TANDANG'), findsOneWidget);
      await tester.tap(find.text('Line-up'));
      await tester.pumpAndSettle();
      expect(find.text('Formasi 4-2-3-1'), findsOneWidget);

      await tester.tap(find.text('Timeline'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Away · Chelsea'));
      await tester.pumpAndSettle();
      expect(find.text('Away player'), findsOneWidget);
      expect(find.text('Home scorer'), findsNothing);

      await tester.tap(find.text('Overview'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('favorite-team:Arsenal')));
      await tester.pumpAndSettle();
      expect(favs.value, contains('Arsenal'));
      await tester.tap(find.text('Lihat semua'));
      await tester.pumpAndSettle();
      expect(find.text('Jalannya Pertandingan'), findsOneWidget);

      await tester.tap(find.text('Overview'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('Statistik'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('Line-up'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('Timeline'));
      await tester.pumpAndSettle();
      expect(find.byType(MatchEventsTimeline), findsOneWidget);
      expect(find.text('Away player'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.text('Open detail'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('match detail exposes a retry action after a failed request', (
    tester,
  ) async {
    final request = Completer<Map<String, dynamic>?>();
    final game = Game(
      'PL',
      DateTime(2026, 12, 27),
      'Arsenal',
      'Chelsea',
      St.live,
      source: 'test',
    );
    await tester.pumpWidget(
      MaterialApp(home: DetailPage(game, detailFuture: request.future)),
    );
    await tester.pump();
    request.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Gagal memuat detail pertandingan.'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('matches are grouped without duplicating today live matches', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final today = jakartaNow();
    final yesterday = DateTime(today.year, today.month, today.day - 1, 23, 50);
    final games = [
      Game(
        'PL',
        DateTime(today.year, today.month, today.day, 20),
        'Arsenal',
        'Chelsea',
        St.live,
        hg: 1,
        ag: 0,
        source: 'test',
      ),
      Game(
        'PD',
        yesterday,
        'Real Sociedad',
        'Sevilla',
        St.live,
        hg: 0,
        ag: 0,
        source: 'test',
      ),
      Game(
        'PD',
        DateTime(today.year, today.month, today.day, 21),
        'Barcelona',
        'Real Madrid',
        St.upcoming,
        source: 'test',
      ),
      Game(
        'SA',
        DateTime(2026, 12, 26, 18),
        'Inter Milan',
        'Napoli',
        St.done,
        hg: 2,
        ag: 1,
        source: 'test',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.4)),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            children: [MatchSections(games: games, tab: 3, league: null)],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.text('Sedang berlangsung'), findsOneWidget);
    expect(find.text('Belum dimulai'), findsOneWidget);
    expect(find.text('Sudah dimainkan'), findsOneWidget);
    expect(find.text('Arsenal'), findsOneWidget);
    expect(find.text('Real Sociedad'), findsOneWidget);
    expect(find.text('Barcelona'), findsOneWidget);
    expect(find.text('Inter Milan'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('results and schedule tabs include only their relevant matches', (
    tester,
  ) async {
    final now = jakartaNow();
    final matches = [
      Game(
        'PL',
        now,
        'Live Home',
        'Live Away',
        St.live,
        hg: 1,
        ag: 0,
        source: 'test',
      ),
      Game(
        'PD',
        now,
        'Finished Home',
        'Finished Away',
        St.done,
        hg: 2,
        ag: 1,
        source: 'test',
      ),
      Game(
        'SA',
        addDays(now, 1),
        'Upcoming Home',
        'Upcoming Away',
        St.upcoming,
        source: 'test',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [MatchSections(games: matches, tab: 0, league: null)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Live hari ini'), findsOneWidget);
    expect(find.text('Live Home'), findsOneWidget);
    expect(find.text('Finished Home'), findsOneWidget);
    expect(find.text('Upcoming Home'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [MatchSections(games: matches, tab: 1, league: null)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Live Home'), findsNothing);
    expect(find.text('Finished Home'), findsOneWidget);
    expect(find.text('Upcoming Home'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [MatchSections(games: matches, tab: 2, league: null)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Upcoming Home'), findsOneWidget);
    expect(find.text('Live Home'), findsNothing);
    expect(find.text('Finished Home'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('match stack supports next, undo and schedule refresh', (
    tester,
  ) async {
    Game upcomingGame(String home) => Game(
      'PL',
      DateTime(2026, 12, 27, 20),
      home,
      'Away FC',
      St.upcoming,
      source: 'test',
    );
    Widget screen(List<Game> games) => MaterialApp(
      home: Scaffold(
        body: ListView(
          children: [MatchSections(games: games, tab: 2, league: null)],
        ),
      ),
    );
    final games = [
      upcomingGame('Alpha FC'),
      upcomingGame('Liverpool FC'),
      upcomingGame('City FC'),
    ];

    await tester.pumpWidget(screen(games));
    await tester.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);
    await tester.tap(find.byTooltip('Pertandingan berikutnya'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.text('Liverpool FC'), findsOneWidget);
    await tester.tap(find.byTooltip('Urungkan'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);
    expect(find.text('Alpha FC'), findsOneWidget);

    await tester.fling(
      find.byKey(const ValueKey('interactive-match-card')),
      const Offset(-240, 0),
      900,
    );
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.text('Liverpool FC'), findsOneWidget);

    await tester.pumpWidget(screen([upcomingGame('New FC'), ...games]));
    await tester.pumpAndSettle();
    expect(find.text('3 / 4'), findsOneWidget);
    expect(find.text('Liverpool FC'), findsOneWidget);
  });

  testWidgets('match stack accepts swipes in all four directions', (
    tester,
  ) async {
    final today = jakartaNow();
    final games = [
      for (var index = 0; index < 5; index++)
        Game(
          'PL',
          DateTime(today.year, today.month, today.day, 18 + index),
          'Home $index',
          'Away $index',
          St.upcoming,
          source: 'test',
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [MatchSections(games: games, tab: 2, league: null)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    var expectedPosition = 1;
    for (final direction in const [
      Offset(240, 0),
      Offset(0, -240),
      Offset(-240, 0),
      Offset(0, 240),
    ]) {
      await tester.fling(
        find.byKey(const ValueKey('interactive-match-card')),
        direction,
        900,
      );
      await tester.pumpAndSettle();
      expectedPosition++;
      expect(
        find.text('$expectedPosition / 5'),
        findsOneWidget,
        reason: '$direction',
      );
    }
    await tester.fling(
      find.byKey(const ValueKey('interactive-match-card')),
      const Offset(0, -240),
      900,
    );
    await tester.pumpAndSettle();
    expect(find.text('5 / 5'), findsOneWidget);
    expect(find.text('Semua pertandingan sudah dilihat'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('match stack fits narrow, tablet, and desktop constraints', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final today = jakartaNow();
    final game = Game(
      'PL',
      today,
      'Manchester City',
      'Manchester United',
      St.upcoming,
      source: 'test',
    );

    for (final width in [320.0, 480.0, 768.0, 1280.0]) {
      tester.view.physicalSize = Size(width, 820);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.45)),
            child: child!,
          ),
          home: Scaffold(
            body: ListView(
              children: [
                MatchSections(games: [game], tab: 2, league: null),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Manchester City'), findsOneWidget, reason: '$width px');
      expect(tester.takeException(), isNull, reason: '$width px');
    }
  });

  testWidgets('home navigation adapts from bottom bar to desktop rail', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final result = Result(const [], const []);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(MaterialApp(home: Home(initialResult: result)));
    await tester.pump();
    expect(find.byType(FloatingMatchNavigation), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(
      tester
          .widget<FloatingMatchNavigation>(find.byType(FloatingMatchNavigation))
          .selectedIndex,
      0,
    );

    tester.view.physicalSize = const Size(1280, 900);
    await tester.pumpWidget(MaterialApp(home: Home(initialResult: result)));
    await tester.pump();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(FloatingMatchNavigation), findsNothing);
    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).destinations,
      hasLength(5),
    );
    expect(tester.takeException(), isNull);
  });
}
