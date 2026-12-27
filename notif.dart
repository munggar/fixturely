import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

final favs = ValueNotifier<Set<String>>({});
final _plugin = FlutterLocalNotificationsPlugin();
final _last = <String, (St, int)>{};
final _reds = <String, int>{};

Future<void> initNotif() async {
  final p = await SharedPreferences.getInstance();
  favs.value = (p.getStringList('favs') ?? []).toSet();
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

Future<void> _show(String title, Game g) async {
  if (kIsWeb) return;
  await _plugin.show(
    id: Object.hash(title, g.key) & 0x7fffffff,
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
  if (kIsWeb || favs.value.isEmpty) return;
  final n = DateTime.now();
  // termasuk kemarin, untuk laga yang melewati tengah malam
  for (final day in [
    DateTime(n.year, n.month, n.day - 1),
    DateTime(n.year, n.month, n.day),
  ]) {
    final r = await fetchGames(day, day);
    for (final g in r.games.where(isFav)) {
      final total = (g.hg ?? 0) + (g.ag ?? 0);
      final old = _last[g.key];
      if (old != null) {
        if (old.$1 == St.upcoming && g.st == St.live) {
          await _show('Kick-off', g);
        }
        if (total > old.$2) await _show('Gol!', g);
        if (old.$1 != St.done && g.st == St.done) await _show('Hasil akhir', g);
      }
      _last[g.key] = (g.st, total);
      if (g.st == St.live && g.afId != null) {
        try {
          final d = await detail(g.afId!);
          final red = (d?['events'] as List? ?? [])
              .where(
                (e) => e['type'] == 'Card' && '${e['detail']}'.contains('Red'),
              )
              .length;
          if (_reds.containsKey(g.key) && red > _reds[g.key]!) {
            await _show('Kartu merah', g);
          }
          _reds[g.key] = red;
        } catch (_) {}
      }
    }
  }
}
