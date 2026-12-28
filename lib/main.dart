import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'notif.dart';
import 'theme.dart';
import 'ui.dart';
import 'match_date_filter.dart';

List<Game> favoriteFixtures(Iterable<Game> games, Set<String> favoriteTeams) =>
    games
        .where(
          (game) => favoriteTeams.any(
            (team) => sameTeam(team, game.home) || sameTeam(team, game.away),
          ),
        )
        .toList();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FixturelyApp());
}

class FixturelyApp extends StatefulWidget {
  const FixturelyApp({super.key});

  @override
  State<FixturelyApp> createState() => _FixturelyAppState();
}

class _FixturelyAppState extends State<FixturelyApp> {
  Result? _initialResult;
  double _progress = .02;
  String _message = 'Menyiapkan Fixturely';
  bool _failed = false;
  bool _notificationsReady = false;
  bool _darkMode = true;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreThemePreference());
    unawaited(_initialize());
  }

  Future<void> _restoreThemePreference() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final savedMode = preferences.getBool('fixturely_dark_mode') ?? true;
      if (mounted && savedMode != _darkMode) {
        setState(() => _darkMode = savedMode);
      }
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Fixturely theme preference',
        ),
      );
    }
  }

  Future<void> _setDarkMode(bool enabled) async {
    if (_darkMode != enabled) setState(() => _darkMode = enabled);
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool('fixturely_dark_mode', enabled);
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Fixturely theme preference',
        ),
      );
    }
  }

  void _setProgress(int attempt, double progress, String message) {
    if (!mounted || attempt != _attempt) return;
    setState(() {
      _progress = progress.clamp(0.02, .96).toDouble();
      _message = message;
      _failed = false;
    });
  }

  Future<void> _initialize() async {
    final attempt = ++_attempt;
    _setProgress(attempt, .04, 'Memuat konfigurasi');
    try {
      await initApiConfig();
      _setProgress(attempt, .1, 'Menyiapkan notifikasi');
      if (!_notificationsReady) {
        try {
          await initNotif().timeout(const Duration(seconds: 4));
        } catch (error, stackTrace) {
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: error,
              stack: stackTrace,
              library: 'Fixturely notifications initialization',
            ),
          );
        } finally {
          _notificationsReady = true;
        }
      }
      _setProgress(attempt, .14, 'Mengambil jadwal pertandingan');
      _setProgress(attempt, .16, 'Menghubungi penyedia pertandingan');
      // Show a useful near-term schedule first. The full two-season archive is
      // loaded by Home after its first frame so a slow provider cannot hold the
      // splash screen or make the first interaction feel frozen.
      final now = jakartaNow();
      final today = DateTime(now.year, now.month, now.day);
      final range = (addDays(today, -3), addDays(today, 14));
      final result = await fetchGames(
        range.$1,
        range.$2,
        onProgress: (completed, total, source) {
          final sourceProgress = total == 0 ? 0.0 : completed / total;
          _setProgress(
            attempt,
            .14 + sourceProgress * .82,
            'Memuat data $source ($completed/$total)',
          );
        },
      ).timeout(const Duration(seconds: 20));
      if (!mounted || attempt != _attempt) return;
      if (result.successfulSources == 0 && result.games.isEmpty) {
        final errors = result.errors.isEmpty
            ? const ['Sumber data pertandingan belum tersedia.']
            : result.errors;
        setState(() {
          _progress = 1;
          _message = 'Data belum tersedia · aplikasi tetap dibuka';
          _initialResult = Result(const [], errors);
          _failed = false;
        });
        return;
      }
      setState(() {
        _progress = .98;
        _message = result.games.isEmpty
            ? 'Belum ada pertandingan untuk ditampilkan'
            : 'Menampilkan jadwal';
        _initialResult = result;
      });
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || attempt != _attempt) return;
      setState(() => _progress = 1);
    } catch (error, stackTrace) {
      if (!mounted || attempt != _attempt) return;
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Fixturely startup',
        ),
      );
      setState(() {
        _progress = 1;
        _message = 'Data belum tersedia · aplikasi tetap dibuka';
        _initialResult = Result(const [], [error.toString()]);
        _failed = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Fixturely',
    debugShowCheckedModeBanner: false,
    theme: fixturelyTheme(brightness: Brightness.light),
    darkTheme: fixturelyTheme(brightness: Brightness.dark),
    themeMode: _darkMode ? ThemeMode.dark : ThemeMode.light,
    home: _initialResult == null
        ? StartupScreen(
            progress: _progress,
            message: _message,
            failed: _failed,
            onRetry: () => unawaited(_initialize()),
          )
        : Home(
            initialResult: _initialResult,
            loadArchiveInBackground: true,
            isDarkMode: _darkMode,
            onThemeChanged: (enabled) => unawaited(_setDarkMode(enabled)),
          ),
  );
}

