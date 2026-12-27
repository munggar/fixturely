enum LineupRole { goalkeeper, defender, midfielder, forward, unknown }

enum MidfieldBand { defensive, central, attacking, none }

class LineupPlayer {
  const LineupPlayer({
    required this.id,
    required this.name,
    required this.number,
    required this.position,
    required this.role,
    required this.midfieldBand,
    required this.photoUrl,
    required this.x,
    required this.y,
    required this.gridRow,
    required this.gridColumn,
  });

  final String? id;
  final String name;
  final String number;
  final String position;
  final LineupRole role;
  final MidfieldBand midfieldBand;
  final String? photoUrl;
  final double? x;
  final double? y;
  final int? gridRow;
  final int? gridColumn;

  bool get hasDirectCoordinates => x != null && y != null;
  bool get hasGridCoordinates => gridRow != null && gridColumn != null;
  bool get hasCoordinates => hasDirectCoordinates || hasGridCoordinates;

  factory LineupPlayer.fromProvider(dynamic entry) {
    final wrapper = _asStringMap(entry);
    final player = _asStringMap(wrapper?['player']);
    final athlete = _asStringMap(wrapper?['athlete']);
    final data = player ?? athlete ?? wrapper ?? const <String, dynamic>{};
    final nestedAthlete = _asStringMap(data['athlete']);
    final possiblePositions = [
      data['position'],
      data['pos'],
      data['role'],
      nestedAthlete?['position'],
      wrapper?['position'],
      wrapper?['pos'],
      wrapper?['role'],
    ].where((value) => value != null).toList();
    final labels = possiblePositions.map(_positionLabel).toList();
    final position = labels.firstWhere(
      (label) => label.isNotEmpty,
      orElse: () => '',
    );
    final allLabels = [
      ...labels,
      ...possiblePositions.map(
        (value) => _positionLabel(_asStringMap(value)?['type']),
      ),
    ].where((label) => label.isNotEmpty).toList();
    final classified = classifyFootballPosition(allLabels);
    final grid = _gridCoordinates(data['grid'] ?? wrapper?['grid']);
    final coordinates = _coordinates(
      data['coordinates'] ??
          data['coordinate'] ??
          data['location'] ??
          wrapper?['coordinates'] ??
          wrapper?['coordinate'],
      data,
    );
    final id = data['id'] ?? nestedAthlete?['id'] ?? wrapper?['id'];
    final photo =
        data['photo'] ??
        data['headshot'] ??
        data['image'] ??
        nestedAthlete?['headshot'] ??
        wrapper?['photo'];
    return LineupPlayer(
      id: id == null || '$id'.trim().isEmpty ? null : '$id',
      name: _firstText([
        data['name'],
        data['displayName'],
        nestedAthlete?['displayName'],
        nestedAthlete?['name'],
      ]),
      number: _firstText([
        data['number'],
        data['jersey'],
        data['shirtNumber'],
        nestedAthlete?['jersey'],
        wrapper?['number'],
      ]),
      position: position,
      role: classified.$1,
      midfieldBand: classified.$2,
      photoUrl: _httpsUrl(photo),
      x: coordinates?.$1,
      y: coordinates?.$2,
      gridRow: grid?.$1,
      gridColumn: grid?.$2,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'number': number,
    'position': position,
    'role': role.name,
    'photo': photoUrl,
    'x': x,
    'y': y,
    'gridRow': gridRow,
    'gridColumn': gridColumn,
  };
}

class LineupLayout {
  const LineupLayout({
    required this.rows,
    required this.canVisualize,
    required this.hasGoalkeeper,
    required this.usesCoordinates,
    required this.message,
  });

