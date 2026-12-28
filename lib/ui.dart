import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'lineup.dart';
import 'notif.dart';
import 'team_logo_catalog.dart';
import 'theme.dart';

const mint = FixturelyTokens.mint;

class Backdrop extends StatelessWidget {
  const Backdrop({super.key, required this.child, this.forceDark = false});
  final Widget child;
  final bool forceDark;
  Widget orb(Alignment a, Color c, double opacity) => Align(
    alignment: a,
    child: Container(
      width: 340,
      height: 340,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            c.withValues(alpha: opacity),
            c.withValues(alpha: 0),
          ],
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final dark = forceDark || Theme.of(context).brightness == Brightness.dark;
    final opacity = dark ? .34 : .12;
    return Container(
      color: dark ? FixturelyTokens.navy : FixturelyTokens.lightCanvas,
      child: Stack(
        fit: StackFit.expand,
        children: [
          orb(const Alignment(-1.5, -.9), FixturelyTokens.mint, opacity),
          orb(
            const Alignment(1.5, .65),
            dark ? FixturelyTokens.blue : FixturelyTokens.lightBlue,
            opacity,
          ),
          child,
        ],
      ),
    );
  }
}

class StartupScreen extends StatelessWidget {
  const StartupScreen({
    super.key,
    required this.progress,
    required this.message,
    required this.failed,
    required this.onRetry,
  });

  final double progress;
  final String message;
  final bool failed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final value = progress.clamp(0.0, 1.0).toDouble();
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return Backdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final logoWidth = math.min(132.0, constraints.maxWidth * .44);
              final sectionGap = constraints.maxHeight < 520 ? 16.0 : 22.0;
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 16,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TweenAnimationBuilder<double>(
                          tween: Tween<double>(
                            begin: reduceMotion ? 1 : .94,
                            end: 1,
                          ),
                          duration: reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 480),
                          curve: Curves.easeOutCubic,
                          builder: (context, scale, child) => Opacity(
                            opacity: scale,
                            child: Transform.scale(scale: scale, child: child),
                          ),
                          child: Center(
                            child: Image.asset(
                              Theme.of(context).brightness == Brightness.dark
                                  ? 'assets/branding/fixturely_wordmark.png'
                                  : 'assets/branding/fixturely_wordmark_light.png',
                              width: logoWidth,
                              height: logoWidth / 3,
                              fit: BoxFit.contain,
                              semanticLabel: 'Fixturely',
                            ),
                          ),
                        ),
                        SizedBox(height: sectionGap),
                        AnimatedSwitcher(
                          duration: reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 180),
                          switchInCurve: Curves.easeOutCubic,
                          child: Text(
                            message,
                            key: ValueKey(message),
                            textAlign: TextAlign.center,
                            semanticsLabel: message,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface
                                  .withValues(alpha: .72),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  value: value,
                                  minHeight: 8,
                                  backgroundColor: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: .1),
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(mint),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            _ProgressPercent((value * 100).round()),
                          ],
                        ),
                        if (failed) ...[
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: onRetry,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Coba lagi'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ProgressPercent extends StatelessWidget {
  const _ProgressPercent(this.value);

  final int value;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final label = '$value%';
    return AnimatedSwitcher(
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 140),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: Offset(0, child.key == ValueKey(label) ? .28 : -.22),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: Text(
        label,
        key: ValueKey(label),
        style: const TextStyle(
          fontFeatures: [FontFeature.tabularFigures()],
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(FixturelyTokens.radiusPanel),
        child: Material(
          color: dark
              ? FixturelyTokens.surface.withValues(alpha: .92)
              : FixturelyTokens.lightSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(FixturelyTokens.radiusPanel),
            side: BorderSide(
              color: dark
                  ? Colors.white.withValues(alpha: .14)
                  : FixturelyTokens.lightBorder,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(16), child: child),
          ),
        ),
      ),
    );
  }
}

class TeamBadge extends StatelessWidget {
  const TeamBadge({
    super.key,
    required this.game,
    required this.team,
    required this.side,
    this.logoUrl,
    this.size = 38,
    this.heroEnabled = true,
  });

  final Game game;
  final String team;
  final String side;
  final String? logoUrl;
  final double size;
  final bool heroEnabled;

  String get _initials {
    final words = team.trim().split(RegExp(r'\s+'));
    if (words.length == 1) {
      final word = words.first;
      return (word.length <= 2 ? word : word.substring(0, 2)).toUpperCase();
    }
    return '${words.first[0]}${words.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final fallback = Center(
      child: Text(
        _initials,
        style: TextStyle(
          color: mint,
          fontSize: size * .3,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    late Widget Function() catalogLogo;
    Widget networkLogo(String url, {required bool isCatalogFallback}) {
      final uri = Uri.tryParse(url);
      final isEspnLogo = uri?.host == 'a.espncdn.com';
      final decodeSize = (size * MediaQuery.devicePixelRatioOf(context))
          .round()
          .clamp(48, 256)
          .toInt();
      return Image.network(
        url,
        fit: BoxFit.contain,
        width: size,
        height: size,
        cacheWidth: decodeSize,
        cacheHeight: decodeSize,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        webHtmlElementStrategy: isEspnLogo
            ? WebHtmlElementStrategy.fallback
            : WebHtmlElementStrategy.never,
        errorBuilder: (context, error, stackTrace) {
          return isCatalogFallback ? fallback : catalogLogo();
        },
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded) return child;
          return AnimatedSwitcher(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 180),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: frame == null
                ? _LogoSkeleton(key: const ValueKey('logo-loading'), size: size)
                : KeyedSubtree(key: const ValueKey('team-logo'), child: child),
          );
        },
      );
    }

    catalogLogo = () => FutureBuilder<String?>(
      future: TeamLogoCatalog.find(game.league, team),
      builder: (context, snapshot) {
        final url = snapshot.data;
        if (url != null) {
          return networkLogo(url, isCatalogFallback: true);
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return _LogoSkeleton(size: size);
        }
        return fallback;
      },
    );

    final badge = SizedBox(
      width: size,
      height: size,
      child: logoUrl == null
          ? catalogLogo()
          : networkLogo(logoUrl!, isCatalogFallback: false),
    );
    return Semantics(
      label: '$team logo',
      image: true,
      child: HeroMode(
        enabled: heroEnabled && !reduceMotion,
        child: Hero(
          tag: '${game.key}:$side',
          child: Material(color: Colors.transparent, child: badge),
        ),
      ),
    );
  }
}

class _LogoSkeleton extends StatelessWidget {
  const _LogoSkeleton({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Center(
    child: Builder(
      builder: (context) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return Container(
          width: size * .7,
          height: size * .7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? const [Color(0xFF294151), Color(0xFF172A39)]
                  : const [Color(0xFFF2F3F7), Color(0xFFE2E6EF)],
            ),
            border: Border.all(
              color: Theme.of(context).dividerColor.withValues(alpha: .7),
            ),
          ),
        );
      },
    ),
  );
}

class _ScoreTicker extends StatelessWidget {
  const _ScoreTicker(this.score);

