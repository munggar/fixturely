import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

final favs = ValueNotifier<Set<String>>({});
final _plugin = FlutterLocalNotificationsPlugin();
const _trackingKey = 'match_event_tracking_v1';
final _tracking = <String, MatchEventSnapshot>{};
bool _trackingLoaded = false;
bool _polling = false;

@immutable
class MatchEventSnapshot {
  const MatchEventSnapshot({
    required this.status,
    required this.goals,
    required this.redCards,
  });

  final St status;
  final int goals;
  final int redCards;

  Map<String, dynamic> toJson() => {
    'status': status.index,
    'goals': goals,
    'redCards': redCards,
  };

  static MatchEventSnapshot? fromJson(dynamic value) {
    if (value is! Map) return null;
    final statusIndex = value['status'];
    final goals = value['goals'];
    final redCards = value['redCards'];
    if (statusIndex is! int ||
        statusIndex < 0 ||
        statusIndex >= St.values.length ||
        goals is! int ||
        redCards is! int) {
      return null;
    }
    return MatchEventSnapshot(
      status: St.values[statusIndex],
      goals: goals,
      redCards: redCards,
    );
  }
}

@immutable
class MatchNotificationChange {
  const MatchNotificationChange(this.title, this.eventKey);

  final String title;
  final String eventKey;
}

List<MatchNotificationChange> matchNotificationChanges({
  required MatchEventSnapshot? previous,
  required Game current,
  required int redCards,
}) {
  if (previous == null) return const [];
  final changes = <MatchNotificationChange>[];
  final goals = (current.hg ?? 0) + (current.ag ?? 0);
  if (previous.status == St.upcoming && current.st == St.live) {
    changes.add(const MatchNotificationChange('Kick-off', 'kickoff'));
  }
  if (goals > previous.goals) {
    final delta = goals - previous.goals;
    changes.add(
      MatchNotificationChange(
        delta == 1 ? 'Gol!' : '$delta gol sejak pemeriksaan terakhir',
        'goals:$goals',
      ),
    );
  }
  if (redCards > previous.redCards) {
    changes.add(
      MatchNotificationChange(
        redCards - previous.redCards == 1
            ? 'Kartu merah'
            : '${redCards - previous.redCards} kartu merah',
        'red:$redCards',
      ),
    );
  }
  if (previous.status != St.done && current.st == St.done) {
    changes.add(const MatchNotificationChange('Hasil akhir', 'full-time'));
  }
  return changes;
}

St _trackingStatus(MatchEventSnapshot? previous, St current) {
  if (previous?.status == St.done) return St.done;
  if (previous?.status == St.live && current == St.upcoming) return St.live;
  return current;
}

Future<void> initNotif() async {
  final p = await SharedPreferences.getInstance();
  favs.value = (p.getStringList('favs') ?? []).toSet();
  _restoreTracking(p.getString(_trackingKey));
  if (kIsWeb) return;
  await _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    ),
  );
  await _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.requestNotificationsPermission();
  await _plugin
      .resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin
      >()
      ?.requestPermissions(alert: true, badge: true, sound: true);
}

void _restoreTracking(String? encoded) {
  _tracking
    ..clear()
    ..addAll(decodeMatchTracking(encoded));
  _trackingLoaded = true;
}

Map<String, MatchEventSnapshot> decodeMatchTracking(String? encoded) {
  if (encoded == null || encoded.isEmpty) return {};
  try {
    final decoded = jsonDecode(encoded);
    if (decoded is! Map) return {};
    final restored = <String, MatchEventSnapshot>{};
    for (final entry in decoded.entries) {
      final snapshot = MatchEventSnapshot.fromJson(entry.value);
      if (entry.key is String && snapshot != null) {
        restored[entry.key as String] = snapshot;
      }
    }
    return restored;
  } on FormatException {
    return {};
  }
}

String encodeMatchTracking(Map<String, MatchEventSnapshot> tracking) =>
    jsonEncode({
      for (final entry in tracking.entries) entry.key: entry.value.toJson(),
    });

int notificationIdForEvent(String matchKey, String eventKey) {
  var hash = 0x811c9dc5;
  for (final unit in '$matchKey|$eventKey'.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
  }
  return hash == 0 ? 1 : hash;
}

Future<void> _persistTracking() async {
  final preferences = await SharedPreferences.getInstance();
  if (_tracking.length > 300) {
    final staleKeys = _tracking.keys.take(_tracking.length - 300).toList();
    _tracking.removeWhere((key, _) => staleKeys.contains(key));
  }
  await preferences.setString(_trackingKey, encodeMatchTracking(_tracking));
}

bool isFav(Game g) =>
    favs.value.any((t) => sameTeam(t, g.home) || sameTeam(t, g.away));

Future<void> toggleFav(String team) async {
  final s = {...favs.value};
  if (s.any((saved) => sameTeam(saved, team))) {
    s.removeWhere((saved) => sameTeam(saved, team));
  } else {
    s.add(team);
  }
  favs.value = s;
  await (await SharedPreferences.getInstance()).setStringList(
    'favs',
    s.toList(),
  );
}

Future<void> _show(String title, Game g, {required String eventKey}) async {
  if (kIsWeb) return;
  await _plugin.show(
    id: notificationIdForEvent(g.key, eventKey),
    title: title,
    body: '${g.home} ${g.hg ?? 0} - ${g.ag ?? 0} ${g.away}',
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails(
        'match',
        'Pertandingan',
        importance: Importance.max,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    ),
  );
}

Future<void> poll() async {
  if (kIsWeb || favs.value.isEmpty || _polling) return;
  _polling = true;
  try {
    if (!_trackingLoaded) {
      final preferences = await SharedPreferences.getInstance();
      _restoreTracking(preferences.getString(_trackingKey));
    }
    final n = jakartaNow();
    final visited = <String>{};
    // termasuk kemarin, untuk laga yang melewati tengah malam
    for (final day in [
      DateTime(n.year, n.month, n.day - 1),
      DateTime(n.year, n.month, n.day),
    ]) {
      final r = await fetchGames(day, day);
      for (final g in r.games.where(isFav)) {
        if (!visited.add(g.key)) continue;
        final previous = _tracking[g.key];
        var redCards = previous?.redCards ?? 0;
        if ((g.st == St.live || g.st == St.done) && g.afId != null) {
          try {
            final d = await detail(g.afId!);
            final fetchedRedCards = (d?['events'] as List? ?? [])
                .where(
                  (e) =>
                      e['type'] == 'Card' && '${e['detail']}'.contains('Red'),
                )
                .length;
            if (fetchedRedCards > redCards) redCards = fetchedRedCards;
          } catch (_) {}
        }
        final changes = matchNotificationChanges(
          previous: previous,
          current: g,
          redCards: redCards,
        );
        for (final change in changes) {
          try {
            await _show(change.title, g, eventKey: change.eventKey);
          } catch (error, stackTrace) {
            FlutterError.reportError(
              FlutterErrorDetails(
                exception: error,
                stack: stackTrace,
                library: 'Fixturely match notification',
              ),
            );
          }
        }
        _tracking[g.key] = MatchEventSnapshot(
          status: _trackingStatus(previous, g.st),
          goals: (g.hg ?? 0) + (g.ag ?? 0),
          redCards: redCards,
        );
      }
    }
    await _persistTracking();
  } finally {
    _polling = false;
  }
}
