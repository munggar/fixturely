import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:material_ui/material_ui.dart';

import 'api.dart';

enum MatchDatePreset { all, today, yesterday, last7, last30, single, range }

@immutable
class MatchDateFilter {
  const MatchDateFilter(this.preset, {this.from, this.to});

  final MatchDatePreset preset;
  final DateTime? from;
  final DateTime? to;

  static const all = MatchDateFilter(MatchDatePreset.all);

  MatchDateFilter singleDay(DateTime day) => MatchDateFilter(
    MatchDatePreset.single,
    from: DateTime(day.year, day.month, day.day),
    to: DateTime(day.year, day.month, day.day),
  );

  MatchDateFilter dateRange(DateTime start, DateTime end) {
    final first = DateTime(start.year, start.month, start.day);
    final last = DateTime(end.year, end.month, end.day);
    return MatchDateFilter(
      MatchDatePreset.range,
      from: first.isAfter(last) ? last : first,
      to: first.isAfter(last) ? first : last,
    );
  }

  (DateTime, DateTime) resolve({required int tab, DateTime? now}) {
    final current = now ?? jakartaNow();
    final today = DateTime(current.year, current.month, current.day);
    switch (preset) {
      case MatchDatePreset.all:
        // Include the current and previous league seasons, plus the upcoming
        // fortnight. The fetcher splits this into provider-safe windows.
        final currentSeasonStartYear = today.month >= 7
            ? today.year
            : today.year - 1;
        return (DateTime(currentSeasonStartYear - 1, 7), addDays(today, 14));
      case MatchDatePreset.today:
        return (today, today);
      case MatchDatePreset.yesterday:
        final day = addDays(today, -1);
        return (day, day);
      case MatchDatePreset.last7:
        return (addDays(today, -6), today);
      case MatchDatePreset.last30:
        return (addDays(today, -29), today);
      case MatchDatePreset.single:
      case MatchDatePreset.range:
        final first = from ?? today;
        return (first, to ?? first);
    }
  }

  bool includes(Game game, {required int tab, DateTime? now}) {
    final range = resolve(tab: tab, now: now);
    final day = DateTime(game.time.year, game.time.month, game.time.day);
    return !day.isBefore(range.$1) && !day.isAfter(range.$2);
  }

  String encode() => [
    preset.name,
    from == null ? '' : ymd(from!),
    to == null ? '' : ymd(to!),
  ].join('|');

  static MatchDateFilter decode(String? value) {
    if (value == null || value.isEmpty) return all;
    final parts = value.split('|');
    final preset = MatchDatePreset.values.where(
      (item) => item.name == parts.first,
    );
    if (preset.isEmpty) return all;
    DateTime? dateAt(int index) {
      if (parts.length <= index || parts[index].isEmpty) return null;
      final value = parts[index].split('-');
      if (value.length != 3) return null;
      final year = int.tryParse(value[0]);
      final month = int.tryParse(value[1]);
      final day = int.tryParse(value[2]);
      if (year == null || month == null || day == null) return null;
      final date = DateTime(year, month, day);
      return date.year == year && date.month == month && date.day == day
          ? date
          : null;
    }

    return MatchDateFilter(preset.first, from: dateAt(1), to: dateAt(2));
  }

  String get label => switch (preset) {
    MatchDatePreset.all => 'Semua tanggal',
    MatchDatePreset.today => 'Hari ini',
    MatchDatePreset.yesterday => 'Kemarin',
    MatchDatePreset.last7 => '7 hari',
    MatchDatePreset.last30 => '30 hari',
    MatchDatePreset.single => from == null ? 'Pilih tanggal' : ymd(from!),
    MatchDatePreset.range =>
      from == null || to == null
          ? 'Pilih rentang'
          : '${ymd(from!)} — ${ymd(to!)}',
  };
}

class MatchDateFilterBar extends StatelessWidget {
  const MatchDateFilterBar({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final MatchDateFilter value;
  final ValueChanged<MatchDateFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final options = <(String, MatchDatePreset)>[
      ('Semua', MatchDatePreset.all),
      ('Hari ini', MatchDatePreset.today),
      ('Kemarin', MatchDatePreset.yesterday),
      ('7 hari', MatchDatePreset.last7),
      ('30 hari', MatchDatePreset.last30),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: BackdropFilter(
          // Preserve the glass treatment without a large filter layer on
          // entry-level Android devices.
          filter: ImageFilter.blur(
            sigmaX: defaultTargetPlatform == TargetPlatform.android ? 1 : 7,
            sigmaY: defaultTargetPlatform == TargetPlatform.android ? 1 : 7,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surface.withValues(alpha: .78),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colors.onSurface.withValues(alpha: .1)),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              child: Row(
                children: [
                  for (final option in options)
                    Padding(
                      padding: const EdgeInsets.only(right: 7),
                      child: ChoiceChip(
                        label: Text(option.$1),
                        selected: value.preset == option.$2,
                        onSelected: (_) =>
                            onChanged(MatchDateFilter(option.$2)),
                      ),
                    ),
                  IconButton.filledTonal(
                    tooltip: 'Pilih satu tanggal',
                    onPressed: () async {
                      final initial = value.from ?? jakartaNow();
                      final selected = await showDatePicker(
                        context: context,
                        initialDate: initial,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2035),
                        helpText: 'Pilih tanggal pertandingan',
                      );
                      if (selected != null) {
                        onChanged(value.singleDay(selected));
                      }
                    },
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filledTonal(
                    tooltip: 'Pilih rentang tanggal',
                    onPressed: () async {
                      final now = jakartaNow();
                      final selected = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2035),
                        initialDateRange: DateTimeRange(
                          start: value.from ?? addDays(now, -6),
                          end: value.to ?? now,
                        ),
                        helpText: 'Pilih rentang pertandingan',
                      );
                      if (selected != null) {
                        onChanged(
                          value.dateRange(selected.start, selected.end),
                        );
                      }
                    },
                    icon: const Icon(Icons.date_range_outlined, size: 18),
                  ),
                  if (value.preset == MatchDatePreset.single ||
                      value.preset == MatchDatePreset.range)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Chip(
                        avatar: const Icon(Icons.filter_alt_outlined, size: 16),
                        label: Text(value.label),
                      ),
                    ),
                  if (value.preset == MatchDatePreset.single ||
                      value.preset == MatchDatePreset.range)
                    IconButton(
                      tooltip: 'Reset filter tanggal',
                      onPressed: () => onChanged(MatchDateFilter.all),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