  final int? score;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final value = score?.toString() ?? '-';
    return SizedBox(
      width: 34,
      child: AnimatedSwitcher(
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 420),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          final eased = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: eased,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: Offset(0, child.key == ValueKey(value) ? .65 : -.4),
                end: Offset.zero,
              ).animate(eased),
              child: ScaleTransition(
                scale: Tween<double>(begin: .88, end: 1).animate(eased),
                child: child,
              ),
            ),
          );
        },
        child: Text(
          value,
          key: ValueKey(value),
          textAlign: TextAlign.right,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: 23,
            fontWeight: FontWeight.w800,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

class _CountTicker extends StatelessWidget {
  const _CountTicker(this.count, {required this.color});

  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final label = '$count';
    return AnimatedSwitcher(
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: Offset(0, child.key == ValueKey(label) ? .5 : -.35),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: Text(
        label,
        key: ValueKey(label),
        style: TextStyle(
          color: color,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _ScrambleLabel extends StatefulWidget {
  const _ScrambleLabel(this.text);

  final String text;

  @override
  State<_ScrambleLabel> createState() => _ScrambleLabelState();
}

class _ScrambleLabelState extends State<_ScrambleLabel>
    with SingleTickerProviderStateMixin {
  static const _alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  late final AnimationController _controller;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _controller.value = 1;
      _started = true;
    } else if (!_started) {
      _started = true;
      unawaited(_controller.forward());
    }
  }

  @override
  void didUpdateWidget(covariant _ScrambleLabel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text == widget.text) return;
    if (MediaQuery.of(context).disableAnimations) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  String _visibleText(double progress) {
    final settled = (progress * widget.text.length).floor();
    final step = (progress * 36).floor();
    return List.generate(widget.text.length, (index) {
      final character = widget.text[index];
      if (character == ' ' || index < settled) return character;
      return _alphabet[(index * 11 + step) % _alphabet.length];
    }).join();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.text,
    child: ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (_, _) => Text(
          _visibleText(_controller.value),
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
      ),
    ),
  );
}

class MatchCard extends StatelessWidget {
  const MatchCard(
    this.g, {
    super.key,
    this.interactive = true,
    this.featured = false,
    this.heroEnabled = true,
    this.statusOverride,
  });

  final Game g;
  final bool interactive;
  final bool featured;
  final bool heroEnabled;
  final String? statusOverride;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final t = g.time;
    final time =
        '${t.hour.toString().padLeft(2, '0')}:'
        '${t.minute.toString().padLeft(2, '0')}';
    final status =
        statusOverride ??
        switch (g.st) {
          St.live => 'LIVE',
          St.done => 'SELESAI',
          St.off => 'DITUNDA',
          St.upcoming => time,
        };
    final statusColor = statusOverride == 'HT'
        ? (dark ? FixturelyTokens.blue : FixturelyTokens.lightBlue)
        : switch (g.st) {
            St.live =>
              dark ? FixturelyTokens.liveRed : FixturelyTokens.lightLiveRed,
            St.done => FixturelyTokens.mint,
            St.off => dark ? FixturelyTokens.muted : FixturelyTokens.lightMuted,
            St.upcoming =>
              dark ? FixturelyTokens.blue : FixturelyTokens.lightBlue,
          };

    Widget teamRow(String name, String? logo, String side, int? score) => Row(
      children: [
        TeamBadge(
          game: g,
          team: name,
          side: side,
          logoUrl: logo,
          heroEnabled: heroEnabled,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        _ScoreTicker(score),
      ],
    );

    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(FixturelyTokens.radiusCard),
        child: Material(
          color: dark
              ? FixturelyTokens.surface.withValues(alpha: .94)
              : FixturelyTokens.lightSurface,
          child: InkWell(
            onTap: interactive
                ? () => Navigator.of(context).push<void>(
                    PageRouteBuilder<void>(
                      transitionDuration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 360),
                      reverseTransitionDuration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 320),
                      pageBuilder: (_, _, _) => DetailPage(g),
                      transitionsBuilder: (_, animation, _, child) {
                        final curved = CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOutCubic,
                          reverseCurve: Curves.easeInCubic,
                        );
                        return FadeTransition(
                          opacity: curved,
                          child: ScaleTransition(
                            scale: Tween<double>(
                              begin: .985,
                              end: 1,
                            ).animate(curved),
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, .018),
                                end: Offset.zero,
                              ).animate(curved),
                              child: child,
                            ),
                          ),
                        );
                      },
                    ),
                  )
                : null,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                border: Border.all(
                  color:
                      (featured
                              ? statusColor
                              : Theme.of(context).colorScheme.onSurface)
                          .withValues(alpha: featured ? .38 : .1),
                ),
                borderRadius: BorderRadius.circular(20),
                gradient: featured
                    ? LinearGradient(
                        colors: dark
                            ? const [Color(0xFF193C3C), Color(0xFF172A39)]
                            : const [Color(0xFFE8F3EE), Color(0xFFF8FAF8)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : null,
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          leagues[g.league]?.$1 ?? g.league,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: dark
                                ? FixturelyTokens.muted
                                : FixturelyTokens.lightMuted,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '${t.day}/${t.month}',
                        style: TextStyle(
                          color: dark
                              ? FixturelyTokens.muted
                              : FixturelyTokens.lightMuted,
                          fontSize: 12,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (g.st != St.upcoming) ...[
                        const SizedBox(width: 6),
                        Text(
                          time,
                          style: TextStyle(
                            color: dark
                                ? FixturelyTokens.muted
                                : FixturelyTokens.lightMuted,
                            fontSize: 12,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                      const SizedBox(width: 8),
                      if (g.st == St.live) ...[
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: statusColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        status,
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  teamRow(g.home, g.homeLogo, 'home', g.hg),
                  const SizedBox(height: 8),
                  teamRow(g.away, g.awayLogo, 'away', g.ag),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class FloatingMatchNavigation extends StatefulWidget {
  const FloatingMatchNavigation({
    super.key,
    required this.selectedIndex,
    required this.liveMatchAvailable,
    required this.onSelected,
  });

  final int selectedIndex;
  final bool liveMatchAvailable;
  final ValueChanged<int> onSelected;

  @override
  State<FloatingMatchNavigation> createState() =>
      _FloatingMatchNavigationState();
}

class _FloatingMatchNavigationState extends State<FloatingMatchNavigation>
    with TickerProviderStateMixin {
  late final AnimationController _controller;
  late int _fromIndex;

  static const _labels = [
    'Beranda',
    'Hasil',
    'Jadwal',
    'Favorit',
    'Pengaturan',
  ];
  static const _icons = [
    (Icons.home_outlined, Icons.home_rounded),
    (Icons.scoreboard_outlined, Icons.scoreboard_rounded),
    (Icons.event_outlined, Icons.event_rounded),
    (Icons.favorite_border_rounded, Icons.favorite_rounded),
    (Icons.settings_outlined, Icons.settings_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _fromIndex = widget.selectedIndex;
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
      value: 1,
    );
  }

  @override
  void didUpdateWidget(covariant FloatingMatchNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex == widget.selectedIndex) return;
    _fromIndex = oldWidget.selectedIndex;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: 74,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Container(
              height: 74,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(32),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? .32 : .12),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                  BoxShadow(
                    color: FixturelyTokens.mint.withValues(alpha: .08),
                    blurRadius: 24,
                    spreadRadius: -8,
                  ),
                ],
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    if (dark) ...[
                      Colors.white.withValues(alpha: .28),
                      FixturelyTokens.mint.withValues(alpha: .18),
                      Colors.white.withValues(alpha: .08),
                    ] else ...[
                      Colors.white.withValues(alpha: .94),
                      FixturelyTokens.lightBlue.withValues(alpha: .12),
                      FixturelyTokens.lightSurface.withValues(alpha: .86),
                    ],
                  ],
                ),
              ),
              padding: const EdgeInsets.all(1),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(31),
                child: BackdropFilter(
                  // Large backdrop blurs are costly on low-end Android GPUs.
                  // The translucent surface and highlight keep the glass look.
                  filter: ImageFilter.blur(
                    sigmaX: defaultTargetPlatform == TargetPlatform.android
                        ? 1.5
                        : 16,
                    sigmaY: defaultTargetPlatform == TargetPlatform.android
                        ? 1.5
                        : 16,
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final itemWidth = constraints.maxWidth / _labels.length;
                      return Container(
                        decoration: BoxDecoration(
                          color: dark
                              ? FixturelyTokens.navy.withValues(alpha: .79)
                              : FixturelyTokens.lightSurface.withValues(
                                  alpha: .84,
                                ),
                          borderRadius: BorderRadius.circular(31),
                        ),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned(
                              top: 1,
                              left: 28,
                              right: 28,
                              height: 1,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Colors.transparent,
                                      Colors.white.withValues(alpha: .45),
                                      Colors.transparent,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            AnimatedBuilder(
                              animation: _controller,
                              builder: (context, _) {
                                final raw = _controller.value;
                                final eased = reduceMotion
                                    ? 1.0
                                    : Curves.elasticOut
                                          .transform(raw)
                                          .clamp(-.035, 1.035);
                                final center =
                                    (_fromIndex +
                                            (widget.selectedIndex -
                                                    _fromIndex) *
                                                eased) *
                                        itemWidth +
                                    itemWidth / 2;
                                final stretch =
                                    reduceMotion || !_controller.isAnimating
                                    ? 0.0
                                    : math.sin(math.pi * raw) * 10;
                                final width = itemWidth - 7 + stretch;
                                return Positioned(
                                  left: center - width / 2,
                                  top: 6,
                                  width: width,
                                  height: 60,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(25),
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          if (dark) ...[
                                            Colors.white.withValues(alpha: .19),
                                            FixturelyTokens.mint.withValues(
                                              alpha: .11,
                                            ),
                                            Colors.white.withValues(
                                              alpha: .055,
                                            ),
                                          ] else ...[
                                            FixturelyTokens.mint.withValues(
                                              alpha: .56,
                                            ),
                                            FixturelyTokens.mint.withValues(
                                              alpha: .28,
                                            ),
                                            FixturelyTokens.mint.withValues(
                                              alpha: .18,
                                            ),
                                          ],
                                        ],
                                      ),
                                      border: Border.all(
                                        color: dark
                                            ? Colors.white.withValues(
                                                alpha: .19,
                                              )
                                            : FixturelyTokens.lightBlue
                                                  .withValues(alpha: .22),
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: FixturelyTokens.mint
                                              .withValues(alpha: .13),
                                          blurRadius: 14,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                            Row(
                              children: [
                                for (
                                  var index = 0;
                                  index < _labels.length;
                                  index++
                                )
                                  Expanded(
                                    child: _navigationItem(
                                      index,
                                      reduceMotion,
                                      itemWidth,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _navigationItem(int index, bool reduceMotion, double itemWidth) {
    final selected = widget.selectedIndex == index;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final unselected = dark
        ? Colors.white.withValues(alpha: .72)
        : FixturelyTokens.lightMuted;
    return Semantics(
      button: true,
      selected: selected,
      label: _labels[index],
      child: InkWell(
        borderRadius: BorderRadius.circular(25),
        onTap: () => widget.onSelected(index),
        child: SizedBox(
          height: 72,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  final bounce = selected && !reduceMotion
                      ? (Curves.elasticOut.transform(_controller.value) - 1) *
                            .1
                      : 0.0;
                  return Transform.scale(
                    scale: selected ? 1.07 + bounce : 1,
                    child: child,
                  );
                },
                child: SizedBox(
                  width: 30,
                  height: 28,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        selected ? _icons[index].$2 : _icons[index].$1,
                        size: itemWidth < 62 ? 20 : 22,
                        color: selected
                            ? (dark
                                  ? FixturelyTokens.mint
                                  : FixturelyTokens.lightInk)
                            : unselected,
                      ),
                      if (index == 0 && widget.liveMatchAvailable)
                        const Positioned(
                          top: 0,
                          right: 0,
                          child: _LivePulseDot(
                            key: ValueKey('live-navigation-indicator'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 3),
              SizedBox(
                width: itemWidth - 8,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: AnimatedDefaultTextStyle(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    curve: Curves.easeOut,
                    style: TextStyle(
                      color: selected
                          ? (dark
                                ? FixturelyTokens.mint
                                : FixturelyTokens.lightInk)
                          : unselected,
                      fontSize: itemWidth < 62 ? 9.5 : 10.5,
                      height: 1,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                    child: Text(
                      _labels[index],
                      maxLines: 1,
                      softWrap: false,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LivePulseDot extends StatefulWidget {
  const _LivePulseDot({super.key});

  @override
  State<_LivePulseDot> createState() => _LivePulseDotState();
}

class _LivePulseDotState extends State<_LivePulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = .45;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Ada pertandingan live',
    child: AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Transform.scale(
        scale: .84 + _controller.value * .25,
        child: Opacity(
          opacity: .65 + _controller.value * .35,
          child: Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: FixturelyTokens.liveRed,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: FixturelyTokens.liveRed.withValues(alpha: .62),
                  blurRadius: 6,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class LeagueFilterBar extends StatefulWidget {
  const LeagueFilterBar({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
  });

  final List<MapEntry<String, String?>> items;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  State<LeagueFilterBar> createState() => _LeagueFilterBarState();
}

class _LeagueFilterBarState extends State<LeagueFilterBar> {
  final _scrollController = ScrollController();
  final _keys = <String?, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    _ensureSelectedVisible();
  }

  @override
  void didUpdateWidget(covariant LeagueFilterBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) _ensureSelectedVisible();
  }

  void _ensureSelectedVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final selectedKey = _keys[widget.selected];
      final selectedContext = selectedKey?.currentContext;
      if (selectedContext == null) return;
      Scrollable.ensureVisible(
        selectedContext,
        alignment: .5,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    controller: _scrollController,
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      children: [
        for (final item in widget.items)
          Padding(
            key: _keys.putIfAbsent(item.value, GlobalKey.new),
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(item.key),
              selected: widget.selected == item.value,
              onSelected: (_) => widget.onSelected(item.value),
            ),
          ),
      ],
    ),
  );
}

class MatchSections extends StatelessWidget {
  const MatchSections({
    super.key,
    required this.games,
    required this.tab,
    required this.league,
    this.stackedCards = true,
    this.onStackedCardsChanged,
  });

  final List<Game> games;
  final int tab;
  final String? league;
  final bool stackedCards;
  final ValueChanged<bool>? onStackedCardsChanged;

  @override
  Widget build(BuildContext context) {
    final matches = games
        .where((game) => league == null || game.league == league)
        .toList();
    // Provider and cache results are already newest-first. Sorting each group
    // again on every rebuild adds avoidable work for large historical ranges.
    var newestFirst = true;
    for (var index = 1; index < matches.length; index++) {
      if (matches[index - 1].time.isBefore(matches[index].time)) {
        newestFirst = false;
        break;
      }
    }
    if (!newestFirst) matches.sort((a, b) => b.time.compareTo(a.time));
    final live = matches.where((game) => game.st == St.live).toList();
    final now = jakartaNow();
    final liveToday = live
        .where(
          (game) =>
              game.time.year == now.year &&
              game.time.month == now.month &&
              game.time.day == now.day,
        )
        .toList();
    final liveTodayKeys = liveToday.map((game) => game.key).toSet();
    final liveOutsideFeatured = live
        .where((game) => !liveTodayKeys.contains(game.key))
        .toList();
    final upcoming = matches.where((game) => game.st == St.upcoming).toList();
    final finished = matches.where((game) => game.st == St.done).toList();
    final postponed = matches.where((game) => game.st == St.off).toList();
    final sections = <Widget>[];

    if ((tab == 0 || tab == 3) && liveToday.isNotEmpty) {
      sections.add(
        _MatchSection(
          title: 'Live hari ini',
          games: liveToday,
          live: true,
          heroEnabled: false,
          stackedCards: stackedCards,
          onStackedCardsChanged: onStackedCardsChanged,
        ),
      );
    }

    if (tab == 1) {
      if (finished.isNotEmpty) {
        sections.add(
          _MatchSection(
            title: 'Hasil pertandingan',
            games: finished,
            stackedCards: stackedCards,
            onStackedCardsChanged: onStackedCardsChanged,
          ),
        );
      }
    } else if (tab == 2) {
      if (upcoming.isNotEmpty) {
        sections.add(
          _MatchSection(
            title: 'Akan datang',
            games: upcoming,
            stackedCards: stackedCards,
            onStackedCardsChanged: onStackedCardsChanged,
          ),
        );
      }
      if (postponed.isNotEmpty) {
        sections.add(
          _MatchSection(
            title: 'Ditunda',
            games: postponed,
            stackedCards: stackedCards,
            onStackedCardsChanged: onStackedCardsChanged,
          ),
        );
      }
    } else {
      if (liveOutsideFeatured.isNotEmpty) {
        sections.add(
          _MatchSection(
            title: 'Sedang berlangsung',
            games: liveOutsideFeatured,
            live: true,
            stackedCards: stackedCards,
            onStackedCardsChanged: onStackedCardsChanged,
          ),
        );
      }
      if (upcoming.isNotEmpty) {
        sections.add(
          _MatchSection(
            title: 'Belum dimulai',
            games: upcoming,
            stackedCards: stackedCards,
            onStackedCardsChanged: onStackedCardsChanged,
          ),
        );
      }
      if (finished.isNotEmpty) {
        sections.add(
          _MatchSection(
            title: 'Sudah dimainkan',
            games: finished,
            stackedCards: stackedCards,
            onStackedCardsChanged: onStackedCardsChanged,
          ),
        );
      }
      if (postponed.isNotEmpty) {
        sections.add(
          _MatchSection(
            title: 'Ditunda',
            games: postponed,
            stackedCards: stackedCards,
            onStackedCardsChanged: onStackedCardsChanged,
          ),
        );
      }
    }

    if (sections.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Text(
          switch (tab) {
            0 => 'Belum ada pertandingan hari ini.',
            1 => 'Belum ada hasil pertandingan.',
            2 => 'Belum ada jadwal pertandingan.',
            3 => 'Tidak ada pertandingan favorit pada periode ini.',
            _ => 'Pertandingan tidak tersedia.',
          },
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface
                .withValues(alpha: .72),
          ),
        ),
      );
    }
    return Column(children: sections);
  }
}

class _MatchSection extends StatelessWidget {
  const _MatchSection({
    required this.title,
    required this.games,
    this.live = false,
    this.heroEnabled = true,
    required this.stackedCards,
    this.onStackedCardsChanged,
  });

  final String title;
  final List<Game> games;
  final bool live;
  final bool heroEnabled;
  final bool stackedCards;
  final ValueChanged<bool>? onStackedCardsChanged;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: AnimatedSize(
        duration: duration,
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: _ScrambleLabel(title)),
                IconButton(
                  tooltip: stackedCards
                      ? 'Tampilkan sebagai daftar'
                      : 'Tampilkan sebagai kartu bertumpuk',
                  onPressed: onStackedCardsChanged == null
                      ? null
                      : () => onStackedCardsChanged!(!stackedCards),
                  icon: AnimatedSwitcher(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    child: Icon(
                      stackedCards
                          ? Icons.view_agenda_outlined
                          : Icons.layers_outlined,
                      key: ValueKey(stackedCards),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: live
                        ? (dark
                              ? const Color(0x33FF716B)
                              : FixturelyTokens.lightLiveRed.withValues(
                                  alpha: .12,
                                ))
                        : (dark ? Colors.white : FixturelyTokens.lightInk)
                              .withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: _CountTicker(
                    games.length,
                    color: live
                        ? (dark
                              ? const Color(0xFFFF9994)
                              : FixturelyTokens.lightLiveRed)
                        : (dark ? Colors.white70 : FixturelyTokens.lightMuted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _InteractiveMatchStack(
              games: games,
              featured: live,
              heroEnabled: heroEnabled,
              stacked: stackedCards,
            ),
          ],
        ),
      ),
    );
  }
}

class _InteractiveMatchStack extends StatefulWidget {
  const _InteractiveMatchStack({
    required this.games,
    required this.featured,
    required this.heroEnabled,
    required this.stacked,
  });

  final List<Game> games;
  final bool featured;
  final bool heroEnabled;
  final bool stacked;

  @override
  State<_InteractiveMatchStack> createState() => _InteractiveMatchStackState();
}

class _InteractiveMatchStackState extends State<_InteractiveMatchStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spring = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  final List<int> _history = [];
  Offset _drag = Offset.zero;
  Offset _exitDirection = Offset.zero;
  int _index = 0;
  int _visibleListCount = 20;
  bool _exiting = false;
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.of(context).disableAnimations;
  }

  @override
  void didUpdateWidget(covariant _InteractiveMatchStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newKeys = widget.games.map((game) => game.key).toList();
    int findReplacement(Game oldGame) {
      final exactKey = newKeys.indexOf(oldGame.key);
      if (exactKey >= 0) return exactKey;
      return widget.games.indexWhere(
        (candidate) =>
            candidate.league == oldGame.league &&
            sameTeam(candidate.home, oldGame.home) &&
            sameTeam(candidate.away, oldGame.away),
      );
    }

    final oldKeys = oldWidget.games.map((game) => game.key).toList();
    var changed = oldKeys.length != newKeys.length;
    if (!changed) {
      for (var index = 0; index < oldKeys.length; index++) {
        if (oldKeys[index] != newKeys[index]) {
          changed = true;
          break;
        }
      }
    }
    if (changed) {
      _visibleListCount = 20;
      final wasEnded = _index >= oldKeys.length && oldKeys.isNotEmpty;
      final currentKey = wasEnded || oldKeys.isEmpty
          ? null
          : oldKeys[_index.clamp(0, oldKeys.length - 1)];
      final historyKeys = [
        for (final index in _history)
          if (index >= 0 && index < oldKeys.length) oldKeys[index],
      ];
      _spring.stop();
      _drag = Offset.zero;
      final oldCurrent = currentKey == null
          ? null
          : oldWidget.games[_index.clamp(0, oldWidget.games.length - 1)];
      final currentIndex = oldCurrent == null
          ? -1
          : findReplacement(oldCurrent);
      _index = wasEnded
          ? newKeys.length
          : currentIndex >= 0
          ? currentIndex
          : 0;
      _history.clear();
      for (
        var historyPosition = 0;
        historyPosition < historyKeys.length;
        historyPosition++
      ) {
        final oldKey = historyKeys[historyPosition];
        final oldIndex = oldKeys.indexOf(oldKey);
        final index = oldIndex < 0
            ? -1
            : findReplacement(oldWidget.games[oldIndex]);
        if (index >= 0) _history.add(index);
      }
      _exiting = false;
    } else {
      _index = _index.clamp(0, widget.games.length).toInt();
    }
  }

  @override
  void dispose() {
    _spring.dispose();
    super.dispose();
  }

  void _animateBack() {
    _exiting = false;
    _spring
      ..stop()
      ..value = 0;
    if (_reduceMotion) {
      setState(() => _drag = Offset.zero);
      return;
    }
    _spring
        .animateWith(
          SpringSimulation(
            const SpringDescription(mass: 1, stiffness: 420, damping: 34),
            0,
            1,
            0,
          ),
        )
        .whenComplete(() {
          if (mounted) setState(() => _drag = Offset.zero);
        });
  }

  void _advance() {
    if (_index >= widget.games.length) return;
    final hasNext = _index + 1 < widget.games.length;
    final enterOffset = hasNext && !_reduceMotion
        ? -_exitDirection * 24
        : Offset.zero;
    _spring
      ..stop()
      ..value = 0;
    setState(() {
      _history.add(_index);
      _index++;
      _drag = enterOffset;
      _exiting = false;
    });
    if (enterOffset == Offset.zero) return;
    _spring
        .animateWith(
          SpringSimulation(
            const SpringDescription(mass: 1, stiffness: 420, damping: 34),
            0,
            1,
            0,
          ),
        )
        .whenComplete(() {
          if (mounted) setState(() => _drag = Offset.zero);
        });
  }

  void _startExit(Offset direction, double velocity, Size size) {
    if (_reduceMotion) {
      _advance();
      return;
    }
    _exitDirection = direction;
    _exiting = true;
    _spring
      ..stop()
      ..value = 0;
    final axisSize = direction.dx.abs() > direction.dy.abs()
        ? size.width
        : size.height;
    _spring
        .animateWith(
          SpringSimulation(
            const SpringDescription(mass: 1, stiffness: 420, damping: 34),
            0,
            1,
            (velocity / axisSize).clamp(-4.0, 4.0),
          ),
        )
        .whenComplete(() {
          if (mounted && _exiting) _advance();
        });
  }

  void _onDragEnd(DragEndDetails details, Size size) {
    if (widget.games.length < 2 || _index >= widget.games.length) {
      _animateBack();
      return;
    }
    final velocity = details.velocity.pixelsPerSecond;
    final primary = _drag.distance;
    final speed = velocity.distance;
    final threshold = math.min(size.width, size.height) * .24;
    if (primary < threshold && speed < 720) {
      _animateBack();
      return;
    }
    final vector = speed >= 720 ? velocity : _drag;
    final direction = vector.distance == 0
        ? const Offset(0, -1)
        : vector / vector.distance;
    _startExit(direction, speed >= 720 ? speed : 0, size);
  }

  void _onDragStart(DragStartDetails details) {
    _spring.stop();
    _spring.value = 0;
    _exiting = false;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_reduceMotion) return;
    setState(() => _drag += details.delta);
  }

  void _next() {
    if (_index >= widget.games.length) return;
    if (_reduceMotion) {
      _advance();
      return;
    }
    setState(() {
      _drag = const Offset(0, -10);
      _exitDirection = const Offset(0, -1);
      _exiting = true;
    });
    _spring
      ..stop()
      ..value = 0;
    _spring
        .animateWith(
          SpringSimulation(
            const SpringDescription(mass: 1, stiffness: 420, damping: 34),
            0,
            1,
            0,
          ),
        )
        .whenComplete(() {
          if (mounted && _exiting) _advance();
        });
  }

  void _previous() {
    if (_index <= 0) return;
    setState(() {
      _index--;
      if (_history.isNotEmpty && _history.last == _index) _history.removeLast();
      _drag = Offset.zero;
      _exiting = false;
    });
  }

  void _undo() {
    if (_history.isEmpty) return;
    setState(() {
      _index = _history.removeLast();
      _drag = Offset.zero;
      _exiting = false;
    });
  }

  Widget _underCard({required int depth}) => Positioned.fill(
    child: IgnorePointer(
      child: Transform.translate(
        offset: Offset(-_drag.dx * .035 / depth, -_drag.dy * .025 / depth),
        child: Padding(
          padding: EdgeInsets.fromLTRB(depth * 14, depth * 7, depth * 14, 1),
          child: Builder(
            builder: (context) {
              final dark = Theme.of(context).brightness == Brightness.dark;
              return DecoratedBox(
                decoration: BoxDecoration(
                  color: dark
                      ? (depth == 1
                            ? const Color(0xFF193441)
                            : const Color(0xFF132A38))
                      : (depth == 1
                            ? const Color(0xFFE7EAF2)
                            : const Color(0xFFF0F1F5)),
                  borderRadius: BorderRadius.circular(
                    FixturelyTokens.radiusCard,
                  ),
                  border: Border.all(color: Theme.of(context).dividerColor),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? .12 : .055),
                      blurRadius: 14,
                      offset: const Offset(0, 7),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: .985, end: 1).animate(animation),
          child: child,
        ),
      ),
      child: widget.stacked ? _buildStacked() : _buildList(),
    );
  }

  Widget _buildList() {
    final visibleGames = widget.games.take(_visibleListCount);
    return Column(
      key: const ValueKey('normal-match-list'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final game in visibleGames)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: MatchCard(
              game,
              key: ValueKey('normal:${game.key}'),
              featured: widget.featured,
              heroEnabled: widget.heroEnabled,
            ),
          ),
        if (widget.games.length > _visibleListCount)
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 12),
            child: OutlinedButton.icon(
              onPressed: () => setState(() {
                _visibleListCount = math
                    .min(widget.games.length, _visibleListCount + 20)
                    .toInt();
              }),
              icon: const Icon(Icons.expand_more_rounded),
              label: Text(
                'Muat 20 pertandingan lagi · '
                '${widget.games.length - _visibleListCount} tersisa',
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildStacked() {
    final games = widget.games;
    final ended = games.isNotEmpty && _index >= games.length;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final dotDuration = _reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final stackHeight =
            (availableWidth * .38).clamp(184.0, 220.0) +
            ((textScale - 1) * 38).clamp(0.0, 36.0);
        return Column(
          children: [
            SizedBox(
              height: stackHeight,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = Size(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  return Stack(
                    clipBehavior: Clip.none,
                    fit: StackFit.expand,
                    children: [
                      if (games.length > 2 && !ended) _underCard(depth: 2),
                      if (games.length > 1 && !ended) _underCard(depth: 1),
                      if (games.isEmpty)
                        _stackMessage('Tidak ada pertandingan di bagian ini')
                      else if (ended)
                        _stackMessage('Semua pertandingan sudah dilihat')
                      else
                        AnimatedBuilder(
                          animation: _spring,
                          builder: (context, _) {
                            final springProgress = _spring.value;
                            final offset = _exiting
                                ? _drag +
                                      _exitDirection *
                                          (size.longestSide *
                                              1.35 *
                                              springProgress)
                                : _drag * (1 - springProgress);
                            final rotation = _reduceMotion
                                ? 0.0
                                : (offset.dx / size.width * .08).clamp(
                                    -.08,
                                    .08,
                                  );
                            return GestureDetector(
                              key: const ValueKey('interactive-match-card'),
                              behavior: HitTestBehavior.opaque,
                              onHorizontalDragStart: _onDragStart,
                              onVerticalDragStart: _onDragStart,
                              onHorizontalDragUpdate: _onDragUpdate,
                              onVerticalDragUpdate: _onDragUpdate,
                              onHorizontalDragEnd: (details) =>
                                  _onDragEnd(details, size),
                              onVerticalDragEnd: (details) =>
                                  _onDragEnd(details, size),
                              onHorizontalDragCancel: _animateBack,
                              onVerticalDragCancel: _animateBack,
                              child: Transform.translate(
                                offset: _reduceMotion ? Offset.zero : offset,
                                child: Transform.rotate(
                                  angle: rotation,
                                  child: Transform.scale(
                                    scale:
                                        1 -
                                        (offset.distance /
                                                size.longestSide *
                                                .025)
                                            .clamp(0.0, .025),
                                    child: MatchCard(
                                      games[_index],
                                      key: ValueKey(games[_index].key),
                                      featured: widget.featured,
                                      heroEnabled: widget.heroEnabled,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  );
                },
              ),
            ),
            if (games.isNotEmpty) ...[
              const SizedBox(height: 2),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Pertandingan sebelumnya',
                    onPressed: _index > 0 ? _previous : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  AnimatedContainer(
                    duration: dotDuration,
                    width: 16,
                    height: 6,
                    decoration: BoxDecoration(
                      color: mint,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    ended
                        ? '${games.length} / ${games.length}'
                        : '${_index + 1} / ${games.length}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: .72),
                      fontSize: 12,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Pertandingan berikutnya',
                    onPressed: ended ? null : _next,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                  IconButton(
                    tooltip: 'Urungkan',
                    onPressed: _history.isEmpty ? null : _undo,
                    icon: const Icon(Icons.undo_rounded, size: 18),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _stackMessage(String message) => Builder(
    builder: (context) => Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: .78),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .12),
        ),
      ),
      child: Text(
        message,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .72),
        ),
      ),
    ),
  );
}

class MatchLineupView extends StatefulWidget {
  const MatchLineupView({
    super.key,
    required this.game,
    required this.lineups,
    this.source,
  });

  final Game game;
  final List lineups;
  final String? source;

  @override
  State<MatchLineupView> createState() => _MatchLineupViewState();
}

class _MatchLineupViewState extends State<MatchLineupView>
    with AutomaticKeepAliveClientMixin {
  int selectedSide = 0;

  Map<String, dynamic>? _lineupForSide(List<Map> candidates) {
    final targetName = selectedSide == 0 ? widget.game.home : widget.game.away;
    final otherName = selectedSide == 0 ? widget.game.away : widget.game.home;
    final matches = <Map<String, dynamic>>[];
    final exact = <Map<String, dynamic>>[];
    for (final raw in candidates) {
      final candidate = Map<String, dynamic>.from(raw);
      final team = candidate['team'];
      final name = team is Map ? '${team['name'] ?? ''}'.trim() : '';
      if (name.isEmpty || sameTeam(name, otherName)) continue;
      if (sameTeam(name, targetName)) {
        matches.add(candidate);
        if (name.toLowerCase() == targetName.trim().toLowerCase()) {
          exact.add(candidate);
        }
      }
    }
    if (exact.length == 1) return exact.single;
    if (exact.length > 1 || matches.length != 1) return null;
    return matches.single;
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final validLineups = widget.lineups.whereType<Map>().toList();
    final activeLineup = _lineupForSide(validLineups);
    final targetName = selectedSide == 0 ? widget.game.home : widget.game.away;
    final lineup = activeLineup;
    final team = Map<String, dynamic>.from(lineup?['team'] as Map? ?? const {});
    final name = '${team['name'] ?? targetName}';
    final formation = '${lineup?['formation'] ?? ''}'.trim();
    final starters = normalizeLineupPlayers(lineup?['startXI']);
    final substitutes = normalizeLineupPlayers(lineup?['substitutes']);
    final isHome = selectedSide == 0;
    final logo =
        '${team['logo'] ?? (isHome ? widget.game.homeLogo : widget.game.awayLogo) ?? ''}';
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Susunan pemain',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: .07),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: .12),
                ),
              ),
              child: Text(
                '${starters.length}/11 starter',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: .72),
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: Row(
            children: [
              Expanded(
                child: _LineupTeamChoice(
                  label: 'Home',
                  name: widget.game.home,
                  selected: selectedSide == 0,
                  onTap: () => setState(() => selectedSide = 0),
                ),
              ),
              Expanded(
                child: _LineupTeamChoice(
                  label: 'Away',
                  name: widget.game.away,
                  selected: selectedSide == 1,
                  onTap: () => setState(() => selectedSide = 1),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 320),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(.03, 0),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: lineup == null
              ? const _LineupEmptyCard(
                  key: ValueKey('lineup-unavailable'),
                  message: 'Susunan pemain untuk tim ini belum dirilis oleh penyedia data.',
                )
              : Column(
                  key: ValueKey('$selectedSide:$formation'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Theme.of(context).dividerColor,
                        ),
                      ),
                      child: Row(
                        children: [
                          TeamBadge(
                            game: widget.game,
                            team: name,
                            side: isHome ? 'home' : 'away',
                            logoUrl: logo.isEmpty ? null : logo,
                            size: 40,
                            heroEnabled: false,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  formation.isEmpty
                                      ? 'Formasi belum tersedia'
                                      : 'Formasi $formation',
                                  style: const TextStyle(
                                    color: mint,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if ((widget.source ?? lineup['source'])
                                        is String &&
                                    '${widget.source ?? lineup['source']}'
                                        .trim()
                                        .isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    'Data: ${widget.source ?? lineup['source']}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: .54),
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Icon(
                            Icons.sports_soccer_rounded,
                            color: Theme.of(context).colorScheme.onSurface
                                .withValues(alpha: .65),
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _FootballPitch(
                      key: ValueKey('pitch:$selectedSide'),
                      players: starters,
                      formation: formation,
                      accent: isHome
                          ? const Color(0xFF85F1D0)
                          : const Color(0xFF90B9FF),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Pemain Cadangan',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          '${substitutes.length} pemain',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface
                                .withValues(alpha: .6),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (substitutes.isEmpty)
                      const _LineupEmptyCard(
                        message: 'Daftar pemain cadangan belum tersedia dari sumber data.',
                      )
                    else
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final columns = constraints.maxWidth >= 560 ? 3 : 2;
                          final width =
                              (constraints.maxWidth - (columns - 1) * 8) /
                              columns;
                          return Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final player in substitutes)
                                SizedBox(
                                  width: width,
                                  child: _SubstituteTile(player: player),
                                ),
                            ],
                          );
                        },
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _LineupTeamChoice extends StatelessWidget {
  const _LineupTeamChoice({
    required this.label,
    required this.name,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected
            ? (dark
                  ? const Color(0xFF31584E)
                  : FixturelyTokens.mint.withValues(alpha: .48))
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
            child: Column(
              children: [
                Text(
                  label.toUpperCase(),
                  style: TextStyle(
                    color: selected
                        ? (dark ? mint : FixturelyTokens.lightInk)
                        : Theme.of(context).colorScheme.onSurface
                              .withValues(alpha: .54),
                    fontWeight: FontWeight.w900,
                    fontSize: 9,
                    letterSpacing: .8,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  name,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: selected ? 1 : .72),
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FootballPitch extends StatelessWidget {
  const _FootballPitch({
    super.key,
    required this.players,
    required this.formation,
    required this.accent,
  });
  final List<LineupPlayer> players;
  final String formation;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final layout = buildLineupLayout(players, formation);
    if (players.isEmpty) {
      return const _LineupEmptyCard(
        message: 'Starter belum tersedia dari sumber data.',
      );
    }
    if (!layout.canVisualize) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (layout.message != null)
            _LineupEmptyCard(message: layout.message!),
          const SizedBox(height: 8),
          for (var i = 0; i < players.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: _SubstituteTile(player: players[i]),
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (layout.message != null) ...[
          _LineupInfoBanner(message: layout.message!),
          const SizedBox(height: 8),
        ],
        AspectRatio(
          aspectRatio: .69,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF236B4C),
                    Color(0xFF1B6045),
                    Color(0xFF19563F),
                  ],
                ),
              ),
              child: Stack(
                children: [
                  Positioned.fill(child: CustomPaint(painter: _PitchPainter())),
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 12,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          if (!layout.usesCoordinates)
                            for (var i = 0; i < layout.rows.length; i++)
                              _PitchPlayerRow(
                                players: layout.rows[i],
                                accent: accent,
                                index: i,
                              ),
                        ],
                      ),
                    ),
                  ),
                  if (layout.usesCoordinates)
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(25, 25, 25, 25),
                        child: LayoutBuilder(
                          builder: (context, constraints) => Stack(
                            clipBehavior: Clip.none,
                            children: [
                              for (final player in players)
                                if (normalizedPitchPoint(player, players)
                                    case final point?)
                                  Positioned(
                                    left: point.$1 * constraints.maxWidth - 25,
                                    top: point.$2 * constraints.maxHeight - 27,
                                    width: 50,
                                    child: _PitchPlayer(
                                      player: player,
                                      accent: accent,
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PitchPlayerRow extends StatelessWidget {
  const _PitchPlayerRow({
    required this.players,
    required this.accent,
    required this.index,
  });
  final List<LineupPlayer> players;
  final Color accent;
  final int index;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [
      for (final player in players)
        Expanded(
          child: _PitchPlayer(
            player: player,
            accent: accent,
            key: ValueKey('${player.id ?? player.name}:$index'),
          ),
        ),
    ],
  );
}

class _PitchPlayer extends StatelessWidget {
  const _PitchPlayer({super.key, required this.player, required this.accent});
  final LineupPlayer player;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final number = player.number;
    final name = player.name.isEmpty ? 'Nama tidak tersedia' : player.name;
    final photo = player.photoUrl ?? '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 38,
          height: 38,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: _JerseyPainter(accent)),
              if (photo.startsWith('https://'))
                ClipPath(
                  clipper: _JerseyClipper(),
                  child: Image.network(
                    photo,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.expand(),
                  ),
                ),
              Center(child: _playerNumber(number, accent)),
            ],
          ),
        ),
        const SizedBox(height: 3),
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 9,
            fontWeight: FontWeight.w700,
            shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
          ),
        ),
        if (player.position.isNotEmpty)
          Text(
            player.position,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: .72),
              fontSize: 8,
            ),
          ),
      ],
    );
  }
}

class _JerseyClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => _jerseyPath(size);

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _JerseyPainter extends CustomPainter {
  const _JerseyPainter(this.accent);
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _jerseyPath(size);
    canvas.drawShadow(path, Colors.black.withValues(alpha: .38), 3, true);
    canvas.drawPath(path, Paint()..color = const Color(0xF0142821));
    canvas.drawPath(
      path,
      Paint()
        ..color = accent.withValues(alpha: .9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _JerseyPainter oldDelegate) =>
      oldDelegate.accent != accent;
}

Path _jerseyPath(Size size) {
  final w = size.width;
  final h = size.height;
  return Path()
    ..moveTo(w * .27, h * .08)
    ..lineTo(w * .14, h * .18)
    ..lineTo(w * .02, h * .39)
    ..lineTo(w * .15, h * .48)
    ..lineTo(w * .24, h * .36)
    ..lineTo(w * .24, h * .93)
    ..quadraticBezierTo(w * .5, h * 1.02, w * .76, h * .93)
    ..lineTo(w * .76, h * .36)
    ..lineTo(w * .85, h * .48)
    ..lineTo(w * .98, h * .39)
    ..lineTo(w * .86, h * .18)
    ..lineTo(w * .73, h * .08)
    ..quadraticBezierTo(w * .5, h * .25, w * .27, h * .08)
    ..close();
}

class _LineupInfoBanner extends StatelessWidget {
  const _LineupInfoBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: dark
            ? const Color(0xFF203C3A)
            : FixturelyTokens.mint.withValues(alpha: .24),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: mint.withValues(alpha: .18)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, size: 16, color: mint),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: .72),
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Widget _playerNumber(String number, Color accent) => Center(
  child: Text(
    number.isEmpty ? '•' : number,
    style: TextStyle(color: accent, fontWeight: FontWeight.w900, fontSize: 13),
  ),
);

class _SubstituteTile extends StatelessWidget {
  const _SubstituteTile({required this.player});
  final LineupPlayer player;

  @override
  Widget build(BuildContext context) {
    final name = player.name.isEmpty ? 'Nama tidak tersedia' : player.name;
    final number = player.number;
    final position = player.position;
    final photo = player.photoUrl ?? '';
    return Container(
      constraints: const BoxConstraints(minHeight: 66),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Row(
        children: [
          ClipOval(
            child: photo.startsWith('https://')
                ? Image.network(
                    photo,
                    width: 36,
                    height: 36,
                    fit: BoxFit.cover,
                    errorBuilder: (context, _, _) =>
                        _numberBadge(number, context),
                  )
                : _numberBadge(number, context),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  position.isEmpty ? 'Posisi tidak tersedia' : position,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: .6),
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _numberBadge(String number, BuildContext context) => Container(
    width: 36,
    height: 36,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF29483E)
          : FixturelyTokens.lightRaisedSurface,
      shape: BoxShape.circle,
    ),
    child: Text(
      number.isEmpty ? '—' : number,
      style: TextStyle(
        color: Theme.of(context).brightness == Brightness.dark
            ? mint
            : FixturelyTokens.lightInk,
        fontSize: 12,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _LineupEmptyCard extends StatelessWidget {
  const _LineupEmptyCard({super.key, required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: Theme.of(context).dividerColor),
    ),
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .72),
      ),
    ),
  );
}

class _PitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final stripe = Paint()..color = Colors.white.withValues(alpha: .035);
    for (var i = 0; i < 8; i++) {
      if (i.isEven) {
        canvas.drawRect(
          Rect.fromLTWH(0, size.height * i / 8, size.width, size.height / 8),
          stripe,
        );
      }
    }
    final line = Paint()
      ..color = Colors.white.withValues(alpha: .42)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15;
    final fill = Paint()..color = Colors.white.withValues(alpha: .035);
    final outer = Rect.fromLTWH(8, 8, size.width - 16, size.height - 16);
    canvas.drawRRect(
      RRect.fromRectAndRadius(outer, const Radius.circular(2)),
      line,
    );
    final centerY = size.height / 2;
    canvas.drawLine(
      Offset(outer.left, centerY),
      Offset(outer.right, centerY),
      line,
    );
    canvas.drawCircle(Offset(size.width / 2, centerY), size.width * .14, line);
    canvas.drawCircle(
      Offset(size.width / 2, centerY),
      2.2,
      Paint()..color = Colors.white.withValues(alpha: .5),
    );
    final boxWidth = size.width * .48;
    final smallWidth = size.width * .22;
    final boxHeight = size.height * .15;
    final smallHeight = size.height * .055;
    final topBox = Rect.fromLTWH(
      (size.width - boxWidth) / 2,
      outer.top,
      boxWidth,
      boxHeight,
    );
    final bottomBox = Rect.fromLTWH(
      (size.width - boxWidth) / 2,
      outer.bottom - boxHeight,
      boxWidth,
      boxHeight,
    );
    final topGoal = Rect.fromLTWH(
      (size.width - smallWidth) / 2,
      outer.top,
      smallWidth,
      smallHeight,
    );
    final bottomGoal = Rect.fromLTWH(
      (size.width - smallWidth) / 2,
      outer.bottom - smallHeight,
      smallWidth,
      smallHeight,
    );
    canvas.drawRect(topBox, fill);
    canvas.drawRect(topBox, line);
    canvas.drawRect(bottomBox, fill);
    canvas.drawRect(bottomBox, line);
    canvas.drawRect(topGoal, line);
    canvas.drawRect(bottomGoal, line);
    final netLine = Paint()
      ..color = Colors.white.withValues(alpha: .22)
      ..strokeWidth = .7;
    for (var index = 1; index < 4; index++) {
      final x = topGoal.left + topGoal.width * index / 4;
      canvas.drawLine(
        Offset(x, topGoal.top),
        Offset(x, topGoal.bottom),
        netLine,
      );
      canvas.drawLine(
        Offset(x, bottomGoal.top),
        Offset(x, bottomGoal.bottom),
        netLine,
      );
    }
    canvas.drawLine(
      Offset(topGoal.left, topGoal.top + topGoal.height / 2),
      Offset(topGoal.right, topGoal.top + topGoal.height / 2),
      netLine,
    );
    canvas.drawLine(
      Offset(bottomGoal.left, bottomGoal.top + bottomGoal.height / 2),
      Offset(bottomGoal.right, bottomGoal.top + bottomGoal.height / 2),
      netLine,
    );
    canvas.drawCircle(
      Offset(size.width / 2, outer.top + boxHeight * .68),
      2,
      Paint()..color = Colors.white.withValues(alpha: .55),
    );
    canvas.drawCircle(
      Offset(size.width / 2, outer.bottom - boxHeight * .68),
      2,
      Paint()..color = Colors.white.withValues(alpha: .55),
    );
    canvas.drawArc(
      Rect.fromCircle(
        center: Offset(size.width / 2, outer.top + boxHeight),
        radius: size.width * .12,
      ),
      0,
      math.pi,
      false,
      line,
    );
    canvas.drawArc(
      Rect.fromCircle(
        center: Offset(size.width / 2, outer.bottom - boxHeight),
        radius: size.width * .12,
      ),
      math.pi,
      math.pi,
      false,
      line,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class MatchStatisticsDashboard extends StatefulWidget {
  const MatchStatisticsDashboard({
    super.key,
    required this.game,
    required this.statistics,
  });

  final Game game;
  final List statistics;

  @override
  State<MatchStatisticsDashboard> createState() =>
      _MatchStatisticsDashboardState();
}

class _MatchStatisticsDashboardState extends State<MatchStatisticsDashboard>
    with AutomaticKeepAliveClientMixin {
  int selectedSide = 0;

  @override
  bool get wantKeepAlive => true;

  List<_MatchStat> _readStats() {
    final values = <String, _MatchStat>{};
    for (var index = 0; index < widget.statistics.length; index++) {
      final source = widget.statistics[index];
      if (source is! Map) continue;
      final team = source['team'];
      final teamName = team is Map ? '${team['name'] ?? ''}' : '$team';
      final side = sameTeam(teamName, widget.game.home)
          ? 'home'
          : (sameTeam(teamName, widget.game.away)
                ? 'away'
                : (index == 0 ? 'home' : 'away'));
      for (final item in source['statistics'] as List? ?? const []) {
        if (item is! Map) continue;
        if (item['value'] == null || '${item['value']}'.trim().isEmpty) {
          continue;
        }
        final rawName = '${item['type'] ?? item['label'] ?? item['name'] ?? ''}'
            .trim();
        if (rawName.isEmpty) continue;
        final normalized = _normalizeStatName(rawName);
        final stat = values.putIfAbsent(
          normalized,
          () =>
              _MatchStat(name: normalized, category: _statCategory(normalized)),
        );
        if (side == 'home') {
          stat.home = item['value'];
        } else {
          stat.away = item['value'];
        }
      }
    }
    return values.values.toList();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final stats = _readStats();
    if (stats.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _StatisticsHeader(
            game: widget.game,
            selectedSide: selectedSide,
            onSelected: (value) => setState(() => selectedSide = value),
          ),
          const SizedBox(height: 16),
          const _LineupEmptyCard(
            message: 'Statistik pertandingan belum tersedia dari sumber data.',
          ),
        ],
      );
    }
    const categoryOrder = [
      'Penguasaan Bola',
      'Serangan',
      'Umpan',
      'Pertahanan',
      'Disiplin',
      'Situasi Bola Mati',
      'Lainnya',
    ];
    final grouped = <String, List<_MatchStat>>{};
    for (final stat in stats) {
      grouped.putIfAbsent(stat.category, () => []).add(stat);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        _StatisticsHeader(
          game: widget.game,
          selectedSide: selectedSide,
          onSelected: (value) => setState(() => selectedSide = value),
        ),
        const SizedBox(height: 15),
        for (final category in categoryOrder)
          if (grouped[category]?.isNotEmpty == true) ...[
            _StatisticsGroup(
              title: category,
              icon: _statCategoryIcon(category),
              stats: grouped[category]!,
              selectedSide: selectedSide,
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _MatchStat {
  _MatchStat({required this.name, required this.category});
  final String name;
  final String category;
  dynamic home;
  dynamic away;
}

String _normalizeStatName(String value) {
  final key = value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9%]+'), ' ')
      .trim();
  if (key.contains('possession')) return 'Possession';
  if (key == 'shots' || key == 'total shots') return 'Shots';
  if (key.contains('on target') || key.contains('shots on goal')) {
    return key.contains('%') ? 'Shots on Target %' : 'Shots on Target';
  }
  if (key.contains('off target') || key.contains('shots off goal')) {
    return 'Shots off Target';
  }
  if (key.contains('blocked shot')) return 'Blocked Shots';
  if (key.contains('big chance')) return 'Big Chances';
  if (key == 'xg' || key.contains('expected goals')) {
    return 'Expected Goals (xG)';
  }
  if (key.contains('accurate') && key.contains('pass')) {
    return 'Accurate Passes';
  }
  if (key.contains('pass') &&
      (key.contains('%') ||
          key.contains('completion') ||
          key.contains('accuracy'))) {
    return 'Pass Completion';
  }
  if (key == 'passes' || key == 'total passes') return 'Passes';
  if (key.contains('key pass')) return 'Key Passes';
  if (key.contains('cross')) return 'Crosses';
  if (key.contains('recovery')) return 'Ball Recoveries';
  if (key.contains('duel') && key.contains('won')) return 'Duels Won';
  if (key.contains('save')) return 'Saves';
  if (key.contains('tackle')) return 'Tackles';
  if (key.contains('interception')) return 'Interceptions';
  if (key.contains('clearance')) return 'Clearances';
  if (key.contains('foul')) return 'Fouls';
  if (key.contains('offside')) return 'Offsides';
  if (key.contains('yellow')) return 'Yellow Cards';
  if (key.contains('red')) return 'Red Cards';
  if (key.contains('corner')) return 'Corner Kicks';
  if (key.contains('free kick')) return 'Free Kicks';
  if (key.contains('penalty') &&
      (key.contains('scored') || key.contains('goal'))) {
    return 'Penalty Goals';
  }
  if (key.contains('penalt')) return 'Penalties';
  return value;
}

String _statCategory(String name) {
  if (name == 'Possession' ||
      name == 'Ball Recoveries' ||
      name == 'Duels Won') {
    return 'Penguasaan Bola';
  }
  if ({
    'Shots',
    'Shots on Target',
    'Shots on Target %',
    'Shots off Target',
    'Blocked Shots',
    'Big Chances',
    'Expected Goals (xG)',
  }.contains(name)) {
    return 'Serangan';
  }
  if ({
    'Passes',
    'Accurate Passes',
    'Pass Completion',
    'Key Passes',
    'Crosses',
  }.contains(name)) {
    return 'Umpan';
  }
  if ({
    'Fouls',
    'Saves',
    'Tackles',
    'Interceptions',
    'Clearances',
    'Offsides',
  }.contains(name)) {
    return 'Pertahanan';
  }
  if (name == 'Yellow Cards' || name == 'Red Cards') return 'Disiplin';
  if ({
    'Corner Kicks',
    'Free Kicks',
    'Penalties',
    'Penalty Goals',
  }.contains(name)) {
    return 'Situasi Bola Mati';
  }
  return 'Lainnya';
}

IconData _statCategoryIcon(String category) => switch (category) {
  'Penguasaan Bola' => Icons.donut_large_rounded,
  'Serangan' => Icons.sports_soccer_rounded,
  'Umpan' => Icons.swap_horiz_rounded,
  'Pertahanan' => Icons.shield_outlined,
  'Disiplin' => Icons.style_rounded,
  'Situasi Bola Mati' => Icons.flag_rounded,
  _ => Icons.insights_rounded,
};

bool _isPercentStat(String name) =>
    name == 'Possession' || name == 'Pass Completion' || name.endsWith('%');

double? _statNumber(dynamic raw, String name) {
  if (raw == null) return null;
  final text = '$raw'.trim();
  if (text.isEmpty || text == '-') return null;
  final number = double.tryParse(
    text.replaceAll('%', '').replaceAll(',', '').trim(),
  );
  if (number == null) return null;
  if (_isPercentStat(name) &&
      !text.contains('%') &&
      number >= 0 &&
      number <= 1) {
    return number * 100;
  }
  return number;
}

String _statDisplay(dynamic raw, String name) {
  if (raw == null || '$raw'.trim().isEmpty) return '—';
  final text = '$raw'.trim();
  final number = _statNumber(raw, name);
  if (number == null) return text;
  if (_isPercentStat(name)) return '${_formatStatNumber(number)}%';
  return text;
}

String _formatStatNumber(double value) {
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

class _StatisticsHeader extends StatelessWidget {
  const _StatisticsHeader({
    required this.game,
    required this.selectedSide,
    required this.onSelected,
  });
  final Game game;
  final int selectedSide;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Theme.of(context).dividerColor),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: .12),
          blurRadius: 16,
          offset: const Offset(0, 7),
        ),
      ],
    ),
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              _StatTeamChoice(
                label: 'Home',
                selected: selectedSide == 0,
                onTap: () => onSelected(0),
              ),
              _StatTeamChoice(
                label: 'Away',
                selected: selectedSide == 1,
                onTap: () => onSelected(1),
              ),
            ],
          ),
        ),
        const SizedBox(height: 13),
        _StatTeam(
          game: game,
          name: selectedSide == 0 ? game.home : game.away,
          logo: selectedSide == 0 ? game.homeLogo : game.awayLogo,
          side: selectedSide == 0 ? 'home' : 'away',
          caption: selectedSide == 0 ? 'TIM KANDANG' : 'TIM TANDANG',
        ),
        const SizedBox(height: 9),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 6,
          children: [
            _StatisticsLegend(
              color: selectedSide == 0 ? _homeStatColor : _awayStatColor,
              label: 'Dipilih: ${selectedSide == 0 ? 'Home' : 'Away'}',
            ),
            _StatisticsLegend(
              color: selectedSide == 0 ? _awayStatColor : _homeStatColor,
              label: 'Pembanding: ${selectedSide == 0 ? 'Away' : 'Home'}',
              muted: true,
            ),
          ],
        ),
      ],
    ),
  );
}

class _StatisticsLegend extends StatelessWidget {
  const _StatisticsLegend({
    required this.color,
    required this.label,
    this.muted = false,
  });
  final Color color;
  final String label;
  final bool muted;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _LegendDot(color: color),
      const SizedBox(width: 5),
      Text(
        label,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurface
              .withValues(alpha: muted ? .54 : .72),
          fontSize: 10,
        ),
      ),
    ],
  );
}

class _StatTeamChoice extends StatelessWidget {
  const _StatTeamChoice({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: AnimatedContainer(
        duration: MediaQuery.of(context).disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: selected
              ? (dark
                    ? const Color(0xFF31584E)
                    : FixturelyTokens.mint.withValues(alpha: .48))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(11),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: selected
                      ? (dark ? mint : FixturelyTokens.lightInk)
                      : Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: .72),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _homeStatColor = Color(0xFF83E8C8);
const _awayStatColor = Color(0xFF91B6FF);

class _StatTeam extends StatelessWidget {
  const _StatTeam({
    required this.game,
    required this.name,
    required this.logo,
    required this.side,
    required this.caption,
  });
  final Game game;
  final String name;
  final String? logo;
  final String side;
  final String caption;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TeamBadge(
        game: game,
        team: name,
        side: side,
        logoUrl: logo,
        size: 42,
        heroEnabled: false,
      ),
      const SizedBox(height: 7),
      Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurface,
          fontSize: 13,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        caption,
        style: TextStyle(
          color: side == 'home' ? _homeStatColor : _awayStatColor,
          fontSize: 9,
          letterSpacing: 1.3,
          fontWeight: FontWeight.w800,
        ),
      ),
    ],
  );
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    width: 7,
    height: 7,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class _StatisticsGroup extends StatelessWidget {
  const _StatisticsGroup({
    required this.title,
    required this.icon,
    required this.stats,
    required this.selectedSide,
  });
  final String title;
  final IconData icon;
  final List<_MatchStat> stats;
  final int selectedSide;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 13, 14, 4),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: Theme.of(context).dividerColor),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 17, color: mint),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        for (var i = 0; i < stats.length; i++) ...[
          _StatComparison(stat: stats[i], selectedSide: selectedSide),
          if (i != stats.length - 1)
            Divider(
              height: 1,
              color: Theme.of(context).dividerColor.withValues(alpha: .6),
            ),
        ],
      ],
    ),
  );
}

class _StatComparison extends StatelessWidget {
  const _StatComparison({required this.stat, required this.selectedSide});
  final _MatchStat stat;
  final int selectedSide;

  @override
  Widget build(BuildContext context) {
    final home = _statNumber(stat.home, stat.name);
    final away = _statNumber(stat.away, stat.name);
    final total = (home ?? 0) + (away ?? 0);
    final homeFraction = total > 0 ? (home ?? 0) / total : 0.0;
    final awayFraction = total > 0 ? (away ?? 0) / total : 0.0;
    final possession = stat.name == 'Possession';
    final selectedValue = selectedSide == 0 ? stat.home : stat.away;
    final compareValue = selectedSide == 0 ? stat.away : stat.home;
    final selectedColor = selectedSide == 0 ? _homeStatColor : _awayStatColor;
    final compareLabel = selectedSide == 0 ? 'Away' : 'Home';
    final color = stat.name == 'Yellow Cards'
        ? const Color(0xFFECC65F)
        : (stat.name == 'Red Cards' ? const Color(0xFFEF7777) : mint);
    final icon = switch (stat.name) {
      'Yellow Cards' || 'Red Cards' => Icons.rectangle_rounded,
      'Corner Kicks' => Icons.flag_rounded,
      'Shots' ||
      'Shots on Target' ||
      'Shots on Target %' => Icons.sports_soccer_rounded,
      'Pass Completion' => Icons.task_alt_rounded,
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Column(
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, color: color, size: 13),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: Text(
                  stat.name,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: .82),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _statDisplay(selectedValue, stat.name),
                style: TextStyle(
                  color: selectedColor,
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                ),
              ),
              Text(
                '$compareLabel  ${_statDisplay(compareValue, stat.name)}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: .6),
                  fontWeight: FontWeight.w600,
                  fontSize: 10,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (possession)
            _PossessionBar(
              home: homeFraction,
              away: awayFraction,
              hasData: total > 0,
            )
          else
            _PairBars(
              home: home,
              away: away,
              maximum: [home ?? 0, away ?? 0].reduce(math.max),
              color: color,
            ),
        ],
      ),
    );
  }
}

class _PossessionBar extends StatelessWidget {
  const _PossessionBar({
    required this.home,
    required this.away,
    required this.hasData,
  });
  final double home;
  final double away;
  final bool hasData;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          height: 8,
          width: double.infinity,
          child: hasData
              ? Row(
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: home),
                      duration: MediaQuery.of(context).disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 520),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, _) => SizedBox(
                        width: constraints.maxWidth * value,
                        child: const ColoredBox(color: _homeStatColor),
                      ),
                    ),
                    Expanded(child: ColoredBox(color: _awayStatColor)),
                  ],
                )
              : const ColoredBox(color: Color(0xFF33404B)),
        ),
      );
    },
  );
}

class _PairBars extends StatelessWidget {
  const _PairBars({
    required this.home,
    required this.away,
    required this.maximum,
    required this.color,
  });
  final double? home;
  final double? away;
  final double maximum;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if ((home ?? 0) == 0 && (away ?? 0) == 0) {
      return Container(
        height: 6,
        decoration: BoxDecoration(
          color: const Color(0xFF33404B),
          borderRadius: BorderRadius.circular(5),
        ),
      );
    }
    double fraction(double? value) =>
        maximum <= 0 ? 0 : ((value ?? 0) / maximum).clamp(0.0, 1.0);
    return Column(
      children: [
        _SingleStatBar(value: fraction(home), color: _homeStatColor),
        const SizedBox(height: 3),
        _SingleStatBar(value: fraction(away), color: _awayStatColor),
      ],
    );
  }
}

class _SingleStatBar extends StatelessWidget {
  const _SingleStatBar({required this.value, required this.color});
  final double value;
  final Color color;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(5),
    child: SizedBox(
      height: 4,
      width: double.infinity,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value),
        duration: MediaQuery.of(context).disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
        builder: (context, width, _) => Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: width,
            child: ColoredBox(color: color),
          ),
        ),
      ),
    ),
  );
}

