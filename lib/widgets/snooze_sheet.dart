import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/models.dart';
import '../services/sound_haptics.dart';
import '../theme/tempo_theme.dart';
import 'clay_glass.dart';

/// Calm ceramic Smart Snooze Sheet: lets users snooze an item for 15m, 30m,
/// 1h, Tonight 20:00, or Tomorrow 09:00 in a single tap.
Future<DateTime?> showSmartSnoozeSheet(
  BuildContext context, {
  required TempoItemModel item,
}) {
  final now = DateTime.now();
  final tonight = DateTime(now.year, now.month, now.day, 20, 0);
  final tomorrowMorning = DateTime(now.year, now.month, now.day + 1, 9, 0);

  final options = <(String, String, DateTime)>[
    (
      'In 15 minutes',
      DateFormat('HH:mm').format(now.add(const Duration(minutes: 15))),
      now.add(const Duration(minutes: 15)),
    ),
    (
      'In 30 minutes',
      DateFormat('HH:mm').format(now.add(const Duration(minutes: 30))),
      now.add(const Duration(minutes: 30)),
    ),
    (
      'In 1 hour',
      DateFormat('HH:mm').format(now.add(const Duration(hours: 1))),
      now.add(const Duration(hours: 1)),
    ),
    if (tonight.isAfter(now.add(const Duration(minutes: 45))))
      ('Tonight', '20:00', tonight),
    (
      'Tomorrow morning',
      '${DateFormat('EEE').format(tomorrowMorning)} 09:00',
      tomorrowMorning,
    ),
  ];

  return showModalBottomSheet<DateTime>(
    context: context,
    useRootNavigator: false,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final p = TempoPalette.of(ctx);
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        child: GlassSurface(
          strong: true,
          borderRadius: 30,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.alarmClock, color: p.warning, size: 19),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        'Snooze "${item.title}"',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(ctx).textTheme.titleLarge,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ...options.map(
                  (opt) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ClayCard(
                      borderRadius: 18,
                      elevation: 0.5,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      onTap: () {
                        SoundHaptics.snooze();
                        Navigator.pop(ctx, opt.$3);
                      },
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              opt.$1,
                              style: Theme.of(ctx).textTheme.titleSmall,
                            ),
                          ),
                          Text(
                            opt.$2,
                            style: Theme.of(ctx)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: p.warning),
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
      );
    },
  );
}
