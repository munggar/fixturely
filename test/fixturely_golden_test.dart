import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fixturely/api.dart';
import 'package:fixturely/match_date_filter.dart';
import 'package:fixturely/theme.dart';
import 'package:fixturely/ui.dart';

void main() {
  testWidgets('Fixturely mobile dashboard liquid navigation golden', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final today = jakartaNow();
    final game = Game(
      'PD',
      DateTime(today.year, today.month, today.day, 21),
      'Real Madrid',
      'Barcelona',
      St.live,
      hg: 2,
      ag: 1,
      source: 'test fixture',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: fixturelyTheme(brightness: Brightness.dark),
        home: Backdrop(
          child: Scaffold(
            extendBody: true,
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: FixturelyTokens.navy.withValues(alpha: .88),
              title: Image.asset(
                'assets/branding/fixturely_wordmark.png',
                width: 142,
                height: 48,
                fit: BoxFit.contain,
                alignment: Alignment.centerLeft,
              ),
              actions: [
                IconButton(
                  onPressed: () {},
                  tooltip: 'Muat ulang pertandingan',
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            body: Column(
              children: [
                MatchDateFilterBar(
                  value: MatchDateFilter.all,
                  onChanged: (_) {},
                ),
                LeagueFilterBar(
                  items: const [
                    MapEntry('Semua liga', null),
                    MapEntry('Premier League', 'PL'),
                    MapEntry('La Liga', 'PD'),
                    MapEntry('Serie A', 'SA'),
                    MapEntry('Bundesliga', 'BL1'),
                    MapEntry('Ligue 1', 'FL1'),
                  ],
                  selected: null,
                  onSelected: (_) {},
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
                    children: [
                      MatchSections(games: [game], tab: 0, league: null),
                    ],
                  ),
                ),
              ],
            ),
            bottomNavigationBar: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: FloatingMatchNavigation(
                  selectedIndex: 0,
                  liveMatchAvailable: false,
                  onSelected: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Real Madrid'), findsOneWidget);
    expect(find.text('Barcelona'), findsOneWidget);
    expect(find.byType(FloatingMatchNavigation), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/fixturely_home_390x844.png'),
    );
  });
}
