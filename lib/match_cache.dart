import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';
import 'package:sembast_web/sembast_web.dart';

class MatchCache {
  MatchCache._(this._database);

  static const _storeName = 'match_queries';
  final Database _database;
  final StoreRef<String, Map<String, Object?>> _store =
      StoreRef<String, Map<String, Object?>>(_storeName);

  static Future<MatchCache> open({
    DatabaseFactory? factory,
    String? databasePath,
  }) async {
    final selectedFactory =
        factory ?? (kIsWeb ? databaseFactoryWeb : databaseFactoryIo);
    final selectedPath =
        databasePath ??
        (kIsWeb
            ? 'fixturely-matches.db'
            : path.join(
                (await getApplicationSupportDirectory()).path,
                'fixturely-matches.db',
              ));
    return MatchCache._(await selectedFactory.openDatabase(selectedPath));
  }

  Future<Map<String, Object?>?> read(String key) =>
      _store.record(key).get(_database);

  Future<void> write(String key, Map<String, Object?> value) async {
    await _store.record(key).put(_database, value);
    await _prune();
  }

  Future<void> remove(String key) => _store.record(key).delete(_database);

  Future<void> clear() => _store.drop(_database);

  Future<void> _prune({int maximumRecords = 240}) async {
    final records = await _store.find(_database);
    if (records.length <= maximumRecords) return;
    records.sort((a, b) {
      final left = DateTime.tryParse('${a.value['fetchedAt']}') ?? DateTime(0);
      final right = DateTime.tryParse('${b.value['fetchedAt']}') ?? DateTime(0);
      return left.compareTo(right);
    });
    final removeCount = records.length - maximumRecords;
    for (final record in records.take(removeCount)) {
      await _store.record(record.key).delete(_database);
    }
  }

  Future<void> close() => _database.close();
}