class _StatisticsLoadingSkeleton extends StatefulWidget {
  const _StatisticsLoadingSkeleton();

  @override
  State<_StatisticsLoadingSkeleton> createState() =>
      _StatisticsLoadingSkeletonState();
}

class _StatisticsLoadingSkeletonState extends State<_StatisticsLoadingSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      controller.stop();
      controller.value = 0;
    } else if (!controller.isAnimating) {
      unawaited(controller.repeat());
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final skeletonBase = dark
        ? const Color(0xFF172A39)
        : FixturelyTokens.lightRaisedSurface;
    final skeletonHighlight = dark
        ? const Color(0xFF294151)
        : const Color(0xFFE1E5EE);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AnimatedBuilder(
          animation: controller,
          builder: (context, child) => ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment(-1 + 2 * controller.value, 0),
              end: Alignment(1 + 2 * controller.value, 0),
              colors: [skeletonBase, skeletonHighlight, skeletonBase],
            ).createShader(bounds),
            child: child,
          ),
          child: Column(
            children: [
              Container(
                height: 112,
                decoration: BoxDecoration(
                  color: skeletonBase,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Expanded(child: _teamSkeleton()),
                    const SizedBox(width: 18, height: 9),
                    Expanded(child: _teamSkeleton()),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              for (var group = 0; group < 4; group++) ...[
                if (group > 0) const SizedBox(height: 11),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: skeletonBase,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _skeletonBlock(.35, 12),
                      for (var row = 0; row < 2; row++) ...[
                        const SizedBox(height: 16),
                        _skeletonBlock(.27 + row * .1, 9),
                        const SizedBox(height: 8),
                        _skeletonBlock(1, 5),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _teamSkeleton() => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF38505F)
              : const Color(0xFFDDE2EB),
          shape: BoxShape.circle,
        ),
      ),
      const SizedBox(height: 8),
      _skeletonBlock(.28, 10),
      const SizedBox(height: 5),
      _skeletonBlock(.16, 7),
    ],
  );

  Widget _skeletonBlock(double width, double height) => FractionallySizedBox(
    widthFactor: width,
    child: Container(
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF38505F)
            : const Color(0xFFDDE2EB),
        borderRadius: BorderRadius.circular(height),
      ),
    ),
  );
}

