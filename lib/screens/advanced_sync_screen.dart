import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../services/v3_device_services.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';
import 'timetable_scan_screen.dart';

const String _supabaseSchemaSnippet = '''
create table if not exists public.tempo_items (
  id text primary key,
  user_id uuid references auth.users(id) on delete cascade,
  workspace_key text not null default 'personal',
  type text not null,
  title text not null,
  notes text not null default '',
  start_at timestamptz, end_at timestamptz, due_at timestamptz, start_by_at timestamptz,
  repeat_rule_json text not null default '{}',
  priority integer not null default 1,
  status text not null default 'active',
  snoozed_until timestamptz,
  subtasks_json text not null default '[]',
  routine_steps_json text not null default '[]',
  links_json text not null default '[]',
  attachments_json text not null default '[]',
  location_json text, external_calendar_id text,
  extra_json text not null default '{}',
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
alter table public.tempo_items add column if not exists extra_json text not null default '{}';
create table if not exists public.tempo_completions (
  id text primary key, user_id uuid, workspace_key text not null default 'personal',
  item_id text not null, date_key text not null,
  state text not null check (state in ('done', 'skipped', 'removed')),
  completed_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.tempo_shares (
  share_code text primary key, title text not null,
  payload_json text not null, created_at timestamptz not null default now()
);
''';

/// Dedicated sub-page for power-user & self-hosted integrations
/// (Supabase Cloud Sync, Google Calendar, OCR API, GPS Proximity),
/// keeping the main Settings tab calm and approachable.
class AdvancedSyncScreen extends StatefulWidget {
  const AdvancedSyncScreen({super.key, required this.controller});

  final TempoController controller;

  @override
  State<AdvancedSyncScreen> createState() => _AdvancedSyncScreenState();
}

