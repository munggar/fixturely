import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'notif.dart';
import 'theme.dart';
import 'ui.dart';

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
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_initialize());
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
          await initNotif();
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
      final now = jakartaNow();
      final today = DateTime(now.year, now.month, now.day);
      final result = await fetchGames(
        addDays(today, -3),
        addDays(today, 14),
        force: true,
        onProgress: (completed, total, source) {
          final sourceProgress = total == 0 ? 0.0 : completed / total;
          _setProgress(
            attempt,
            .14 + sourceProgress * .82,
            'Memuat data $source ($completed/$total)',
          );
        },
      );
      if (!mounted || attempt != _attempt) return;
      if (result.successfulSources == 0 || result.games.isEmpty) {
        setState(() {
          _progress = .94;
          _message = result.successfulSources == 0
              ? 'Data pertandingan gagal dimuat'
              : 'Menunggu data pertandingan tersedia';
          _failed = true;
        });
        return;
      }
      setState(() {
        _progress = .98;
        _message = 'Menampilkan jadwal';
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
        _progress = .94;
        _message = 'Data belum siap. Periksa koneksi lalu coba lagi.';
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Fixturely',
    debugShowCheckedModeBanner: false,
    theme: fixturelyTheme(),
    home: _initialResult == null
        ? StartupScreen(
            progress: _progress,
            message: _message,
            failed: _failed,
            onRetry: () => unawaited(_initialize()),
          )
        : Home(initialResult: _initialResult),
  );
}

class Home extends StatefulWidget {
  const Home({super.key, this.initialResult});
  final Result? initialResult;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  int tab = 0;
  String? league;
  DateTime date = jakartaNow();
  late Future<Result> future = widget.initialResult == null
      ? load()
      : Future.value(widget.initialResult);
  Timer? timer;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(seconds: 90), (_) {
      unawaited(_pollAndRefresh());
    });
    unawaited(_pollAndRefresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_pollAndRefresh());
    }
  }

  Future<void> _pollAndRefresh() async {
    if (busy) return;
    busy = true;
    try {
      await poll();
      if (mounted) refresh();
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
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<Result> load({bool force = false}) {
    final n = jakartaNow();
    final today = DateTime(n.year, n.month, n.day);
    final d = DateTime(date.year, date.month, date.day);
    return tab == 2
        ? fetchGames(d, d, force: force)
        : tab == 1
        ? fetchGames(addDays(today, -14), today, force: force)
        : fetchGames(addDays(today, -3), addDays(today, 14), force: force);
  }

  void refresh({bool force = false}) => setState(() {
    future = load(force: force);
  });

  void _selectTab(int index) {
    if (tab == index) return;
    setState(() {
      tab = index;
      league = null;
      future = load();
    });
  }

  Widget chip(String text, String? code) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(text),
      selected: league == code,
      onSelected: (_) => setState(() => league = code),
    ),
  );

  List<Widget> body(Result r) => [
    if (r.errors.isNotEmpty)
      Glass(child: Text('Sebagian sumber gagal:\n${r.errors.join('\n')}')),
    MatchSections(games: r.games, tab: tab, league: league),
  ];

  @override
  Widget build(BuildContext context) {
    final wideLayout = MediaQuery.sizeOf(context).width >= 900;
    const destinations = [
      NavigationDestination(icon: Icon(Icons.home), label: 'Beranda'),
      NavigationDestination(icon: Icon(Icons.scoreboard), label: 'Hasil'),
      NavigationDestination(icon: Icon(Icons.event), label: 'Jadwal'),
    ];
    const railDestinations = [
      NavigationRailDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home),
        label: Text('Beranda'),
      ),
      NavigationRailDestination(
        icon: Icon(Icons.scoreboard_outlined),
        selectedIcon: Icon(Icons.scoreboard),
        label: Text('Hasil'),
      ),
      NavigationRailDestination(
        icon: Icon(Icons.event_outlined),
        selectedIcon: Icon(Icons.event),
        label: Text('Jadwal'),
      ),
    ];
    return Backdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: Semantics(
            label: 'Fixturely',
            child: Image.asset(
              'assets/branding/fixturely_wordmark.png',
              width: 150,
              height: 50,
              fit: BoxFit.contain,
              alignment: Alignment.centerLeft,
            ),
          ),
          actions: [
            if (tab == 2)
              TextButton.icon(
                icon: const Icon(Icons.calendar_month),
                label: Text(ymd(date)),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: date,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (d != null) {
                    date = DateTime(d.year, d.month, d.day);
                    refresh();
                  }
                },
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
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          chip('Semua liga', null),
                          for (final e in leagues.entries)
                            chip(e.value.$1, e.key),
                        ],
                      ),
                    ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: () async {
                          refresh(force: true);
                          await future;
                        },
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 240),
                          reverseDuration: const Duration(milliseconds: 160),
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
                            key: ValueKey('$tab-$league-${ymd(date)}'),
                            future: future,
                            initialData: widget.initialResult,
                            builder: (_, s) {
                              if (s.connectionState != ConnectionState.done) {
                                return const Center(
                                  key: ValueKey('loading'),
                                  child: CircularProgressIndicator(),
                                );
                              }
                              return ListView(
                                key: const ValueKey('matches'),
                                padding: const EdgeInsets.all(16),
                                children: s.hasData
                                    ? body(s.data!)
                                    : [
                                        Text(
                                          s.hasError
                                              ? 'Gagal memuat: ${s.error}'
                                              : 'Gagal memuat. Tarik untuk mencoba lagi.',
                                        ),
                                      ],
                              );
                            },
                          ),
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
                  backgroundColor: FixturelyTokens.surface.withValues(
                    alpha: .48,
                  ),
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
            : NavigationBar(
                selectedIndex: tab,
                onDestinationSelected: _selectTab,
                destinations: destinations,
              ),
      ),
    );
  }
}
