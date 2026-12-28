import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/life_os_models.dart';
import '../services/backup_service.dart';
import '../services/song_resolver_service.dart';
import '../services/sound_haptics.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';
import 'advanced_sync_screen.dart';
import 'widget_studio_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final TempoController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _fmtMins(int mins) {
    final h = (mins ~/ 60).toString().padLeft(2, '0');
    final m = (mins % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _pickMinutes({
    required int current,
    required ValueChanged<int> onPicked,
  }) async {
    final t = await showTimePicker(
      context: context,
      useRootNavigator: false,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (t != null) {
      onPicked(t.hour * 60 + t.minute);
    }
  }

  Future<void> _pickHolidayRange() async {
    final s = widget.controller.settings;
    final now = DateTime.now();
    final initialStart = s.holidayStart ?? now;
    final initialEnd = s.holidayEnd ?? now.add(const Duration(days: 7));
    final range = await showDateRangePicker(
      context: context,
      useRootNavigator: false,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
      initialDateRange: DateTimeRange(
        start: initialStart,
        end: initialEnd.isBefore(initialStart) ? initialStart : initialEnd,
      ),
    );
    if (range != null) {
      await widget.controller.updateSettings(
        s.copyWith(
          holidayMode: true,
          holidayStart: range.start,
          holidayEnd: range.end,
        ),
      );
    }
  }

  Future<void> _exportBackup() async {
    final jsonStr = await widget.controller.exportBackupJson();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Backup Ready (JSON v3)'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Includes all items, streaks, focus logs, Life OS data (Gym, Runs, Fuel, Expenses, Bills, Sleep, Notes, Journal), and preferences. Private PIN, API keys, and OAuth tokens are stripped for safety.',
              ),
              const SizedBox(height: 10),
              Container(
                height: 150,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    jsonStr,
                    style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await Clipboard.setData(ClipboardData(text: jsonStr));
              if (ctx.mounted) Navigator.pop(ctx);
              messenger.showSnackBar(
                const SnackBar(content: Text('Backup JSON copied to clipboard')),
              );
            },
            child: const Text('Copy JSON'),
          ),
          FilledButton(
            onPressed: () async {
              final box = context.findRenderObject() as RenderBox?;
              final origin = (box != null && box.hasSize)
                  ? box.localToGlobal(Offset.zero) & box.size
                  : const Rect.fromLTWH(0, 0, 120, 120);
              Navigator.pop(ctx);
              try {
                await SharePlus.instance.share(
                  ShareParams(
                    text: jsonStr,
                    subject: 'Dotaro Backup JSON',
                    sharePositionOrigin: origin,
                  ),
                );
              } catch (_) {
                await Clipboard.setData(ClipboardData(text: jsonStr));
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Copied backup JSON to clipboard.'),
                    ),
                  );
                }
              }
            },
            child: const Text('Share'),
          ),
        ],
      ),
    );
  }

  Future<void> _restoreBackup() async {
    final pasteCtrl = TextEditingController();
    var replaceAll = false;

    final raw = await showDialog<String>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Restore Backup'),
          content: SizedBox(
            width: 340,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      final f = await FilePicker.pickFile(
                        type: FileType.custom,
                        allowedExtensions: const ['json', 'txt'],
                      );
                      if (f != null) {
                        final bytes = await f.readAsBytes();
                        if (ctx.mounted) {
                          setDlg(() => pasteCtrl.text = utf8.decode(bytes));
                        }
                      }
                    } catch (_) {}
                  },
                  icon: const Icon(LucideIcons.folderOpen, size: 16),
                  label: const Text('Pick .json Backup File'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: pasteCtrl,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    hintText: 'Or paste exported Dotaro JSON here...',
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Replace existing data'),
                  subtitle: const Text('Off = merge safely'),
                  value: replaceAll,
                  onChanged: (v) => setDlg(() => replaceAll = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, pasteCtrl.text.trim()),
              child: const Text('Restore'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), pasteCtrl.dispose);
    });

    if (raw == null || raw.isEmpty) return;
    try {
      final count = await widget.controller.restoreBackupJson(
        raw,
        replaceExisting: replaceAll,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Restored $count items successfully.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Invalid backup JSON: $e')),
        );
      }
    }
  }

  Future<void> _exportIcs() async {
    final ics = widget.controller.exportIcsContent();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Calendar Export (.ics)'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Standard RFC 5545 iCalendar file — works offline with Apple Calendar, Google Calendar, Outlook, and university timetables.',
              ),
              const SizedBox(height: 10),
              Container(
                height: 140,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    ics,
                    style:
                        const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await Clipboard.setData(ClipboardData(text: ics));
              if (ctx.mounted) Navigator.pop(ctx);
              messenger.showSnackBar(
                const SnackBar(content: Text('Copied .ics calendar to clipboard')),
              );
            },
            child: const Text('Copy .ics'),
          ),
          FilledButton(
            onPressed: () async {
              final box = context.findRenderObject() as RenderBox?;
              final origin = (box != null && box.hasSize)
                  ? box.localToGlobal(Offset.zero) & box.size
                  : const Rect.fromLTWH(0, 0, 120, 120);
              Navigator.pop(ctx);
              try {
                await SharePlus.instance.share(
                  ShareParams(
                    text: ics,
                    subject: 'Dotaro Calendar (.ics)',
                    sharePositionOrigin: origin,
                  ),
                );
              } catch (_) {
                await Clipboard.setData(ClipboardData(text: ics));
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Copied .ics calendar to clipboard.'),
                    ),
                  );
                }
              }
            },
            child: const Text('Share'),
          ),
        ],
      ),
    );
  }

  Future<void> _importIcs() async {
    final pasteCtrl = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Import Calendar (.ics)'),
          content: SizedBox(
            width: 340,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      final f = await FilePicker.pickFile(
                        type: FileType.custom,
                        allowedExtensions: const ['ics', 'txt'],
                      );
                      if (f != null) {
                        final bytes = await f.readAsBytes();
                        if (ctx.mounted) {
                          setDlg(() => pasteCtrl.text = utf8.decode(bytes));
                        }
                      }
                    } catch (_) {}
                  },
                  icon: const Icon(LucideIcons.calendarPlus, size: 16),
                  label: const Text('Pick .ics Calendar File'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: pasteCtrl,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    hintText: 'Or paste BEGIN:VCALENDAR ... here',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, pasteCtrl.text.trim()),
              child: const Text('Import'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), pasteCtrl.dispose);
    });
    if (raw == null || raw.isEmpty) return;
    final count = await widget.controller.importIcsContent(raw);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count == 0
                ? 'No new events found in .ics file.'
                : 'Imported $count calendar event${count == 1 ? '' : 's'} into Dotaro.',
          ),
        ),
      );
    }
  }

  Future<void> _confirmClearAll() async {
    final p = TempoPalette.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear all local data?'),
        content: const Text(
          'This permanently deletes all schedules, deadlines, routines, streaks, templates, and focus logs on this device. Export a JSON backup first if you want to keep a copy.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: p.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear Everything'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.controller.clearAll();
      await widget.controller.lifeOs.clearAllUserData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cleared all local data.')),
        );
      }
    }
  }

  Future<void> _setCeramicPin() async {
    final los = widget.controller.lifeOs;
    final hasExisting = (los.prefs.pinCode?.length ?? 0) == 4;
    final currentCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? errorMsg;

    final result = await showDialog<String>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(hasExisting ? 'Manage 4-Digit PIN' : 'Set 4-Digit Ceramic PIN'),
          content: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasExisting) ...[
                  TextField(
                    controller: currentCtrl,
                    autofocus: true,
                    maxLength: 4,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Current 4-digit PIN',
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                TextField(
                  controller: pinCtrl,
                  autofocus: !hasExisting,
                  maxLength: 4,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: hasExisting ? 'New 4-digit PIN' : 'New 4 digits',
                    hintText: '1234',
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: confirmCtrl,
                  maxLength: 4,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Confirm 4-digit PIN',
                  ),
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    errorMsg!,
                    style: TextStyle(
                      color: Theme.of(ctx).colorScheme.error,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            if (hasExisting)
              TextButton(
                onPressed: () {
                  if (currentCtrl.text.trim() != los.prefs.pinCode) {
                    setS(() => errorMsg = 'Enter your current PIN first to remove it.');
                    return;
                  }
                  Navigator.pop(ctx, '__REMOVE__');
                },
                child: Text(
                  'Remove',
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (hasExisting && currentCtrl.text.trim() != los.prefs.pinCode) {
                  setS(() => errorMsg = 'Current PIN is incorrect.');
                  return;
                }
                final clean = pinCtrl.text.trim();
                final confirm = confirmCtrl.text.trim();
                if (clean.length != 4 || int.tryParse(clean) == null) {
                  setS(() => errorMsg = 'Enter exactly 4 numeric digits.');
                  return;
                }
                if (clean != confirm) {
                  setS(() => errorMsg = 'PIN entries do not match.');
                  return;
                }
                Navigator.pop(ctx, clean);
              },
              child: const Text('Save PIN'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        currentCtrl.dispose();
        pinCtrl.dispose();
        confirmCtrl.dispose();
      });
    });

    if (result == '__REMOVE__') {
      await los.updatePrefs(
        los.prefs.copyWith(clearPinCode: true, lockJournal: false, lockMoney: false),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ceramic PIN removed.')),
        );
      }
    } else if (result != null) {
      await los.updatePrefs(los.prefs.copyWith(pinCode: result));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('4-digit Ceramic PIN saved & confirmed.')),
        );
      }
    }
  }

  /// Requires verifying the current 4-digit PIN before disabling Journal or Money lock
  /// so nobody can bypass Ceramic PIN Lock by flipping a Settings switch off.
  Future<bool> _verifyCurrentPinToUnlockSetting(String spaceName) async {
    final expected = widget.controller.lifeOs.prefs.pinCode;
    if (expected == null || expected.length != 4) return true;
    final pinCtrl = TextEditingController();
    String? err;
    final verified = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Unlock $spaceName'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter your 4-digit Ceramic PIN to disable $spaceName lock.',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: pinCtrl,
                autofocus: true,
                maxLength: 4,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Current 4-digit PIN'),
              ),
              if (err != null)
                Text(
                  err!,
                  style: TextStyle(
                    color: Theme.of(ctx).colorScheme.error,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (pinCtrl.text.trim() != expected) {
                  setS(() => err = 'Incorrect PIN.');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Confirm'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), pinCtrl.dispose);
    });
    return verified == true;
  }

  Future<void> _openAudioServerDialog() async {
    final s = widget.controller.settings;
    final urlCtrl = TextEditingController(text: s.audioServerUrl);
    final tokenCtrl = TextEditingController(text: s.audioServerToken);
    bool testing = false;
    AudioServerHealth? lastHealth;

    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Private Audio Server (Optional)'),
          content: SizedBox(
            width: 350,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Connect your own self-hosted dotaro_audio_server (PC + Tailscale, spare Android Termux, or VPS) for ad-free Lock Screen YouTube & Spotify audio. Leave empty to use Dotaro\'s built-in full-track in-app player.',
                    style: TextStyle(fontSize: 12.5),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: urlCtrl,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Server URL',
                      hintText: 'http://100.x.y.z:8787 or https://...',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: tokenCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'API Token (optional)',
                      hintText: 'Your API_TOKEN secret',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: testing
                            ? null
                            : () async {
                                setS(() {
                                  testing = true;
                                  lastHealth = null;
                                });
                                final res =
                                    await SongResolverService.testServerConnection(
                                  AudioServerConfig(
                                    url: urlCtrl.text.trim(),
                                    token: tokenCtrl.text.trim(),
                                  ),
                                );
                                if (ctx.mounted) {
                                  setS(() {
                                    testing = false;
                                    lastHealth = res;
                                  });
                                }
                              },
                        icon: testing
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(LucideIcons.activity, size: 15),
                        label: Text(testing ? 'Testing...' : 'Test Connection'),
                      ),
                    ],
                  ),
                  if (lastHealth != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      lastHealth!.message,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: lastHealth!.ok
                            ? const Color(0xFF2F8F63)
                            : Theme.of(ctx).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            if (s.hasAudioServerConfig)
              TextButton(
                onPressed: () async {
                  await widget.controller.updateSettings(
                    s.copyWith(audioServerUrl: '', audioServerToken: ''),
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text(
                  'Disconnect',
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final cfg = AudioServerConfig(
                  url: urlCtrl.text.trim(),
                  token: tokenCtrl.text.trim(),
                );
                await widget.controller.updateSettings(
                  s.copyWith(
                    audioServerUrl: cfg.normalizedBaseUrl,
                    audioServerToken: tokenCtrl.text.trim(),
                  ),
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        urlCtrl.dispose();
        tokenCtrl.dispose();
      });
    });
  }

  int _themeModeIndex(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.system:
        return 0;
      case ThemeMode.light:
        return 1;
      case ThemeMode.dark:
        return 2;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final s = ctrl.settings;
    final p = TempoPalette.of(context);
    final activePreset = TempoThemePreset.fromKey(s.themePreset);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.8);

    final holidayRangeLabel = (s.holidayStart != null && s.holidayEnd != null)
        ? '${DateFormat('d MMM').format(s.holidayStart!)} – ${DateFormat('d MMM yyyy').format(s.holidayEnd!)}'
        : 'All dates while enabled';

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 142),
      children: [
        Text('Settings', style: Theme.of(context).textTheme.displaySmall),
        const SizedBox(height: 16),

        // 1. Studio Appearance & Live Miniature Theme Previews
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SettingsSectionTitle(
                icon: LucideIcons.palette,
                color: p.accent,
                title: 'Studio Appearance',
              ),
              const SizedBox(height: 14),
              ClayMorphSegmentBar(
                labels: const ['System', 'Porcelain', 'Obsidian'],
                selectedIndex: _themeModeIndex(s.themeMode),
                activeColor: p.isDark ? p.schedule : p.textPrimary,
                onSelected: (idx) {
                  final mode = idx == 0
                      ? ThemeMode.system
                      : (idx == 1 ? ThemeMode.light : ThemeMode.dark);
                  ctrl.updateSettings(s.copyWith(themeMode: mode));
                },
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Clay Palettes',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      activePreset.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: p.schedule,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Text-scale-safe Live Interactive Miniature App Preview Carousel!
              SizedBox(
                height: 214 + (textScale - 1.0) * 28,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  itemCount: TempoThemePreset.values.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, idx) {
                    final preset = TempoThemePreset.values[idx];
                    final preview = TempoPalette.forPreset(
                      preset,
                      Theme.of(context).brightness,
                    );
                    return _ThemePreviewCard(
                      preset: preset,
                      preview: preview,
                      selected: activePreset == preset,
                      onTap: () {
                        SoundHaptics.tap();
                        ctrl.updateSettings(
                          s.copyWith(themePreset: preset.name),
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Focus Haptic Time-Pulse'),
                subtitle: const Text(
                  'Subtle halfway & 5-min remaining ceramic pulse in Focus Room',
                ),
                value: s.hapticPulseEnabled,
                onChanged: (v) =>
                    ctrl.updateSettings(s.copyWith(hapticPulseEnabled: v)),
              ),
              const SizedBox(height: 6),
              Text(
                'Daily Calm Capacity',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: const [240, 360, 480, 600].map((mins) {
                  return ClayChip(
                    label: '${mins ~/ 60}h / day',
                    selected: s.dailyCapacityMinutes == mins,
                    color: p.routine,
                    onTap: () => ctrl.updateSettings(
                      s.copyWith(dailyCapacityMinutes: mins),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Tactile Feedback'),
                subtitle: Text(
                  kIsWeb
                      ? 'Soft ceramic marimba tones on taps and completion'
                      : 'Gentle tactile haptics on taps and completion',
                ),
                value: s.soundEffectsEnabled,
                onChanged: (v) =>
                    ctrl.updateSettings(s.copyWith(soundEffectsEnabled: v)),
              ),
              if (kIsWeb)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Mobile Preview Frame'),
                  subtitle:
                      const Text('390×844 floating device bezel on desktop'),
                  value: s.phoneFrameOnWeb,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(phoneFrameOnWeb: v)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 1B. Dotaro v3.0 Life OS, Living Sky, Privacy Lock & Customize Your OS
        ListenableBuilder(
          listenable: ctrl.lifeOs,
          builder: (context, _) {
            final los = ctrl.lifeOs;
            final lp = los.prefs;
            final hasPin = (lp.pinCode?.length ?? 0) == 4;
            const customizableTabs = <(DotaroWorld, String, String)>[
              (DotaroWorld.plan, 'Matrix', 'Plan · Eisenhower Matrix'),
              (DotaroWorld.plan, 'Goals', 'Plan · Life Wheel & Goals'),
              (DotaroWorld.focus, 'Rituals', 'Focus · Chained Rituals'),
              (DotaroWorld.focus, 'Study', 'Focus · Study Flashcards'),
              (DotaroWorld.focus, 'Desk', 'Focus · StandBy Desk Clock'),
              (DotaroWorld.life, 'Fitness', 'Life · Gym & Morning Run'),
              (DotaroWorld.life, 'Fuel', 'Life · Hydration, Caffeine & Protein'),
              (DotaroWorld.life, 'Rest', 'Life · Sleep & AM/PM Care'),
              (DotaroWorld.mind, 'Calm', 'Mind · Breathwork & Worry Dissolver'),
              (DotaroWorld.mind, 'Kiln', 'Mind · Kiln Ceramics & Rewards'),
              (DotaroWorld.vault, 'Money', 'Vault · Money & Savings Jars'),
              (DotaroWorld.vault, 'Shelf', 'Vault · Books & Media Shelf'),
              (DotaroWorld.vault, 'Circle', 'Vault · Circle & Birthdays'),
              (DotaroWorld.vault, 'Tools', 'Vault · Ceramic Toolbox'),
            ];

            return ClayCard(
              borderRadius: 26,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SettingsSectionTitle(
                    icon: LucideIcons.sparkles,
                    color: p.routine,
                    title: 'Dotaro v3.1 Life OS',
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Living Sky Ambient Glow'),
                    subtitle: const Text(
                      'Subtly shifts canvas warmth through dawn, noon, dusk & night',
                    ),
                    value: lp.livingSkyEnabled,
                    onChanged: (v) => los.updatePrefs(
                      lp.copyWith(livingSkyEnabled: v),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Today Live Glance Strip'),
                    subtitle: const Text(
                      '1-tap water, D-Day, Clay & spend micro-tiles on Today',
                    ),
                    value: lp.showGlanceStrip,
                    onChanged: (v) => los.updatePrefs(
                      lp.copyWith(showGlanceStrip: v),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Dynamic Island for All Alerts'),
                    subtitle: const Text(
                      'Mirrors bills, schedules, deadlines, birthdays & sleep checks onto Dynamic Island',
                    ),
                    value: lp.dynamicIslandForAllAlerts,
                    onChanged: (v) => los.updatePrefs(
                      lp.copyWith(dynamicIslandForAllAlerts: v),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Life OS & Hydration Reminders'),
                    subtitle: const Text(
                      'Bill due alerts (3d/1d/due), birthdays, bedtime wind-down & goal-aware water nudges',
                    ),
                    value: lp.hydrationRemindersEnabled,
                    onChanged: (v) => los.updatePrefs(
                      lp.copyWith(hydrationRemindersEnabled: v),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('SideStore 6-Day Refresh Reminder'),
                    subtitle: Text(
                      lp.sideStoreReminderEnabled
                          ? (lp.sideStoreRefreshedAt != null
                              ? 'Last refreshed ${DateFormat('d MMM').format(lp.sideStoreRefreshedAt!)} · alerts on Day 6'
                              : 'Active · gentle Dynamic Island reminder on Day 6')
                          : 'Never let your iPhone sideload expire',
                    ),
                    value: lp.sideStoreReminderEnabled,
                    onChanged: (v) => los.updatePrefs(
                      lp.copyWith(
                        sideStoreReminderEnabled: v,
                        sideStoreRefreshedAt:
                            v ? (lp.sideStoreRefreshedAt ?? DateTime.now()) : null,
                      ),
                    ),
                  ),
                  if (lp.sideStoreReminderEnabled)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: ClayChip(
                          label: 'Just Refreshed Today',
                          icon: LucideIcons.refreshCw,
                          selected: false,
                          color: p.routine,
                          onTap: () async {
                            await los.markSideStoreRefreshedNow();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'SideStore timer reset — next reminder in 6 days.',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Use Pounds (lb) in Gym Studio'),
                    subtitle: Text(
                      lp.useLbs
                          ? 'Showing lb for lifts & body weight'
                          : 'Showing kg for lifts & body weight',
                    ),
                    value: lp.useLbs,
                    onChanged: (v) => los.updatePrefs(lp.copyWith(useLbs: v)),
                  ),
                  const Divider(height: 20),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(LucideIcons.lock, color: p.schedule),
                    title: const Text('4-Digit Ceramic PIN Lock'),
                    subtitle: Text(
                      hasPin
                          ? 'PIN active · protect Journal & Money spaces'
                          : 'Optional offline PIN for private tabs',
                    ),
                    trailing: TextButton(
                      onPressed: _setCeramicPin,
                      child: Text(hasPin ? 'Manage PIN' : 'Set PIN'),
                    ),
                  ),
                  if (hasPin) ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Lock Mood Journal'),
                      value: lp.lockJournal,
                      onChanged: (v) async {
                        if (!v) {
                          final ok = await _verifyCurrentPinToUnlockSetting(
                            'Mood Journal',
                          );
                          if (!ok) return;
                        }
                        await los.updatePrefs(lp.copyWith(lockJournal: v));
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Lock Money Spaces'),
                      value: lp.lockMoney,
                      onChanged: (v) async {
                        if (!v) {
                          final ok = await _verifyCurrentPinToUnlockSetting(
                            'Money Spaces',
                          );
                          if (!ok) return;
                        }
                        await los.updatePrefs(lp.copyWith(lockMoney: v));
                      },
                    ),
                  ],
                  const Divider(height: 20),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(
                      'Customize Your OS (Show / Hide Modules)',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    subtitle: Text(
                      '${lp.hiddenSubtabs.length} hidden · hide any space you don\'t use',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    children: customizableTabs
                        .map(
                          (spec) => SwitchListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(spec.$3),
                            value: los.isSubtabVisible(spec.$1, spec.$2),
                            onChanged: (_) =>
                                los.toggleSubtabHidden(spec.$1, spec.$2),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 14),

        // 2. Home Widgets & Holiday Mode (with Date Range Picker!)
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SettingsSectionTitle(
                icon: LucideIcons.layoutGrid,
                color: p.schedule,
                title: 'Widgets & Holiday Mode',
              ),
              const SizedBox(height: 8),
              Builder(
                builder: (tileCtx) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(LucideIcons.smartphone, color: p.schedule),
                  title: Text(
                    defaultTargetPlatform == TargetPlatform.android
                        ? 'Widget Studio (3 Android Widgets)'
                        : 'Widget Studio (8 Home & 6 Lock Widgets)',
                  ),
                  subtitle: Text(
                    defaultTargetPlatform == TargetPlatform.android
                        ? 'Today, Countdown & Interactive Routine Checklist'
                        : 'Today, Countdown, Checklist, Fuel, Fitness, Mind, Vault + Dynamic Island',
                  ),
                  trailing: const Icon(LucideIcons.chevronRight, size: 18),
                  onTap: () {
                    ClayMorphRoute.pushFromContext<void>(
                      originContext: tileCtx,
                      sourceColor: p.claySurface,
                      sourceRadius: 20,
                      builder: (_) => WidgetStudioScreen(controller: ctrl),
                    );
                  },
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const ClaySculpture(
                  assetName: 'holiday_island.png',
                  fallbackIcon: LucideIcons.palmtree,
                  fallbackColor: Color(0xFFDFAB42),
                  size: 38,
                ),
                title: const Text('Holiday Mode'),
                subtitle: const Text(
                  'Pauses repeating schedules & protects routine streaks',
                ),
                value: s.holidayMode,
                onChanged: (v) =>
                    ctrl.updateSettings(s.copyWith(holidayMode: v)),
              ),
              if (s.holidayMode)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Icon(LucideIcons.calendarRange, color: p.warning),
                  title: const Text('Holiday Date Range'),
                  subtitle: Text(holidayRangeLabel),
                  trailing: s.holidayStart != null
                      ? IconButton(
                          tooltip: 'Clear dates',
                          icon: const Icon(LucideIcons.x, size: 16),
                          onPressed: () => ctrl.updateSettings(
                            s.copyWith(
                              clearHolidayStart: true,
                              clearHolidayEnd: true,
                            ),
                          ),
                        )
                      : const Icon(LucideIcons.chevronRight, size: 16),
                  onTap: _pickHolidayRange,
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. Reminders, Lead Time, Quiet Hours & Daily Summaries
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _SettingsSectionTitle(
                      icon: LucideIcons.bellRing,
                      color: p.deadline,
                      title: 'Reminders & Quiet Hours',
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: p.deadlineSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${ctrl.notifications.lastPlanned.length}/60',
                      style: Theme.of(context)
                          .textTheme
                          .labelSmall
                          ?.copyWith(color: p.deadline),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Deadlines escalate at 7d, 3d, 1d & 3h with Done/Snooze actions. Queue caps at 60 slots (iOS safe).',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Text('Schedule Lead Time',
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: const [0, 5, 10, 15, 30].map((mins) {
                  return ClayChip(
                    label: mins == 0 ? 'At start' : '${mins}m before',
                    selected: s.scheduleReminderLeadMinutes == mins,
                    color: p.schedule,
                    onTap: () => ctrl.updateSettings(
                      s.copyWith(scheduleReminderLeadMinutes: mins),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Quiet Hours'),
                subtitle: Text(
                  '${_fmtMins(s.quietStartMinutes)} – ${_fmtMins(s.quietEndMinutes)}',
                ),
                value: s.quietHoursEnabled,
                onChanged: (v) =>
                    ctrl.updateSettings(s.copyWith(quietHoursEnabled: v)),
              ),
              if (s.quietHoursEnabled)
                Row(
                  children: [
                    TextButton(
                      onPressed: () => _pickMinutes(
                        current: s.quietStartMinutes,
                        onPicked: (m) => ctrl.updateSettings(
                          s.copyWith(quietStartMinutes: m),
                        ),
                      ),
                      child: Text('Start ${_fmtMins(s.quietStartMinutes)}'),
                    ),
                    TextButton(
                      onPressed: () => _pickMinutes(
                        current: s.quietEndMinutes,
                        onPicked: (m) => ctrl.updateSettings(
                          s.copyWith(quietEndMinutes: m),
                        ),
                      ),
                      child: Text('End ${_fmtMins(s.quietEndMinutes)}'),
                    ),
                  ],
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Morning Summary'),
                subtitle: Text('Daily at ${_fmtMins(s.morningSummaryMinutes)}'),
                value: s.morningSummaryEnabled,
                onChanged: (v) =>
                    ctrl.updateSettings(s.copyWith(morningSummaryEnabled: v)),
              ),
              if (s.morningSummaryEnabled)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => _pickMinutes(
                      current: s.morningSummaryMinutes,
                      onPicked: (m) => ctrl.updateSettings(
                        s.copyWith(morningSummaryMinutes: m),
                      ),
                    ),
                    child: Text(
                      'Change morning time (${_fmtMins(s.morningSummaryMinutes)})',
                    ),
                  ),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Evening Summary'),
                subtitle: Text('Daily at ${_fmtMins(s.eveningSummaryMinutes)}'),
                value: s.eveningSummaryEnabled,
                onChanged: (v) =>
                    ctrl.updateSettings(s.copyWith(eveningSummaryEnabled: v)),
              ),
              if (s.eveningSummaryEnabled)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => _pickMinutes(
                      current: s.eveningSummaryMinutes,
                      onPicked: (m) => ctrl.updateSettings(
                        s.copyWith(eveningSummaryMinutes: m),
                      ),
                    ),
                    child: Text(
                      'Change evening time (${_fmtMins(s.eveningSummaryMinutes)})',
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              Text('Alert Sound',
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: const [
                  ('default', 'System'),
                  ('chime', 'Chime'),
                  ('marimba', 'Marimba'),
                  ('bell', 'Warm Bell'),
                ].map((pair) {
                  return ClayChip(
                    label: pair.$2,
                    selected: s.notificationSound == pair.$1,
                    color: p.deadline,
                    onTap: () {
                      if (pair.$1 == 'chime') {
                        SoundHaptics.celebrate();
                      } else if (pair.$1 == 'marimba') {
                        SoundHaptics.checkDone();
                      } else {
                        SoundHaptics.tap();
                      }
                      ctrl.updateSettings(
                        s.copyWith(notificationSound: pair.$1),
                      );
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4. Backup, Sync & Local Data (Developer Sync tucked neatly in sub-page!)
        ClayCard(
          borderRadius: 26,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SettingsSectionTitle(
                icon: LucideIcons.hardDrive,
                color: p.sunshine,
                title: 'Backup, Sync & Data',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ClayChip(
                    label: 'Export JSON',
                    icon: LucideIcons.download,
                    selected: false,
                    color: p.accent,
                    onTap: _exportBackup,
                  ),
                  ClayChip(
                    label: 'Restore JSON',
                    icon: LucideIcons.upload,
                    selected: false,
                    color: p.schedule,
                    onTap: _restoreBackup,
                  ),
                  ClayChip(
                    label: 'Export .ics',
                    icon: LucideIcons.calendarArrowUp,
                    selected: false,
                    color: p.deadline,
                    onTap: _exportIcs,
                  ),
                  ClayChip(
                    label: 'Import .ics',
                    icon: LucideIcons.calendarArrowDown,
                    selected: false,
                    color: p.routine,
                    onTap: _importIcs,
                  ),
                  ClayChip(
                    label: 'Share Summary',
                    icon: LucideIcons.send,
                    selected: false,
                    color: p.routine,
                    onTap: () async {
                      final text =
                          BackupService.buildShareableTextSummary(ctrl.items);
                      await Clipboard.setData(ClipboardData(text: text));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Copied shareable schedule summary.'),
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
              const Divider(height: 24),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(LucideIcons.headphones, color: p.schedule),
                title: const Text('Private Audio Server (Optional)'),
                subtitle: Text(
                  s.hasAudioServerConfig
                      ? 'Connected · Lock Screen YouTube & Spotify audio'
                      : 'Optional · upgrades My Links to ad-free Lock Screen audio',
                ),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
                onTap: _openAudioServerDialog,
              ),
              Builder(
                builder: (syncCtx) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(LucideIcons.cloud, color: p.routine),
                  title: const Text('Sync & Experimental Integrations'),
                  subtitle: Text(
                    s.hasSupabaseConfig || s.hasGoogleCalendarConfig
                        ? 'Cloud sync configured · tap to manage'
                        : 'Supabase, Google Calendar, OCR API & GPS',
                  ),
                  trailing: const Icon(LucideIcons.chevronRight, size: 18),
                  onTap: () {
                    ClayMorphRoute.pushFromContext<void>(
                      originContext: syncCtx,
                      sourceColor: p.claySurface,
                      sourceRadius: 20,
                      builder: (_) => AdvancedSyncScreen(controller: ctrl),
                    );
                  },
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: p.danger),
                  onPressed: _confirmClearAll,
                  icon: const Icon(LucideIcons.trash2, size: 16),
                  label: const Text('Clear All Data & Start Fresh'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            'Dotaro v3.1 · Calm Life OS',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: p.textMuted,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
          ),
        ),
      ],
    );
  }
}

class _SettingsSectionTitle extends StatelessWidget {
  const _SettingsSectionTitle({
    required this.icon,
    required this.color,
    required this.title,
  });

  final IconData icon;
  final Color color;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, color: color, size: 17),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
      ],
    );
  }
}

/// Interactive miniature Tempo UI preview card showing each ceramic clay
/// palette live in both Light Studio and Espresso Dark modes.
class _ThemePreviewCard extends StatelessWidget {
  const _ThemePreviewCard({
    required this.preset,
    required this.preview,
    required this.selected,
    required this.onTap,
  });

  final TempoThemePreset preset;
  final TempoPalette preview;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final host = TempoPalette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '${preset.label} theme preview',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedScale(
          scale: selected ? 1.0 : 0.97,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: SizedBox(
            width: 136,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  height: 162,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [preview.canvasBg, preview.canvasBgBottom],
                    ),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: selected ? preview.schedule : host.clayBorder,
                      width: selected ? 2.4 : 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (selected ? preview.schedule : host.clayShadow)
                            .withValues(alpha: selected ? 0.28 : 0.14),
                        blurRadius: selected ? 16 : 8,
                        offset: Offset(0, selected ? 6 : 3),
                        spreadRadius: -3,
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 32,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: preview.textMuted
                                          .withValues(alpha: 0.55),
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    width: 52,
                                    height: 7.5,
                                    decoration: BoxDecoration(
                                      color: preview.textPrimary,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ],
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: preview.claySurface,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 5,
                                      height: 5,
                                      decoration: BoxDecoration(
                                        color: preview.sunshine,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 3),
                                    Container(
                                      width: 10,
                                      height: 4,
                                      decoration: BoxDecoration(
                                        color: preview.textPrimary
                                            .withValues(alpha: 0.7),
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 7),
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: preview.scheduleCard,
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(
                                  color: preview.clayShadow
                                      .withValues(alpha: 0.14),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Container(
                                            width: 44,
                                            height: 5.5,
                                            decoration: BoxDecoration(
                                              color: preview.textPrimary,
                                              borderRadius:
                                                  BorderRadius.circular(3),
                                            ),
                                          ),
                                          const SizedBox(height: 3.5),
                                          Container(
                                            width: 30,
                                            height: 3.5,
                                            decoration: BoxDecoration(
                                              color: preview.textMuted
                                                  .withValues(alpha: 0.6),
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      width: 18,
                                      height: 18,
                                      decoration: BoxDecoration(
                                        color: preview.schedule
                                            .withValues(alpha: 0.28),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Center(
                                        child: Container(
                                          width: 10,
                                          height: 10,
                                          decoration: BoxDecoration(
                                            color: preview.schedule,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Container(
                                        height: 10,
                                        decoration: BoxDecoration(
                                          color: preview.schedule,
                                          borderRadius:
                                              BorderRadius.circular(5),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Container(
                                      width: 20,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: preview.claySurfaceElevated,
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 5),
                          _MiniPreviewRow(
                            cardColor: preview.claySurface,
                            dotColor: preview.deadline,
                            lineColor: preview.textPrimary,
                            subColor: preview.deadline,
                            barWidth: 0.62,
                          ),
                          const SizedBox(height: 4),
                          _MiniPreviewRow(
                            cardColor: preview.claySurface,
                            dotColor: preview.routine,
                            lineColor: preview.textPrimary,
                            subColor: preview.routine,
                            barWidth: 0.44,
                          ),
                          const Spacer(),
                          Container(
                            height: 16,
                            padding: const EdgeInsets.symmetric(horizontal: 7),
                            decoration: BoxDecoration(
                              color: preview.claySurfaceElevated,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: [
                                BoxShadow(
                                  color: preview.clayShadow
                                      .withValues(alpha: 0.18),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  width: 12,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: preview.clayWell,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                                Container(
                                  width: 5,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: preview.textMuted
                                        .withValues(alpha: 0.55),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: preview.deadline,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                Container(
                                  width: 5,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: preview.textMuted
                                        .withValues(alpha: 0.55),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                Container(
                                  width: 5,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: preview.textMuted
                                        .withValues(alpha: 0.55),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (selected)
                        Positioned(
                          right: 0,
                          top: 0,
                          child: Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: preview.schedule,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: preview.canvasBg,
                                width: 1.8,
                              ),
                            ),
                            child: const Icon(
                              LucideIcons.check,
                              size: 11,
                              color: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  preset.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontSize: 13,
                        color: selected ? preview.schedule : host.textPrimary,
                      ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    for (final c in [
                      preview.schedule,
                      preview.deadline,
                      preview.routine,
                      preview.sunshine,
                    ])
                      Container(
                        width: 10,
                        height: 10,
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniPreviewRow extends StatelessWidget {
  const _MiniPreviewRow({
    required this.cardColor,
    required this.dotColor,
    required this.lineColor,
    required this.subColor,
    required this.barWidth,
  });

  final Color cardColor;
  final Color dotColor;
  final Color lineColor;
  final Color subColor;
  final double barWidth;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: dotColor.withValues(alpha: 0.20),
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: dotColor, width: 1.1),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FractionallySizedBox(
                  widthFactor: barWidth,
                  child: Container(
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: lineColor.withValues(alpha: 0.82),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Container(
                  width: 28,
                  height: 3,
                  decoration: BoxDecoration(
                    color: subColor.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