class MatchEventsTimeline extends StatefulWidget {
  const MatchEventsTimeline({
    super.key,
    required this.game,
    required this.events,
    this.lineups = const [],
    this.compact = false,
    this.onViewAll,
  });

  final Game game;
  final List events;
  final List lineups;
  final bool compact;
  final VoidCallback? onViewAll;

  @override
  State<MatchEventsTimeline> createState() => _MatchEventsTimelineState();
}

class _MatchEventsTimelineState extends State<MatchEventsTimeline>
    with AutomaticKeepAliveClientMixin {
  String filter = 'Semua';
  String teamFilter = 'Semua';

  @override
  bool get wantKeepAlive => true;

  List<_MatchEvent> _events() {
    final events = <_MatchEvent>[];
    for (var i = 0; i < widget.events.length; i++) {
      final raw = widget.events[i];
      if (raw is Map) events.add(_MatchEvent.fromApi(raw, i));
    }
    events.sort((a, b) {
      final byMinute = (a.sortMinute ?? 999999).compareTo(
        b.sortMinute ?? 999999,
      );
      return byMinute == 0 ? a.order.compareTo(b.order) : byMinute;
    });

    // Derive score-after only when the feed's goals reconcile exactly with
    // the verified match score. Partial event feeds never get guessed scores.
    final homeGoals = events
        .where((e) => e.kind == 'Gol' && sameTeam(e.team, widget.game.home))
        .length;
    final awayGoals = events
        .where((e) => e.kind == 'Gol' && sameTeam(e.team, widget.game.away))
        .length;
    final canReconcile =
        widget.game.hg != null &&
        widget.game.ag != null &&
        homeGoals == widget.game.hg &&
        awayGoals == widget.game.ag;
    if (canReconcile) {
      var home = 0;
      var away = 0;
      for (final event in events) {
        if (event.kind != 'Gol') continue;
        if (sameTeam(event.team, widget.game.home)) {
          home++;
        } else if (sameTeam(event.team, widget.game.away)) {
          away++;
        }
        event.scoreAfter = '$home–$away';
      }
    }
    return events;
  }

  Map<String, dynamic>? _playerMeta(String teamName, String playerName) {
    if (playerName.isEmpty) return null;
    final expected = norm(playerName);
    for (final lineup in widget.lineups.whereType<Map>()) {
      final team = lineup['team'];
      final lineupTeam = team is Map ? '${team['name'] ?? ''}' : '';
      if (teamName.isNotEmpty &&
          lineupTeam.isNotEmpty &&
          !sameTeam(teamName, lineupTeam)) {
        continue;
      }
      for (final group in [lineup['startXI'], lineup['substitutes']]) {
        for (final entry in group is List ? group : const []) {
          if (entry is! Map) continue;
          final player = entry['player'] is Map
              ? entry['player'] as Map
              : entry;
          final name = '${player['name'] ?? player['displayName'] ?? ''}';
          if (name.isNotEmpty && norm(name) == expected) {
            return Map<String, dynamic>.from(player);
          }
        }
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final events = _events();
    final selectedTeamEvents = events.where((event) {
      if (teamFilter == 'Home') {
        return event.team.isEmpty || sameTeam(event.team, widget.game.home);
      }
      if (teamFilter == 'Away') {
        return event.team.isEmpty || sameTeam(event.team, widget.game.away);
      }
      return true;
    }).toList();
    final filtered = selectedTeamEvents.where((event) {
      if (filter == 'Semua') return true;
      if (filter == 'Lainnya') return event.kind == 'Lainnya';
      return event.kind == filter;
    }).toList();
    final summary =
        [
          ...events.where((event) => event.kind == 'Gol'),
          ...events.where((event) => event.kind == 'Pergantian').take(1),
          ...events.where((event) => event.kind == 'Kartu').take(1),
        ]..sort(
          (a, b) => (a.sortMinute ?? 999999).compareTo(b.sortMinute ?? 999999),
        );
    final visible = widget.compact ? summary.take(4).toList() : filtered;
    if (events.isEmpty) {
      return _emptyTimeline();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.compact ? 'Ringkasan kejadian' : 'Jalannya Pertandingan',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (widget.compact && widget.onViewAll != null)
              TextButton(
                onPressed: widget.onViewAll,
                child: const Text(
                  'Lihat semua',
                  style: TextStyle(
                    color: mint,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              )
            else
              Text(
                '${visible.length} kejadian',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: .54),
                  fontSize: 11,
                ),
              ),
          ],
        ),
        if (!widget.compact) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              for (final value in const ['Semua', 'Home', 'Away'])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _EventFilterChip(
                      label: value == 'Semua'
                          ? value
                          : '$value · ${value == 'Home' ? widget.game.home : widget.game.away}',
                      selected: teamFilter == value,
                      onTap: () => setState(() => teamFilter = value),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 7),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final value in const [
                  'Semua',
                  'Gol',
                  'Pergantian',
                  'Kartu',
                  'Lainnya',
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 7),
                    child: _EventFilterChip(
                      label: value,
                      selected: filter == value,
                      onTap: () => setState(() => filter = value),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        AnimatedSize(
          duration: MediaQuery.of(context).disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: MediaQuery.of(context).disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 200),
            child: visible.isEmpty
                ? _emptyFiltered(key: ValueKey(filter))
                : Column(
                    key: ValueKey(filter),
                    children: [
                      for (var index = 0; index < visible.length; index++)
                        _TimelineEventRow(
                          event: visible[index],
                          playerMeta: _playerMeta(
                            visible[index].team,
                            visible[index].player,
                          ),
                          outgoingMeta: _playerMeta(
                            visible[index].team,
                            visible[index].playerOut,
                          ),
                          isLast: index == visible.length - 1,
                          reduceMotion: MediaQuery.of(context)
                              .disableAnimations,
                          index: index,
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _emptyTimeline() => const _LineupEmptyCard(
    message: 'Kejadian pertandingan belum tersedia dari sumber data.',
  );

  Widget _emptyFiltered({Key? key}) => _LineupEmptyCard(
    key: key,
    message: 'Tidak ada kejadian pada filter ini.',
  );
}

class _MatchEvent {
  _MatchEvent({
    required this.order,
    required this.kind,
    required this.typeLabel,
    required this.minute,
    required this.sortMinute,
    required this.team,
    required this.player,
    required this.assist,
    required this.playerOut,
    required this.detail,
    required this.scoreAfter,
  });

  final int order;
  final String kind;
  final String typeLabel;
  final String minute;
  final int? sortMinute;
  final String team;
  final String player;
  final String assist;
  final String playerOut;
  final String detail;
  String? scoreAfter;

  factory _MatchEvent.fromApi(Map raw, int order) {
    final time = raw['time'] is Map ? raw['time'] as Map : const {};
    final minuteRaw =
        '${time['elapsed'] ?? raw['minute'] ?? raw['elapsed'] ?? ''}'.trim();
    final minuteMatch = RegExp(r'(\d{1,3})(?:\s*\+\s*(\d{1,2}))?')
        .firstMatch(minuteRaw);
    final baseMinute =
        int.tryParse(minuteMatch?.group(1) ?? '') ?? int.tryParse(minuteRaw);
    final extra =
        int.tryParse('${time['extra'] ?? minuteMatch?.group(2) ?? ''}') ?? 0;
    final minute = baseMinute == null
        ? '—'
        : "$baseMinute${extra > 0 ? '+$extra' : ''}'";
    final sortMinute = baseMinute == null ? null : baseMinute * 100 + extra;
    final rawType = raw['type'];
    final type = rawType is Map
        ? '${rawType['text'] ?? rawType['name'] ?? ''}'
        : '${rawType ?? ''}';
    final detail =
        '${raw['detail'] ?? raw['comments'] ?? raw['description'] ?? ''}'
            .trim();
    final lower = '$type $detail'.toLowerCase();
    final isSub =
        lower.contains('subst') ||
        lower.contains('replac') ||
        lower.contains('substitution');
    final isCard =
        lower.contains('card') ||
        lower.contains('yellow card') ||
        lower.contains('red card');
    final isGoal =
        !isSub && (lower.contains('goal') || lower.contains('scored'));
    final kind = isGoal
        ? 'Gol'
        : (isSub ? 'Pergantian' : (isCard ? 'Kartu' : 'Lainnya'));
    final player = _apiEventName(raw['player']);
    final related = _apiEventName(raw['assist'] ?? raw['relatedPlayer']);
    var incoming = '';
    var outgoing = '';
    if (kind == 'Pergantian') {
      // API-Football exposes the player leaving in player and the incoming
      // player in assist; description-only feeds use a conservative fallback.
      if (time['elapsed'] is num && related.isNotEmpty) {
        incoming = related;
        outgoing = player;
      }
      final replacement = RegExp(
        r'(?:^|\.\s*)([^.]+?)\s+replaces\s+([^.]*)',
        caseSensitive: false,
      ).firstMatch(detail);
      final entersFor = RegExp(
        r'(.+?)\s+(?:comes on|enters|is introduced)\b.*?\s+for\s+(.+?)(?:\.|$)',
        caseSensitive: false,
      ).firstMatch(detail);
      final replacementFor = RegExp(
        r'(.+?)\s+for\s+(.+?)(?:\.|$)',
        caseSensitive: false,
      ).firstMatch(detail);
      if (incoming.isEmpty && replacement != null) {
        incoming = replacement.group(1)!.trim();
      }
      if (outgoing.isEmpty && replacement != null) {
        outgoing = replacement.group(2)!.trim();
      }
      if (incoming.isEmpty && entersFor != null) {
        incoming = entersFor.group(1)!.trim();
      }
      if (outgoing.isEmpty && entersFor != null) {
        outgoing = entersFor.group(2)!.trim();
      }
      if (incoming.isEmpty && replacementFor != null) {
        incoming = replacementFor.group(1)!.trim();
      }
      if (outgoing.isEmpty && replacementFor != null) {
        outgoing = replacementFor.group(2)!.trim();
      }
    }
    var scorer = player;
    if (kind == 'Gol' && (scorer.isEmpty || scorer == detail)) {
      final scored = RegExp(
        r'^(.+?)\s+(?:scored|scores|scoring)\b',
        caseSensitive: false,
      ).firstMatch(detail);
      if (scored != null) {
        scorer = scored.group(1)!.trim();
      }
    }
    var assist = kind == 'Gol' ? related : '';
    final assistMatch = RegExp(
      r'\bassist(?:ed)?\s+by\s+(.+?)(?:[.,;]|$)',
      caseSensitive: false,
    ).firstMatch(detail);
    if (assist.isEmpty && assistMatch != null) {
      assist = assistMatch.group(1)!.trim();
    }
    final teamValue = raw['team'];
    final team = teamValue is Map
        ? '${teamValue['name'] ?? teamValue['displayName'] ?? ''}'
        : '${teamValue ?? ''}';
    var label = kind;
    if (kind == 'Gol') {
      if (lower.contains('own goal')) {
        label = 'Gol bunuh diri';
      } else if (lower.contains('penalty')) {
        label = 'Gol penalti';
      } else {
        label = 'Gol';
      }
    } else if (kind == 'Kartu') {
      if (lower.contains('second yellow') || lower.contains('2nd yellow')) {
        label = 'Kartu kuning kedua';
      } else if (lower.contains('red')) {
        label = lower.contains('second') ? 'Kartu kuning kedua' : 'Kartu merah';
      } else {
        label = 'Kartu kuning';
      }
    } else if (kind == 'Lainnya') {
      if (lower.contains('var')) {
        label = 'VAR';
      } else if (lower.contains('half time') || lower.contains('halftime')) {
        label = 'Babak pertama selesai';
      } else if (lower.contains('second half') || lower.contains('kick-off')) {
        label = 'Babak dimulai';
      } else if (lower.contains('full time') || lower.contains('fulltime')) {
        label = 'Akhir pertandingan';
      } else if (lower.contains('penalty')) {
        label = 'Penalti';
      } else {
        label = type.isEmpty ? 'Kejadian' : type;
      }
    }
    return _MatchEvent(
      order: order,
      kind: kind,
      typeLabel: label,
      minute: minute,
      sortMinute: sortMinute,
      team: team,
      player: kind == 'Pergantian' ? incoming : scorer,
      assist: kind == 'Pergantian' ? '' : assist,
      playerOut: outgoing,
      detail: _eventReason(detail, label),
      scoreAfter: null,
    );
  }
}

String _apiEventName(dynamic value) {
  if (value is Map) {
    return '${value['name'] ?? value['displayName'] ?? ''}'.trim();
  }
  return value == null ? '' : '$value'.trim();
}

String _eventReason(String detail, String label) {
  if (detail.isEmpty) return '';
  final cleaned = detail
      .replaceAll(
        RegExp(
          r'\b(?:normal goal|goal|yellow card|red card|substitution)\b',
          caseSensitive: false,
        ),
        '',
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s,.;:()\-]+|[\s,.;:()\-]+$'), '')
      .trim();
  if (cleaned.isEmpty || cleaned.toLowerCase() == label.toLowerCase()) {
    return '';
  }
  return cleaned;
}

class _EventFilterChip extends StatelessWidget {
  const _EventFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedContainer(
      duration: MediaQuery.of(context).disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: selected
            ? (dark
                  ? const Color(0xFF31584E)
                  : FixturelyTokens.mint.withValues(alpha: .48))
            : (dark
                  ? FixturelyTokens.raisedSurface
                  : FixturelyTokens.lightRaisedSurface),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: selected
              ? mint.withValues(alpha: .4)
              : Theme.of(context).dividerColor,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected
                  ? (dark ? mint : FixturelyTokens.lightInk)
                  : Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: .72),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _TimelineEventRow extends StatelessWidget {
  const _TimelineEventRow({
    required this.event,
    required this.playerMeta,
    required this.outgoingMeta,
    required this.isLast,
    required this.reduceMotion,
    required this.index,
  });
  final _MatchEvent event;
  final Map<String, dynamic>? playerMeta;
  final Map<String, dynamic>? outgoingMeta;
  final bool isLast;
  final bool reduceMotion;
  final int index;

  Color get accent => switch (event.typeLabel) {
    'Kartu kuning' || 'Kartu kuning kedua' => const Color(0xFFE9C45A),
    'Kartu merah' => const Color(0xFFEF7777),
    'VAR' => const Color(0xFF9FB4C5),
    _ => mint,
  };

  IconData get eventIcon => switch (event.kind) {
    'Gol' => Icons.sports_soccer_rounded,
    'Kartu' => Icons.rectangle_rounded,
    'Pergantian' => Icons.swap_vert_rounded,
    _ =>
      event.typeLabel == 'VAR'
          ? Icons.video_settings_rounded
          : Icons.more_horiz_rounded,
  };

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: reduceMotion
        ? Duration.zero
        : Duration(milliseconds: 190 + (index.clamp(0, 4) * 35)),
    curve: Curves.easeOutCubic,
    builder: (context, value, child) => Opacity(
      opacity: value,
      child: Transform.translate(
        offset: Offset(0, (1 - value) * 8),
        child: child,
      ),
    ),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 45,
            child: Column(
              children: [
                Text(
                  event.minute,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: .72),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 9),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: .2),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 1,
                      margin: const EdgeInsets.only(top: 4),
                      color: Theme.of(context).dividerColor,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: _TimelineEventCard(
              event: event,
              playerMeta: playerMeta,
              outgoingMeta: outgoingMeta,
              accent: accent,
              icon: eventIcon,
            ),
          ),
        ],
      ),
    ),
  );
}

class _TimelineEventCard extends StatelessWidget {
  const _TimelineEventCard({
    required this.event,
    required this.playerMeta,
    required this.outgoingMeta,
    required this.accent,
    required this.icon,
  });
  final _MatchEvent event;
  final Map<String, dynamic>? playerMeta;
  final Map<String, dynamic>? outgoingMeta;
  final Color accent;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 9),
    padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(15),
      border: Border.all(color: accent.withValues(alpha: .17)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: accent),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                event.typeLabel.toUpperCase(),
                style: TextStyle(
                  color: accent,
                  fontSize: 9,
                  letterSpacing: .8,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            if (event.team.isNotEmpty)
              Text(
                event.team,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: .54),
                  fontSize: 9,
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (event.kind == 'Pergantian') ...[
          _SubstitutionNames(
            incoming: event.player,
            outgoing: event.playerOut,
            incomingNumber: '${playerMeta?['number'] ?? ''}',
            incomingPhoto:
                '${playerMeta?['photo'] ?? playerMeta?['headshot'] ?? ''}',
            outgoingNumber: '${outgoingMeta?['number'] ?? ''}',
            outgoingPhoto:
                '${outgoingMeta?['photo'] ?? outgoingMeta?['headshot'] ?? ''}',
          ),
        ] else ...[
          if (event.player.isNotEmpty)
            Text(
              event.player,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          if (event.kind == 'Gol' && event.assist.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              'Assist  ${event.assist}',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: .72),
                fontSize: 11,
              ),
            ),
          ],
          if (event.kind == 'Gol' && event.scoreAfter != null) ...[
            const SizedBox(height: 5),
            Text(
              'Skor ${event.scoreAfter}',
              style: const TextStyle(
                color: mint,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
          if (event.detail.isNotEmpty &&
              (event.kind != 'Gol' || event.typeLabel != 'Gol')) ...[
            const SizedBox(height: 4),
            Text(
              event.detail,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: .6),
                fontSize: 10,
              ),
            ),
          ],
          if (event.player.isEmpty &&
              event.detail.isNotEmpty &&
              event.kind == 'Gol')
            Text(
              event.detail,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: .72),
                fontSize: 11,
              ),
            ),
        ],
      ],
    ),
  );
}