  final List<List<LineupPlayer>> rows;
  final bool canVisualize;
  final bool hasGoalkeeper;
  final bool usesCoordinates;
  final String? message;
}

(LineupRole, MidfieldBand) classifyFootballPosition(Iterable<String> values) {
  final labels = values
      .map(
        (value) => value
            .trim()
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
            .trim(),
      )
      .where((value) => value.isNotEmpty)
      .toList();
  bool matches(Set<String> exact, String phrase) =>
      labels.any((value) => exact.contains(value) || value.contains(phrase));

  if (matches({'g', 'gk', 'keeper', 'goalie'}, 'goalkeeper') ||
      labels.any((value) => value.contains('goal keeper'))) {
    return (LineupRole.goalkeeper, MidfieldBand.none);
  }
  if (matches({
        'd',
        'df',
        'def',
        'cb',
        'lcb',
        'rcb',
        'lb',
        'rb',
        'wb',
        'lwb',
        'rwb',
        'sw',
      }, 'defender') ||
      labels.any(
        (value) =>
            value.contains('back') ||
            value.contains('fullback') ||
            value.contains('wing back'),
      )) {
    return (LineupRole.defender, MidfieldBand.none);
  }
  if (matches({
        'm',
        'mf',
        'dm',
        'cdm',
        'cm',
        'am',
        'cam',
        'lm',
        'rm',
      }, 'midfielder') ||
      labels.any((value) => value.contains('midfielder'))) {
    final defensive = labels.any(
      (value) =>
          {'dm', 'cdm'}.contains(value) ||
          value.contains('defensive midfielder'),
    );
    final attacking = labels.any(
      (value) =>
          {'am', 'cam'}.contains(value) ||
          value.contains('attacking midfielder'),
    );
    return (
      LineupRole.midfielder,
      defensive
          ? MidfieldBand.defensive
          : attacking
          ? MidfieldBand.attacking
          : MidfieldBand.central,
    );
  }
  if (matches({'f', 'fw', 'st', 'cf', 'lw', 'rw'}, 'forward') ||
      labels.any(
        (value) =>
            value.contains('forward') ||
            value.contains('striker') ||
            value.contains('winger') ||
            value.contains('centre forward') ||
            value.contains('center forward'),
      )) {
    return (LineupRole.forward, MidfieldBand.none);
  }
  return (LineupRole.unknown, MidfieldBand.none);
}

List<LineupPlayer> normalizeLineupPlayers(dynamic values) {
  if (values is! List) return const [];
  final players = <LineupPlayer>[];
  final seen = <String>{};
  for (final value in values) {
    if (value is! Map) continue;
    final player = LineupPlayer.fromProvider(value);
    if (player.name.isEmpty && player.id == null) continue;
    final key = player.id == null
        ? '${player.name.trim().toLowerCase()}|${player.number}'
        : 'id:${player.id}';
    if (seen.add(key)) players.add(player);
  }
  return players;
}

List<Map<String, dynamic>> normalizeLineupTeams(
  dynamic values, {
  String? source,
}) {
  if (values is! List) return const [];
  final teams = <Map<String, dynamic>>[];
  for (final value in values) {
    final lineup = _asStringMap(value);
    if (lineup == null) continue;
    final team = _asStringMap(lineup['team']) ?? const <String, dynamic>{};
    teams.add({
      'team': team,
      'formation': '${lineup['formation'] ?? ''}'.trim(),
      'startXI': normalizeLineupPlayers(lineup['startXI'])
          .map((player) => player.toMap())
          .toList(),
      'substitutes': normalizeLineupPlayers(lineup['substitutes'])
          .map((player) => player.toMap())
          .toList(),
      if (source != null && source.isNotEmpty) 'source': source,
    });
  }
  return teams;
}

LineupLayout buildLineupLayout(List<LineupPlayer> players, String formation) {
  if (players.isEmpty) {
    return const LineupLayout(
      rows: [],
      canVisualize: false,
      hasGoalkeeper: false,
      usesCoordinates: false,
      message: 'Starter belum tersedia dari sumber data.',
    );
  }

  final coordinateMode = players.every((player) => player.hasDirectCoordinates)
      ? 'direct'
      : players.every((player) => player.hasGridCoordinates)
      ? 'grid'
      : null;
  final coordinateGoalkeepers = players
      .where((player) => player.role == LineupRole.goalkeeper)
      .toList();
  final coordinatesAreOriented =
      coordinateMode != null &&
      coordinateGoalkeepers.length == 1 &&
      _goalkeeperIsOnPitchEnd(
        players,
        coordinateGoalkeepers.single,
        coordinateMode,
      );
  if (coordinatesAreOriented) {
    return LineupLayout(
      rows: [players],
      canVisualize: true,
      hasGoalkeeper: true,
      usesCoordinates: true,
      message: null,
    );
  }

  final keepers = players
      .where((player) => player.role == LineupRole.goalkeeper)
      .toList();
  if (keepers.length > 1) {
    return const LineupLayout(
      rows: [],
      canVisualize: false,
      hasGoalkeeper: false,
      usesCoordinates: false,
      message: 'Data starter memuat lebih dari satu penjaga gawang; posisi lapangan tidak dapat dipastikan.',
    );
  }
  if (players.any((player) => player.role == LineupRole.unknown)) {
    return const LineupLayout(
      rows: [],
      canVisualize: false,
      hasGoalkeeper: false,
      usesCoordinates: false,
      message: 'Provider tidak memberikan posisi yang cukup untuk memetakan formasi. Daftar starter ditampilkan tanpa menebak posisi.',
    );
  }

  final hasGoalkeeper = keepers.isNotEmpty;
  final outfield = players
      .where((player) => player.role != LineupRole.goalkeeper)
      .toList();
  final counts = parseFormation(formation);
  List<List<LineupPlayer>>? rows;
  String? message;
  if (players.any((player) => player.hasCoordinates) &&
      !coordinatesAreOriented) {
    message = coordinateGoalkeepers.isEmpty
        ? 'Koordinat tersedia, tetapi provider tidak mengidentifikasi tepat satu penjaga gawang. Posisi koordinat diabaikan.'
        : coordinateGoalkeepers.length > 1
        ? 'Koordinat tersedia, tetapi provider mengidentifikasi lebih dari satu penjaga gawang. Posisi koordinat diabaikan.'
        : 'Arah koordinat tidak dapat dipastikan dari posisi penjaga gawang. Posisi koordinat diabaikan.';
  }
  if (counts != null &&
      counts.fold<int>(0, (sum, count) => sum + count) == outfield.length) {
    rows = _formationRows(outfield, keepers.singleOrNull, counts);
    if (rows == null) {
      message =
          'Posisi lini tidak cukup rinci untuk memetakan formasi $formation secara akurat.';
    }
  } else if (counts != null && message == null) {
    message =
        'Jumlah pemain tidak cocok dengan formasi $formation; posisi yang tersedia ditampilkan.';
  }
  rows ??= _positionRows(outfield, keepers.singleOrNull);
  return LineupLayout(
    rows: rows,
    canVisualize: rows.isNotEmpty,
    hasGoalkeeper: hasGoalkeeper,
    usesCoordinates: false,
    message:
        message ??
        (hasGoalkeeper
            ? null
            : 'Penjaga gawang tidak dikenali oleh sumber data; tidak ada pemain yang dipilih sebagai pengganti GK.'),
  );
}

List<int>? parseFormation(String value) {
  final pieces = value.trim().split(RegExp(r'[-–\s]+'));
  if (pieces.isEmpty || pieces.any((part) => int.tryParse(part) == null)) {
    return null;
  }
  final counts = pieces.map(int.parse).toList();
  if (counts.any((count) => count < 1 || count > 6) || counts.length < 2) {
    return null;
  }
  return counts;
}

List<List<LineupPlayer>>? _formationRows(
  List<LineupPlayer> players,
  LineupPlayer? goalkeeper,
  List<int> defenseToAttack,
) {
  final defenders = players
      .where((p) => p.role == LineupRole.defender)
      .toList();
  var midfielders = players
      .where((p) => p.role == LineupRole.midfielder)
      .toList();
  final forwards = players.where((p) => p.role == LineupRole.forward).toList();
  if (defenders.length != defenseToAttack.first ||
      forwards.length < defenseToAttack.last) {
    return null;
  }

  final frontCount = defenseToAttack.last;
  final orderedForwards = [...forwards]
    ..sort(
      (a, b) =>
          _frontPriority(b.position).compareTo(_frontPriority(a.position)),
    );
  final frontLine = orderedForwards.take(frontCount).toList();
  final wideForwards = orderedForwards.skip(frontCount).toList();
  if (wideForwards.any((player) => !_isWideForward(player.position))) {
    return null;
  }
  midfielders = [...midfielders, ...wideForwards];
  if (midfielders.length !=
      defenseToAttack
          .skip(1)
          .take(defenseToAttack.length - 2)
          .fold<int>(0, (sum, n) => sum + n)) {
    return null;
  }

  final rows = List<List<LineupPlayer>>.generate(
    defenseToAttack.length,
    (_) => <LineupPlayer>[],
  );
  rows.first.addAll(_sortLateral(frontLine));
  rows.last.addAll(_sortLateral(defenders));
  final midfieldCounts = defenseToAttack
      .skip(1)
      .take(defenseToAttack.length - 2)
      .toList()
      .reversed
      .toList();
  if (midfieldCounts.isNotEmpty) {
    final midfieldRows = _midfieldRows(midfielders, midfieldCounts);
    if (midfieldRows == null) return null;
    for (var index = 0; index < midfieldRows.length; index++) {
      rows[index + 1].addAll(midfieldRows[index]);
    }
  }
  if (goalkeeper != null) rows.add([goalkeeper]);
  return rows.where((row) => row.isNotEmpty).toList();
}

List<List<LineupPlayer>>? _midfieldRows(
  List<LineupPlayer> midfielders,
  List<int> attackToDefenseCounts,
) {
  if (attackToDefenseCounts.length == 1) {
    return midfielders.length == attackToDefenseCounts.single
        ? [_sortLateral(midfielders)]
        : null;
  }
  if (attackToDefenseCounts.length == 2) {
    final attacking = _sortLateral(
      midfielders
          .where(
            (player) =>
                player.midfieldBand == MidfieldBand.attacking ||
                _isWideForward(player.position),
          )
          .toList(),
    );
    final defensive = _sortLateral(
      midfielders
          .where(
            (player) =>
                player.midfieldBand != MidfieldBand.attacking &&
                !_isWideForward(player.position),
          )
          .toList(),
    );
    if (attacking.length != attackToDefenseCounts.first ||
        defensive.length != attackToDefenseCounts.last) {
      return null;
    }
    return [attacking, defensive];
  }
  final attacking = _sortLateral(
    midfielders
        .where(
          (p) =>
              p.midfieldBand == MidfieldBand.attacking ||
              _isWideForward(p.position),
        )
        .toList(),
  );
  final defensive = _sortLateral(
    midfielders.where((p) => p.midfieldBand == MidfieldBand.defensive).toList(),
  );
  final central = _sortLateral(
    midfielders.where((p) => p.midfieldBand == MidfieldBand.central).toList(),
  );
  if (attacking.length != attackToDefenseCounts.first ||
      defensive.length != attackToDefenseCounts.last ||
      central.length !=
          attackToDefenseCounts
              .skip(1)
              .take(attackToDefenseCounts.length - 2)
              .fold<int>(0, (sum, n) => sum + n)) {
    return null;
  }
  final rows = <List<LineupPlayer>>[attacking];
  var offset = 0;
  for (final count
      in attackToDefenseCounts.skip(1).take(attackToDefenseCounts.length - 2)) {
    rows.add(central.sublist(offset, offset + count));
    offset += count;
  }
  rows.add(defensive);
  return rows;
}

bool _isWideForward(String position) =>
    const {
      'lw',
      'rw',
      'left winger',
      'right winger',
      'winger',
    }.contains(position.trim().toLowerCase()) ||
    RegExp(
      r'^(?:cf[- ]?(?:l|r)|(?:center|centre)\s*[- ]?(?:left|right|l|r)\s+forward)$',
    ).hasMatch(position.trim().toLowerCase());

int _frontPriority(String position) {
  final normalized = position.trim().toLowerCase();
  if (const {
    'st',
    'cf',
    'striker',
    'centre forward',
    'center forward',
  }.contains(normalized)) {
    return 3;
  }
  if (const {'f', 'fw', 'forward'}.contains(normalized)) return 2;
  return 1;
}

List<List<LineupPlayer>> _positionRows(
  List<LineupPlayer> players,
  LineupPlayer? goalkeeper,
) {
  final rows = <List<LineupPlayer>>[];
  for (final role in const [
    LineupRole.forward,
    LineupRole.midfielder,
    LineupRole.defender,
  ]) {
    final row = _sortLateral(
      players.where((player) => player.role == role).toList(),
    );
    if (row.isNotEmpty) rows.add(row);
  }
  if (goalkeeper != null) rows.add([goalkeeper]);
  return rows;
}

List<LineupPlayer> _sortLateral(List<LineupPlayer> players) =>
    players..sort((a, b) {
      final position = _lateralRank(a.position)
          .compareTo(_lateralRank(b.position));
      if (position != 0) return position;
      final jerseyA = int.tryParse(a.number) ?? 99;
      final jerseyB = int.tryParse(b.number) ?? 99;
      final jersey = jerseyA.compareTo(jerseyB);
      return jersey == 0 ? a.name.compareTo(b.name) : jersey;
    });

int _lateralRank(String position) {
  final value = position.toLowerCase();
  if (value.startsWith('l') || value.contains('left')) return 0;
  if (value.startsWith('r') || value.contains('right')) return 2;
  return 1;
}

(double, double)? normalizedPitchPoint(
  LineupPlayer player,
  List<LineupPlayer> players,
) {
  final usesDirect = players.every((value) => value.hasDirectCoordinates);
  if (usesDirect && player.hasDirectCoordinates) {
    final goalkeepers = players
        .where((value) => value.role == LineupRole.goalkeeper)
        .toList();
    if (goalkeepers.length != 1) return null;
    final goalkeeper = goalkeepers.single;
    final xScale = _directCoordinateScale(players, useX: true);
    final yScale = _directCoordinateScale(players, useX: false);
    final keeperY = goalkeeper.y! / yScale;
    final shouldFlipY = keeperY < .5;
    final y = player.y! / yScale;
    return (
      (player.x! / xScale).clamp(0.03, .97).toDouble(),
      (shouldFlipY ? 1 - y : y).clamp(.03, .97).toDouble(),
    );
  }
  if (!players.every((value) => value.hasGridCoordinates) ||
      !player.hasGridCoordinates) {
    return null;
  }
  final minRow = players
      .map((value) => value.gridRow!)
      .reduce((a, b) => a < b ? a : b);
  final maxRow = players
      .map((value) => value.gridRow!)
      .reduce((a, b) => a > b ? a : b);
  final minColumn = players
      .map((value) => value.gridColumn!)
      .reduce((a, b) => a < b ? a : b);
  final maxColumn = players
      .map((value) => value.gridColumn!)
      .reduce((a, b) => a > b ? a : b);
  final x = maxColumn == minColumn
      ? .5
      : (player.gridColumn! - minColumn) / (maxColumn - minColumn);
  final rowFraction = maxRow == minRow
      ? .5
      : (player.gridRow! - minRow) / (maxRow - minRow);
  final goalkeeper = players.singleWhere(
    (value) => value.role == LineupRole.goalkeeper,
  );
  final ownGoalAtMinRow = goalkeeper.gridRow == minRow;
  final yFromOwnGoal = ownGoalAtMinRow ? rowFraction : 1 - rowFraction;
  return (
    x.clamp(.03, .97).toDouble(),
    (1 - yFromOwnGoal).clamp(.03, .97).toDouble(),
  );
}

bool _goalkeeperIsOnPitchEnd(
  List<LineupPlayer> players,
  LineupPlayer goalkeeper,
  String mode,
) {
  if (mode == 'direct') {
    final y = goalkeeper.y! / _directCoordinateScale(players, useX: false);
    return y <= .35 || y >= .65;
  }
  final rows = players.map((player) => player.gridRow!).toList();
  final minRow = rows.reduce((a, b) => a < b ? a : b);
  final maxRow = rows.reduce((a, b) => a > b ? a : b);
  return goalkeeper.gridRow == minRow || goalkeeper.gridRow == maxRow;
}

double _directCoordinateScale(
  List<LineupPlayer> players, {
  required bool useX,
}) {
  final maxCoordinate = players
      .map((player) => (useX ? player.x! : player.y!).abs())
      .reduce((a, b) => a > b ? a : b);
  if (maxCoordinate <= 1) return 1;
  return maxCoordinate <= 100 ? 100 : maxCoordinate;
}

(int, int)? _gridCoordinates(dynamic value) {
  if (value is Map) {
    final row = int.tryParse('${value['row'] ?? value['y'] ?? ''}');
    final column = int.tryParse(
      '${value['column'] ?? value['col'] ?? value['x'] ?? ''}',
    );
    if (row != null && column != null) return (row, column);
  }
  final match = RegExp(r'^\s*(\d+)\s*[:;,]\s*(\d+)\s*$').firstMatch('$value');
  if (match == null) return null;
  return (int.parse(match.group(1)!), int.parse(match.group(2)!));
}

(double, double)? _coordinates(dynamic value, Map<String, dynamic> data) {
  final map = _asStringMap(value);
  final x = _number(map?['x'] ?? map?['left'] ?? data['x']);
  final y = _number(map?['y'] ?? map?['top'] ?? data['y']);
  if (x == null || y == null) return null;
  return (x, y);
}

double? _number(dynamic value) =>
    value is num ? value.toDouble() : double.tryParse('$value');

Map<String, dynamic>? _asStringMap(dynamic value) =>
    value is Map ? value.map((key, item) => MapEntry('$key', item)) : null;

String _positionLabel(dynamic value) {
  if (value is String || value is num) return '$value'.trim();
  final map = _asStringMap(value);
  if (map == null) return '';
  for (final key in const [
    'abbreviation',
    'abbr',
    'shortName',
    'displayName',
    'name',
  ]) {
    final text = '${map[key] ?? ''}'.trim();
    if (text.isNotEmpty) return text;
  }
  return _positionLabel(map['type']);
}

String _firstText(Iterable<dynamic> values) {
  for (final value in values) {
    final text = value == null ? '' : '$value'.trim();
    if (text.isNotEmpty && text != 'null') return text;
  }
  return '';
}

String? _httpsUrl(dynamic value) {
  if (value is! String || value.isEmpty) return null;
  final uri = Uri.tryParse(value);
  return uri != null && uri.scheme == 'https' && uri.hasAuthority
      ? value
      : null;
}