class _AdvancedSyncScreenState extends State<AdvancedSyncScreen> {
  Future<void> _openSupabaseDialog() async {
    final s = widget.controller.settings;
    final urlCtrl = TextEditingController(text: s.supabaseUrl);
    final keyCtrl = TextEditingController(text: s.supabaseAnonKey);
    final wsCtrl = TextEditingController(text: s.supabaseWorkspaceKey);
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Supabase Cloud Sync'),
        content: SizedBox(
          width: 350,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Connect your own Supabase project for multi-device sync & cloud share codes. Credentials stay local and are stripped from backups & shares.',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: urlCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Supabase Project URL',
                    hintText: 'https://xxxx.supabase.co',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: keyCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Supabase Anon Key',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: wsCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Workspace Key',
                    hintText: 'personal',
                  ),
                ),
                const SizedBox(height: 12),
                const Divider(),
                const Text(
                  'Optional Email Sign-In (for strict RLS)',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: emailCtrl,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password'),
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(
                      const ClipboardData(text: _supabaseSchemaSnippet),
                    );
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(
                          content: Text('Copied Supabase SQL schema.'),
                        ),
                      );
                    }
                  },
                  icon: const Icon(LucideIcons.copy, size: 16),
                  label: const Text('Copy Supabase SQL Schema'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              var next = s.copyWith(
                supabaseUrl: urlCtrl.text.trim(),
                supabaseAnonKey: keyCtrl.text.trim(),
                supabaseWorkspaceKey: wsCtrl.text.trim().isEmpty
                    ? 'personal'
                    : wsCtrl.text.trim(),
              );
              if (emailCtrl.text.trim().isNotEmpty &&
                  passCtrl.text.isNotEmpty) {
                final (ok, msg, token) =
                    await widget.controller.cloudSync.signInWithEmail(
                  settings: next,
                  email: emailCtrl.text.trim(),
                  password: passCtrl.text,
                );
                if (ok && token != null) {
                  next = next.copyWith(supabaseAccessToken: token);
                }
                if (mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(msg)));
                }
              }
              await widget.controller.updateSettings(next);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save Config'),
          ),
        ],
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        urlCtrl.dispose();
        keyCtrl.dispose();
        wsCtrl.dispose();
        emailCtrl.dispose();
        passCtrl.dispose();
      });
    });
  }

  Future<void> _openGoogleCalendarDialog() async {
    final s = widget.controller.settings;
    final clientCtrl = TextEditingController(text: s.googleClientId);
    final tokenCtrl = TextEditingController(text: s.googleCalendarToken);

    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Google Calendar Sync'),
        content: SizedBox(
          width: 350,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste a Google OAuth 2.0 Access Token (calendar.events scope). Pushed schedules save their Google Event IDs to avoid duplicates.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: clientCtrl,
                decoration: const InputDecoration(
                  labelText: 'Google OAuth Client ID (optional)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: tokenCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'OAuth Bearer Access Token',
                  hintText: 'ya29....',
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
            onPressed: () async {
              await widget.controller.updateSettings(
                s.copyWith(
                  googleClientId: clientCtrl.text.trim(),
                  googleCalendarToken: tokenCtrl.text.trim(),
                ),
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        clientCtrl.dispose();
        tokenCtrl.dispose();
      });
    });
  }

  Future<void> _openImportShareCodeDialog() async {
    final ctrl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Import Cloud Share Code'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Share Code',
            hintText: 'DOTARO-1234-AB',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Import'),
          ),
        ],
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), ctrl.dispose);
    });
    if (code == null || code.isEmpty) return;
    final (_, msg) = await widget.controller.importFromCloudShareCode(code);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _openOcrConfigDialog() async {
    final s = widget.controller.settings;
    final urlCtrl = TextEditingController(text: s.ocrApiEndpoint);
    final keyCtrl = TextEditingController(text: s.ocrApiKey);
    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Timetable OCR Endpoint'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: urlCtrl,
              decoration: const InputDecoration(
                labelText: 'OCR REST Endpoint URL',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: keyCtrl,
              decoration: const InputDecoration(labelText: 'API Key / Bearer'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              await widget.controller.updateSettings(
                s.copyWith(
                  ocrApiEndpoint: urlCtrl.text.trim(),
                  ocrApiKey: keyCtrl.text.trim(),
                ),
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        urlCtrl.dispose();
        keyCtrl.dispose();
      });
    });
  }

  Future<void> _checkLocationProximity() async {
    final (ok, msg, lat, lng) =
        await widget.controller.locationService.captureCurrentLocation();
    if (!mounted) return;
    if (!ok || lat == null || lng == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      return;
    }
    final hits = LocationProximityService.findTriggeredItems(
      items: widget.controller.items,
      currentLat: lat,
      currentLng: lng,
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          hits.isEmpty
              ? 'GPS checked (${lat.toStringAsFixed(3)}, ${lng.toStringAsFixed(3)}): no nearby location reminders.'
              : 'Nearby reminders (${hits.length}): ${hits.map((h) => h.$1.title).join(', ')}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final s = ctrl.settings;

        return Scaffold(
          body: AmbientMeshBackground(
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                children: [
                  Row(
                    children: [
                      ClayIconButton(
                        icon: LucideIcons.arrowLeft,
                        tooltip: 'Back',
                        onPressed: () => Navigator.pop(context),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Sync & Experimental',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Supabase Cloud Sync & Secret-Safe Sharing
                  ClayCard(
                    borderRadius: 26,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(LucideIcons.cloud, color: p.routine, size: 19),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                'Supabase Cloud Sync',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(LucideIcons.database, color: p.routine),
                          title: const Text('Project Configuration'),
                          subtitle: Text(
                            s.hasSupabaseConfig
                                ? 'Connected (${s.supabaseWorkspaceKey})${s.lastSyncedAt != null ? ' · ${DateFormat('HH:mm').format(s.lastSyncedAt!)}' : ''}'
                                : 'Add Supabase URL, Anon Key & SQL schema',
                          ),
                          trailing: const Icon(LucideIcons.settings2, size: 18),
                          onTap: _openSupabaseDialog,
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ClayButton(
                              label: 'Sync Now',
                              icon: LucideIcons.refreshCw,
                              color: p.routine,
                              compact: true,
                              loading: ctrl.syncing,
                              onPressed: () async {
                                final report = await ctrl.runCloudSync();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(report.message)),
                                  );
                                }
                              },
                            ),
                            ClayChip(
                              label: 'Share Code',
                              icon: LucideIcons.share2,
                              selected: false,
                              color: p.accent,
                              onTap: () async {
                                final (ok, codeOrMsg) =
                                    await ctrl.publishCloudShare();
                                if (ok) {
                                  await Clipboard.setData(
                                    ClipboardData(text: codeOrMsg),
                                  );
                                }
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        ok
                                            ? 'Safe share code $codeOrMsg copied (credentials stripped).'
                                            : codeOrMsg,
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                            ClayChip(
                              label: 'Import Code',
                              icon: LucideIcons.download,
                              selected: false,
                              color: p.schedule,
                              onTap: _openImportShareCodeDialog,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Google Calendar Sync
                  ClayCard(
                    borderRadius: 26,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(LucideIcons.calendarSync,
                                color: p.schedule, size: 19),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                'Google Calendar',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('OAuth Access Token'),
                          subtitle: Text(
                            s.hasGoogleCalendarConfig
                                ? 'Configured — ready to pull or push with RRULEs'
                                : 'Add Google OAuth Access Token',
                          ),
                          trailing: const Icon(LucideIcons.settings2, size: 18),
                          onTap: _openGoogleCalendarDialog,
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ClayChip(
                              label: 'Pull Events',
                              icon: LucideIcons.cloudDownload,
                              selected: false,
                              color: p.schedule,
                              onTap: () async {
                                final res =
                                    await ctrl.syncGoogleCalendarImport();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(res.message)),
                                  );
                                }
                              },
                            ),
                            ClayChip(
                              label: 'Push Schedules',
                              icon: LucideIcons.cloudUpload,
                              selected: false,
                              color: p.accent,
                              onTap: () async {
                                final res = await ctrl.syncGoogleCalendarPush();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(res.message)),
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Experimental Device Helpers (OCR & Manual GPS Check)
                  ClayCard(
                    borderRadius: 26,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(LucideIcons.flaskConical,
                                color: p.accent, size: 19),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                'Experimental Tools',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'On-demand GPS proximity check and optional BYO OCR endpoint for timetable scanning.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ClayChip(
                              label: 'Check GPS Proximity',
                              icon: LucideIcons.mapPin,
                              selected: false,
                              color: p.routine,
                              onTap: _checkLocationProximity,
                            ),
                            Builder(
                              builder: (btnCtx) => ClayChip(
                                label: 'Timetable Scan',
                                icon: LucideIcons.camera,
                                selected: false,
                                color: p.schedule,
                                onTap: () {
                                  ClayMorphRoute.pushFromContext<void>(
                                    originContext: btnCtx,
                                    sourceColor: p.scheduleCard,
                                    sourceRadius: 18,
                                    builder: (_) =>
                                        TimetableScanScreen(controller: ctrl),
                                  );
                                },
                              ),
                            ),
                            ClayChip(
                              label: 'OCR API Config',
                              icon: LucideIcons.scanText,
                              selected: s.ocrApiEndpoint.isNotEmpty,
                              color: p.accent,
                              onTap: _openOcrConfigDialog,
                            ),
                          ],
                        ),
                      ],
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
}