class _SubstitutionNames extends StatelessWidget {
  const _SubstitutionNames({
    required this.incoming,
    required this.outgoing,
    required this.incomingNumber,
    required this.incomingPhoto,
    required this.outgoingNumber,
    required this.outgoingPhoto,
  });
  final String incoming;
  final String outgoing;
  final String incomingNumber;
  final String incomingPhoto;
  final String outgoingNumber;
  final String outgoingPhoto;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (incoming.isNotEmpty)
          _SubstitutionPlayer(
            icon: Icons.arrow_upward_rounded,
            name: incoming,
            number: incomingNumber,
            photo: incomingPhoto,
            color: dark ? const Color(0xFF7CE5A0) : FixturelyTokens.mint,
            label: 'MASUK',
          ),
        if (outgoing.isNotEmpty) ...[
          if (incoming.isNotEmpty) const SizedBox(height: 5),
          _SubstitutionPlayer(
            icon: Icons.arrow_downward_rounded,
            name: outgoing,
            number: outgoingNumber,
            photo: outgoingPhoto,
            color: dark
                ? const Color(0xFFEF8585)
                : FixturelyTokens.lightLiveRed,
            label: 'KELUAR',
          ),
        ],
        if (incoming.isEmpty && outgoing.isEmpty)
          Text(
            'Detail pemain tidak tersedia',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: .72),
              fontSize: 11,
            ),
          ),
      ],
    );
  }
}