class Home extends StatefulWidget {
  const Home({
    super.key,
    this.initialResult,
    this.loadArchiveInBackground = false,
    this.isDarkMode = true,
    this.onThemeChanged,
  });
  final Result? initialResult;
  final bool loadArchiveInBackground;
  final bool isDarkMode;
  final ValueChanged<bool>? onThemeChanged;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  int tab = 0;
  String? league;
  late Future<Result> future = widget.initialResult == null
      ? load()
      : Future.value(widget.initialResult);
  Timer? timer;
  bool busy = false;
  bool? _localDarkMode;
  bool _stackedCards = true;
  MatchDateFilter _dateFilter = MatchDateFilter.all;
  StreamSubscription<MatchUpdate>? _matchSubscription;
  MatchFeedWatch? _feedWatch;
  String? _activeQueryKey;
  Result? _realtimeResult;
  Result? _retainedResult;
  bool _archiveLoading = false;
  bool _archiveFailed = false;
  int _archiveLoadToken = 0;

  bool get _darkMode => _localDarkMode ?? widget.isDarkMode;

  @override
  void initState() {
    super.initState();
    _retainedResult = widget.initialResult;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_restoreCardLayoutPreference());
    unawaited(_restoreDateFilterPreference());
    _matchSubscription = matchUpdates.listen((update) {
      if (!mounted || update.key != _activeQueryKey) return;
      setState(() {
        _realtimeResult = update.result;
        if (tab == 0 && _dateFilter.preset == MatchDatePreset.all) {
          _archiveLoading = false;
          _archiveFailed = false;
          _retainedResult = update.result;
        }
      });
    });
    _startMatchWatch();
    if (widget.loadArchiveInBackground) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadAllDatesArchive());
      });
    }
    timer = Timer.periodic(const Duration(seconds: 90), (_) {
      unawaited(_pollAndRefresh());
    });
    unawaited(_pollAndRefresh());
  }

  Future<void> _restoreCardLayoutPreference() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final stacked = preferences.getBool('fixturely_stacked_cards') ?? true;
      if (mounted && stacked != _stackedCards) {
        setState(() => _stackedCards = stacked);
      }
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Fixturely card layout preference',
        ),
      );
    }
  }

  Future<void> _setStackedCards(bool stacked) async {
    if (_stackedCards != stacked) setState(() => _stackedCards = stacked);
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool('fixturely_stacked_cards', stacked);
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Fixturely card layout preference',
        ),
      );
    }
  }

  Future<void> _restoreDateFilterPreference() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final restored = MatchDateFilter.decode(
        preferences.getString('fixturely_date_filter'),
      );
      if (!mounted || restored.encode() == _dateFilter.encode()) return;
      setState(() {
        _archiveLoadToken++;
        _dateFilter = restored;
        _archiveLoading = false;
        _archiveFailed = false;
        _realtimeResult = null;
        future = load();
      });
      _startMatchWatch();
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Fixturely date filter preference',
        ),
      );
    }
  }

  Future<void> _setDateFilter(MatchDateFilter filter) async {
    if (filter.encode() == _dateFilter.encode()) return;
    setState(() {
      _archiveLoadToken++;
      _dateFilter = filter;
      _archiveLoading = false;
      _archiveFailed = false;
      _realtimeResult = null;
      future = load();
    });
    _startMatchWatch();
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString('fixturely_date_filter', filter.encode());
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Fixturely date filter preference',
        ),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_pollAndRefresh());
      _startMatchWatch();
    }
  }

  Future<void> _pollAndRefresh() async {
    if (busy) return;
    busy = true;
    try {
      await poll();
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Fixturely background refresh',
        ),
      );
    } finally {
      busy = false;
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    unawaited(_matchSubscription?.cancel());
    unawaited(_feedWatch?.close());
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<Result> load({bool force = false}) {
    if (tab == 4) return Future.value(Result(const [], const []));
    final range = _dateFilter.resolve(tab: tab);
    _activeQueryKey = gameQueryKey(range.$1, range.$2);
    return fetchGames(range.$1, range.$2, force: force);
  }

  Future<void> _loadAllDatesArchive() async {
    if (tab != 0 || _dateFilter.preset != MatchDatePreset.all) return;
    final range = MatchDateFilter.all.resolve(tab: 0);
    final key = gameQueryKey(range.$1, range.$2);
    if (_activeQueryKey != key) return;
    final token = ++_archiveLoadToken;
    setState(() {
      _archiveLoading = true;
      _archiveFailed = false;
    });
    try {
      final result = await fetchGames(
        range.$1,
        range.$2,
      ).timeout(const Duration(seconds: 90));
      if (!mounted) return;
      if (token != _archiveLoadToken) return;
      if (tab != 0 ||
          _dateFilter.preset != MatchDatePreset.all ||
          _activeQueryKey != key) {
        setState(() => _archiveLoading = false);
        return;
      }
      final hasData = result.games.isNotEmpty || result.successfulSources > 0;
      setState(() {
        _archiveLoading = false;
        _archiveFailed = !hasData;
        if (hasData) {
          _realtimeResult = result;
          _retainedResult = result;
        }
      });
    } catch (_) {
      if (!mounted) return;
      if (token != _archiveLoadToken) return;
      setState(() {
        _archiveLoading = false;
        _archiveFailed =
            tab == 0 &&
            _dateFilter.preset == MatchDatePreset.all &&
            _activeQueryKey == key;
      });
    }
  }

  void _startMatchWatch() {
    if (tab == 4) {
      unawaited(_feedWatch?.close());
      _feedWatch = null;
      return;
    }
    final range = _dateFilter.resolve(tab: tab);
    _activeQueryKey = gameQueryKey(range.$1, range.$2);
    unawaited(_feedWatch?.close());
    _feedWatch = watchMatchRange(range.$1, range.$2);
  }

  void _selectTab(int index) {
    if (tab == index) return;
    setState(() {
      _archiveLoadToken++;
      tab = index;
      _archiveLoading = false;
      _archiveFailed = false;
      _realtimeResult = null;
      future = load();
    });
    _startMatchWatch();
  }

  void _setTheme(bool darkMode) {
    final onChanged = widget.onThemeChanged;
    if (onChanged != null) {
      onChanged(darkMode);
    } else {
      setState(() => _localDarkMode = darkMode);
    }
  }

  Future<void> _refreshMatches() async {
    if (tab >= 4) return;
    final next = load(force: true);
    setState(() {
      _realtimeResult = null;
      future = next;
    });
    await next;
  }

  List<Widget> body(Result r) => [
    if (tab == 0 &&
        _dateFilter.preset == MatchDatePreset.all &&
        (_archiveLoading || _archiveFailed))
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Glass(
          child: Row(
            children: [
              Icon(
                _archiveFailed ? Icons.cloud_off_outlined : Icons.sync_rounded,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _archiveFailed
                      ? 'Arsip belum tersedia. Jadwal terbaru tetap ditampilkan.'
                      : 'Memuat arsip pertandingan di latar belakang…',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              if (_archiveFailed)
                IconButton(
                  tooltip: 'Coba muat arsip lagi',
                  onPressed: () => unawaited(_loadAllDatesArchive()),
                  icon: const Icon(Icons.refresh_rounded),
                ),
            ],
          ),
        ),
      ),
    if (r.syncedAt != null)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            Icon(
              r.cacheState == 'local-stale' || r.cacheState == 'stale'
                  ? Icons.cloud_off_outlined
                  : Icons.sync_rounded,
              size: 15,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 6),
            Text(
              r.cacheState == 'local-stale' || r.cacheState == 'stale'
                  ? 'Menampilkan data tersimpan · sinkronisasi berjalan'
                  : 'Diperbarui ${_formatSyncTime(r.syncedAt!)} WIB',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    if (r.errors.isNotEmpty)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Glass(
          child: Row(
            children: [
              const Icon(
                Icons.cloud_sync_outlined,
                color: FixturelyTokens.mint,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  r.availableSources.isEmpty
                      ? 'Sebagian sumber data sedang tidak tersedia.'
                      : 'Data dimuat dari ${r.availableSources.join(', ')}. Sebagian sumber terlambat.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              IconButton(
                tooltip: 'Detail status sumber data',
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Status sumber data'),
                    content: SingleChildScrollView(
                      child: Text(r.errors.join('\n')),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Tutup'),
                      ),
                    ],
                  ),
                ),
                icon: const Icon(Icons.info_outline_rounded),
              ),
            ],
          ),
        ),
      ),
    if (tab == 3)
      ValueListenableBuilder<Set<String>>(
        valueListenable: favs,
        builder: (context, favorites, _) {
          if (favorites.isEmpty) {
            return const _EmptyFavorites();
          }
          final favoriteGames = favoriteFixtures(r.games, favorites);
          if (favoriteGames.isEmpty) {
            return const _NoFavoriteFixtures();
          }
          return MatchSections(
            games: favoriteGames,
            tab: 3,
            league: league,
            stackedCards: _stackedCards,
            onStackedCardsChanged: _setStackedCards,
          );
        },
      )
    else
      MatchSections(
        games: r.games,
        tab: tab,
        league: league,
        stackedCards: _stackedCards,
        onStackedCardsChanged: _setStackedCards,
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final wideLayout = MediaQuery.sizeOf(context).width >= 900;
    const railDestinations = [
      NavigationRailDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home_rounded),
        label: Text('Beranda'),
      ),
      NavigationRailDestination(
        icon: Icon(Icons.scoreboard_outlined),
        selectedIcon: Icon(Icons.scoreboard_rounded),
        label: Text('Hasil'),
      ),
      NavigationRailDestination(
        icon: Icon(Icons.event_outlined),
        selectedIcon: Icon(Icons.event_rounded),
        label: Text('Jadwal'),
      ),
      NavigationRailDestination(
        icon: Icon(Icons.favorite_border_rounded),
        selectedIcon: Icon(Icons.favorite_rounded),
        label: Text('Favorit'),
      ),
      NavigationRailDestination(
        icon: Icon(Icons.settings_outlined),
        selectedIcon: Icon(Icons.settings_rounded),
        label: Text('Pengaturan'),
      ),
    ];
    final liveMatches =
        (_realtimeResult ?? _retainedResult)?.games.any(
          (game) => game.st == St.live,
        ) ??
        false;
    return Backdrop(
      child: Scaffold(
        // Reserve a real footer lane for the floating glass navigation. The
        // previous body extension let cards and section headings scroll under it.
        extendBody: false,
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: _darkMode
              ? FixturelyTokens.navy.withValues(alpha: .88)
              : FixturelyTokens.lightSurface.withValues(alpha: .96),
          title: Semantics(
            label: 'Fixturely',
            child: Image.asset(
              _darkMode
                  ? 'assets/branding/fixturely_wordmark.png'
                  : 'assets/branding/fixturely_wordmark_light.png',
              width: 142,
              height: 42,
              fit: BoxFit.contain,
              alignment: Alignment.centerLeft,
            ),
          ),
          actions: [
            if (tab < 4)
              IconButton(
                tooltip: 'Muat ulang pertandingan',
                onPressed: () => unawaited(_refreshMatches()),
                icon: const Icon(Icons.refresh_rounded),
              ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final content = Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 840),
                child: Column(
                  children: [
                    if (tab != 4) ...[
                      MatchDateFilterBar(
                        value: _dateFilter,
                        onChanged: (filter) =>
                            unawaited(_setDateFilter(filter)),
                      ),
                      LeagueFilterBar(
                        items: [
                          const MapEntry('Semua liga', null),
                          for (final entry in leagues.entries)
                            MapEntry(entry.value.$1, entry.key),
                        ],
                        selected: league,
                        onSelected: (value) => setState(() => league = value),
                      ),
                    ],
                    Expanded(
                      child: tab == 4
                          ? _SettingsPage(
                              isDarkMode: _darkMode,
                              onThemeChanged: _setTheme,
                            )
                          : AnimatedSwitcher(
                              duration: const Duration(milliseconds: 240),
                              reverseDuration: const Duration(
                                milliseconds: 160,
                              ),
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeInCubic,
                              transitionBuilder: (child, animation) =>
                                  FadeTransition(
                                    opacity: animation,
                                    child: SlideTransition(
                                      position: Tween<Offset>(
                                        begin: const Offset(0, .012),
                                        end: Offset.zero,
                                      ).animate(animation),
                                      child: child,
                                    ),
                                  ),
                              child: FutureBuilder<Result>(
                                future: future,
                                initialData: widget.initialResult,
                                builder: (_, s) {
                                  final receivedResult =
                                      _realtimeResult ?? s.data;
                                  if (receivedResult != null &&
                                      (receivedResult.successfulSources > 0 ||
                                          receivedResult.games.isNotEmpty)) {
                                    _retainedResult = receivedResult;
                                  }
                                  final failedEmptyResult =
                                      receivedResult != null &&
                                      receivedResult.successfulSources == 0 &&
                                      receivedResult.games.isEmpty;
                                  final currentResult =
                                      failedEmptyResult &&
                                          _retainedResult != null
                                      ? Result(
                                          _retainedResult!.games,
                                          receivedResult.errors,
                                          successfulSources: _retainedResult!
                                              .successfulSources,
                                          availableSources:
                                              _retainedResult!.availableSources,
                                          syncedAt: _retainedResult!.syncedAt,
                                          cacheState: 'local-stale',
                                        )
                                      : receivedResult ?? _retainedResult;
                                  if (currentResult == null &&
                                      s.connectionState !=
                                          ConnectionState.done) {
                                    return const Center(
                                      key: ValueKey('loading'),
                                      child: CircularProgressIndicator(),
                                    );
                                  }
                                  if (currentResult == null) {
                                    return Center(
                                      child: Text(
                                        s.hasError
                                            ? 'Gagal memuat pertandingan: ${s.error}'
                                            : 'Data pertandingan belum tersedia.',
                                        textAlign: TextAlign.center,
                                      ),
                                    );
                                  }
                                  final visibleResult = Result(
                                    currentResult.games
                                        .where(
                                          (game) => _dateFilter.includes(
                                            game,
                                            tab: tab,
                                          ),
                                        )
                                        .toList(),
                                    currentResult.errors,
                                    successfulSources:
                                        currentResult.successfulSources,
                                    availableSources:
                                        currentResult.availableSources,
                                    syncedAt: currentResult.syncedAt,
                                    cacheState: currentResult.cacheState,
                                  );
                                  return ListView(
                                    key: ValueKey('matches-$tab'),
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      16,
                                      16,
                                      24,
                                    ),
                                    children: body(visibleResult),
                                  );
                                },
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            );
            if (!wideLayout) return content;
            return Row(
              children: [
                NavigationRail(
                  selectedIndex: tab,
                  extended: constraints.maxWidth >= 1180,
                  backgroundColor: _darkMode
                      ? FixturelyTokens.surface.withValues(alpha: .48)
                      : FixturelyTokens.lightSurface,
                  onDestinationSelected: _selectTab,
                  destinations: railDestinations,
                ),
                const VerticalDivider(width: 1),
                Expanded(child: content),
              ],
            );
          },
        ),
        bottomNavigationBar: wideLayout
            ? null
            : SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 6, 0, 8),
                  child: FloatingMatchNavigation(
                    selectedIndex: tab,
                    liveMatchAvailable: liveMatches,
                    onSelected: _selectTab,
                  ),
                ),
              ),
      ),
    );
  }
}