class _SubstitutionPlayer extends StatelessWidget {
  const _SubstitutionPlayer({
    required this.icon,
    required this.name,
    required this.number,
    required this.photo,
    required this.color,
    required this.label,
  });
  final IconData icon;
  final String name;
  final String number;
  final String photo;
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 15, color: color),
      const SizedBox(width: 5),
      SizedBox(
        width: 40,
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 8,
            fontWeight: FontWeight.w900,
            letterSpacing: .5,
          ),
        ),
      ),
      if (photo.startsWith('https://')) ...[
        ClipOval(
          child: Image.network(
            photo,
            width: 23,
            height: 23,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _subNumber(number, color),
          ),
        ),
        const SizedBox(width: 5),
      ] else if (number.isNotEmpty) ...[
        _subNumber(number, color),
        const SizedBox(width: 5),
      ],
      Expanded(
        child: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );
}

Widget _subNumber(String number, Color color) => Container(
  width: 23,
  height: 23,
  alignment: Alignment.center,
  decoration: BoxDecoration(
    color: color.withValues(alpha: .12),
    shape: BoxShape.circle,
  ),
  child: Text(
    number.isEmpty ? '—' : number,
    style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w800),
  ),
);

class _FavoriteTeamButton extends StatelessWidget {
  const _FavoriteTeamButton({required this.team});
  final String team;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Set<String>>(
    valueListenable: favs,
    builder: (context, favorites, _) {
      final selected = favorites.any((value) => sameTeam(value, team));
      final reduceMotion = MediaQuery.of(context).disableAnimations;
      final dark = Theme.of(context).brightness == Brightness.dark;
      return AnimatedContainer(
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: selected
              ? (dark
                    ? const Color(0xFF31584E)
                    : FixturelyTokens.mint.withValues(alpha: .48))
              : (dark
                    ? FixturelyTokens.raisedSurface
                    : FixturelyTokens.lightRaisedSurface),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: selected
                ? mint.withValues(alpha: .32)
                : Theme.of(context).dividerColor,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('favorite-team:$team'),
            borderRadius: BorderRadius.circular(13),
            onTap: () => toggleFav(team),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedSwitcher(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    child: Icon(
                      selected ? Icons.star_rounded : Icons.star_border_rounded,
                      key: ValueKey(selected),
                      color: selected
                          ? const Color(0xFFF1C777)
                          : Theme.of(context).colorScheme.onSurface
                                .withValues(alpha: .54),
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    team,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: selected ? 1 : .72),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class DetailPage extends StatefulWidget {
  const DetailPage(this.g, {super.key, this.detailFuture});
  final Game g;
  final Future<Map<String, dynamic>?>? detailFuture;
  @override
  State<DetailPage> createState() => _DetailState();
}

class _DetailState extends State<DetailPage>
    with SingleTickerProviderStateMixin {
  late Future<Map<String, dynamic>?> future;
  late final TabController tabController;
  int selectedTab = 0;

  @override
  void initState() {
    super.initState();
    future = widget.detailFuture ?? matchDetail(widget.g);
    tabController = TabController(
      length: 4,
      vsync: this,
      animationDuration: const Duration(milliseconds: 180),
    )..addListener(_syncSelectedTab);
  }

  @override
  void dispose() {
    tabController
      ..removeListener(_syncSelectedTab)
      ..dispose();
    super.dispose();
  }

  void _syncSelectedTab() {
    if (selectedTab == tabController.index || !mounted) return;
    setState(() => selectedTab = tabController.index);
  }

  void _selectTab(int index) {
    if (index == selectedTab) return;
    tabController.animateTo(index);
  }

  void _retryDetail() {
    setState(() => future = matchDetail(widget.g));
  }

  String? _statusOverride(Map<String, dynamic>? data) {
    final fixture = data?['fixture'];
    final fixtureStatus = fixture is Map ? fixture['status'] : null;
    final raw =
        data?['matchStatus'] ??
        (fixtureStatus is Map ? fixtureStatus['short'] : null) ??
        data?['strStatus'];
    final statusText = '$raw'.trim().toUpperCase();
    if (statusText.isEmpty || statusText == 'NULL') return null;
    if (statusText == 'HT' || statusText.contains('HALF TIME')) return 'HT';
    if (statusText == 'FT' ||
        statusText == 'AET' ||
        statusText == 'PEN' ||
        statusText.contains('FULL TIME') ||
        statusText.contains('FINISHED')) {
      return 'FT';
    }
    if (['1H', '2H', 'ET', 'LIVE', 'IN PLAY'].contains(statusText) ||
        statusText.contains('HALF')) {
      return 'LIVE';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => Backdrop(
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(
          '${widget.g.home} vs ${widget.g.away}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        bottom: TabBar(
          isScrollable: false,
          controller: tabController,
          tabs: [
            Tab(text: 'Overview'),
            Tab(text: 'Statistik'),
            Tab(text: 'Line-up'),
            Tab(text: 'Timeline'),
          ],
        ),
      ),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const _StatisticsLoadingSkeleton();
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cloud_off_rounded,
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: .6),
                      size: 32,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Gagal memuat detail pertandingan.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: .72),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _retryDetail,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
            );
          }
          final data = snapshot.data;
          final events = data?['events'] as List? ?? const [];
          final source = data?['_source'];
          final rawVerifiedAt = DateTime.tryParse(
            '${data?['_verifiedAt'] ?? ''}',
          );
          final verifiedAt = rawVerifiedAt == null
              ? null
              : jakartaTime(rawVerifiedAt);
          final time = verifiedAt == null
              ? ''
              : ' • ${verifiedAt.hour.toString().padLeft(2, '0')}:'
                    '${verifiedAt.minute.toString().padLeft(2, '0')}';
          Widget unavailable() => Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Detail pertandingan belum tersedia dari sumber data untuk laga ini.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: .72),
              ),
            ),
          );
          return _DetailTabStack(
            index: selectedTab,
            children: [
              ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  MatchCard(
                    widget.g,
                    interactive: false,
                    statusOverride: _statusOverride(data),
                  ),
                  if (source != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.verified_outlined,
                            size: 16,
                            color: mint,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Sumber: $source$time',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface
                                  .withValues(alpha: .6),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (final team in [widget.g.home, widget.g.away])
                        _FavoriteTeamButton(team: team),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (data == null)
                    unavailable()
                  else
                    MatchEventsTimeline(
                      game: widget.g,
                      events: events,
                      lineups: data['lineups'] as List? ?? const [],
                      compact: true,
                      onViewAll: () => _selectTab(3),
                    ),
                ],
              ),
              MatchStatisticsDashboard(
                game: widget.g,
                statistics: data?['statistics'] as List? ?? const [],
              ),
              MatchLineupView(
                game: widget.g,
                lineups: data?['lineups'] as List? ?? const [],
                source: data?['_provenance'] is Map
                    ? '${(data!['_provenance'] as Map)['lineups'] ?? ''}'
                    : '${data?['_source'] ?? ''}',
              ),
              data == null
                  ? unavailable()
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        MatchEventsTimeline(
                          game: widget.g,
                          events: events,
                          lineups: data['lineups'] as List? ?? const [],
                        ),
                      ],
                    ),
            ],
          );
        },
      ),
    ),
  );
}

class _DetailTabStack extends StatelessWidget {
  const _DetailTabStack({required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      for (var i = 0; i < children.length; i++)
        Positioned.fill(
          child: Offstage(
            offstage: i != index,
            child: IgnorePointer(
              ignoring: i != index,
              child: ExcludeSemantics(
                excluding: i != index,
                child: AnimatedOpacity(
                  opacity: i == index ? 1 : 0,
                  duration: MediaQuery.of(context).disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 150),
                  curve: Curves.easeOutCubic,
                  child: children[i],
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