String _formatSyncTime(DateTime time) {
  final local = jakartaTime(time);
  return '${'${local.hour}'.padLeft(2, '0')}:${'${local.minute}'.padLeft(2, '0')}';
}

class _SettingsPage extends StatelessWidget {
  const _SettingsPage({required this.isDarkMode, required this.onThemeChanged});

  final bool isDarkMode;
  final ValueChanged<bool> onThemeChanged;

  @override
  Widget build(BuildContext context) => ListView(
    key: const ValueKey('settings-page'),
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
    children: [
      Text('Pengaturan', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 6),
      Text(
        'Atur tampilan Fixturely sesuai kenyamananmu.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      const SizedBox(height: 20),
      Glass(
        child: SwitchListTile.adaptive(
          key: const ValueKey('theme-mode-switch'),
          contentPadding: EdgeInsets.zero,
          secondary: Icon(
            isDarkMode ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
            color: FixturelyTokens.mint,
          ),
          title: Text(
            'Mode gelap',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text(
            isDarkMode ? 'Tema gelap sedang aktif' : 'Tema terang sedang aktif',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: .7),
            ),
          ),
          value: isDarkMode,
          activeTrackColor: FixturelyTokens.mint,
          activeThumbColor: isDarkMode
              ? FixturelyTokens.navy
              : FixturelyTokens.lightInk,
          onChanged: onThemeChanged,
        ),
      ),
    ],
  );
}

class _EmptyFavorites extends StatelessWidget {
  const _EmptyFavorites();

  @override
  Widget build(BuildContext context) => Glass(
    child: Row(
      children: [
        const Icon(Icons.favorite_border_rounded, color: FixturelyTokens.mint),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Belum ada tim favorit',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Simpan tim dari detail pertandingan untuk melihat jadwalnya di sini.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: .72),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _NoFavoriteFixtures extends StatelessWidget {
  const _NoFavoriteFixtures();

  @override
  Widget build(BuildContext context) => Glass(
    child: Row(
      children: [
        const Icon(Icons.event_busy_outlined, color: FixturelyTokens.mint),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            'Belum ada pertandingan tim favorit pada rentang tanggal ini.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: .72),
            ),
          ),
        ),
      ],
    ),
  );
}
