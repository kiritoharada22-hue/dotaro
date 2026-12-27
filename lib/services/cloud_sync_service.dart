import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../domain/models.dart';

class CloudSyncReport {
  const CloudSyncReport({
    required this.success,
    required this.message,
    this.pushedItems = 0,
    this.pulledItems = 0,
    this.pushedCompletions = 0,
    this.pulledCompletions = 0,
  });

  final bool success;
  final String message;
  final int pushedItems;
  final int pulledItems;
  final int pushedCompletions;
  final int pulledCompletions;
}

/// Real bidirectional Supabase PostgREST + Auth + Sharing service.
/// Works across Android, iOS, and Web once Supabase URL & Anon Key are entered.
class CloudSyncService {
  CloudSyncService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  void dispose() => _client.close();

  Map<String, String> _headers(AppSettings settings) {
    final token = settings.supabaseAccessToken.trim().isNotEmpty
        ? settings.supabaseAccessToken.trim()
        : settings.supabaseAnonKey.trim();
    return {
      'apikey': settings.supabaseAnonKey.trim(),
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
      'Prefer': 'resolution=merge-duplicates,return=minimal',
    };
  }

  String _baseUrl(AppSettings settings) {
    var u = settings.supabaseUrl.trim();
    if (u.endsWith('/')) u = u.substring(0, u.length - 1);
    return u;
  }

  Future<(bool, String, String?)> signInWithEmail({
    required AppSettings settings,
    required String email,
    required String password,
  }) async {
    if (!settings.hasSupabaseConfig) {
      return (false, 'Enter Supabase URL and Anon Key first.', null);
    }
    try {
      final uri = Uri.parse(
        '${_baseUrl(settings)}/auth/v1/token?grant_type=password',
      );
      final res = await _client
          .post(
            uri,
            headers: {
              'apikey': settings.supabaseAnonKey.trim(),
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'email': email.trim(), 'password': password}),
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final token = data['access_token'] as String?;
        return (true, 'Signed in to Supabase!', token);
      }
      return (false, 'Auth error (${res.statusCode}): ${res.body}', null);
    } catch (e) {
      return (false, 'Network error: $e', null);
    }
  }

  Future<CloudSyncReport> sync({
    required AppSettings settings,
    required List<TempoItemModel> localItems,
    required List<CompletionRecord> localCompletions,
    required Future<void> Function(TempoItemModel item) onUpsertLocalItem,
    required Future<void> Function(CompletionRecord comp) onUpsertLocalCompletion,
  }) async {
    if (!settings.hasSupabaseConfig) {
      return const CloudSyncReport(
        success: false,
        message: 'Add your Supabase Project URL & Anon Key in Settings to sync.',
      );
    }

    final base = _baseUrl(settings);
    final headers = _headers(settings);
    final workspace = settings.supabaseWorkspaceKey.trim().isEmpty
        ? 'personal'
        : settings.supabaseWorkspaceKey.trim();

    try {
      // 1. Pull remote items
      final itemsUri = Uri.parse(
        '$base/rest/v1/tempo_items?workspace_key=eq.${Uri.encodeComponent(workspace)}&select=*',
      );
      final pullRes = await _client
          .get(itemsUri, headers: headers)
          .timeout(const Duration(seconds: 20));
      if (pullRes.statusCode < 200 || pullRes.statusCode >= 300) {
        return CloudSyncReport(
          success: false,
          message:
              'Supabase pull failed (${pullRes.statusCode}). Run supabase/schema.sql in your project first.',
        );
      }

      final remoteList = (jsonDecode(pullRes.body) as List<dynamic>)
          .map((e) => _itemFromSupabaseRow(Map<String, dynamic>.from(e as Map)))
          .toList();
      final remoteById = {for (final r in remoteList) r.id: r};
      final localById = {for (final l in localItems) l.id: l};

      var pulledItems = 0;
      final toPush = <Map<String, dynamic>>[];

      // Merge remote -> local (last-write-wins by updatedAt)
      for (final r in remoteList) {
        final local = localById[r.id];
        if (local == null || r.updatedAt.isAfter(local.updatedAt)) {
          await onUpsertLocalItem(r);
          pulledItems++;
        }
      }

      // Collect local -> remote
      for (final l in localItems) {
        final remote = remoteById[l.id];
        if (remote == null || l.updatedAt.isAfter(remote.updatedAt)) {
          toPush.add(_itemToSupabaseRow(l, workspace));
        }
      }

      if (toPush.isNotEmpty) {
        var pushRes = await _client
            .post(
              Uri.parse('$base/rest/v1/tempo_items?on_conflict=id'),
              headers: headers,
              body: jsonEncode(toPush),
            )
            .timeout(const Duration(seconds: 20));
        // Graceful fallback if user's Supabase table uses older schema without `extra_json`
        if (pushRes.statusCode == 400 && pushRes.body.contains('extra_json')) {
          final legacyPush = toPush
              .map((row) => Map<String, dynamic>.from(row)..remove('extra_json'))
              .toList();
          pushRes = await _client
              .post(
                Uri.parse('$base/rest/v1/tempo_items?on_conflict=id'),
                headers: headers,
                body: jsonEncode(legacyPush),
              )
              .timeout(const Duration(seconds: 20));
        }
        if (pushRes.statusCode < 200 || pushRes.statusCode >= 300) {
          return CloudSyncReport(
            success: false,
            message: 'Supabase push failed (${pushRes.statusCode}): ${pushRes.body}',
          );
        }
      }

      // 2. Sync completions
      final compUri = Uri.parse(
        '$base/rest/v1/tempo_completions?workspace_key=eq.${Uri.encodeComponent(workspace)}&select=*',
      );
      final compPullRes = await _client
          .get(compUri, headers: headers)
          .timeout(const Duration(seconds: 20));
      var pulledComps = 0;
      var pushedComps = 0;
      if (compPullRes.statusCode >= 200 && compPullRes.statusCode < 300) {
        final remoteComps = (jsonDecode(compPullRes.body) as List<dynamic>)
            .map(
              (e) => _compFromSupabaseRow(Map<String, dynamic>.from(e as Map)),
            )
            .toList();
        final remoteCompMap = {for (final c in remoteComps) c.id: c};
        final localCompMap = {for (final c in localCompletions) c.id: c};

        for (final rc in remoteComps) {
          final lc = localCompMap[rc.id];
          if (lc == null || rc.updatedAt.isAfter(lc.updatedAt)) {
            await onUpsertLocalCompletion(rc);
            pulledComps++;
          }
        }
        final compToPush = <Map<String, dynamic>>[];
        for (final lc in localCompletions) {
          final rc = remoteCompMap[lc.id];
          if (rc == null || lc.updatedAt.isAfter(rc.updatedAt)) {
            compToPush.add({
              'id': lc.id,
              'workspace_key': workspace,
              'item_id': lc.itemId,
              'date_key': lc.dateKey,
              'state': lc.state.key,
              'completed_at': lc.completedAt.toUtc().toIso8601String(),
              'updated_at': lc.updatedAt.toUtc().toIso8601String(),
            });
          }
        }
        if (compToPush.isNotEmpty) {
          await _client
              .post(
                Uri.parse('$base/rest/v1/tempo_completions?on_conflict=id'),
                headers: headers,
                body: jsonEncode(compToPush),
              )
              .timeout(const Duration(seconds: 20));
          pushedComps = compToPush.length;
        }
      }

      return CloudSyncReport(
        success: true,
        message:
            'Synced! Pushed ${toPush.length} items, pulled $pulledItems items.',
        pushedItems: toPush.length,
        pulledItems: pulledItems,
        pushedCompletions: pushedComps,
        pulledCompletions: pulledComps,
      );
    } catch (e) {
      return CloudSyncReport(
        success: false,
        message: 'Cloud sync failed: $e',
      );
    }
  }

  /// Creates a shareable snapshot in Supabase and returns a short code (e.g. TEMPO-4821).
  Future<(bool, String)> createShareCode({
    required AppSettings settings,
    required String title,
    required String backupJson,
  }) async {
    if (!settings.hasSupabaseConfig) {
      return (false, 'Configure Supabase first to publish cloud share links.');
    }
    final rng = Random();
    final code =
        'DOTARO-${1000 + rng.nextInt(8999)}-${String.fromCharCode(65 + rng.nextInt(26))}${String.fromCharCode(65 + rng.nextInt(26))}';
    try {
      final res = await _client
          .post(
            Uri.parse('${_baseUrl(settings)}/rest/v1/tempo_shares'),
            headers: _headers(settings),
            body: jsonEncode({
              'share_code': code,
              'title': title,
              'payload_json': backupJson,
            }),
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        return (true, code);
      }
      return (false, 'Share failed (${res.statusCode}): ${res.body}');
    } catch (e) {
      return (false, 'Share error: $e');
    }
  }

  Future<(bool, String)> fetchSharePayload({
    required AppSettings settings,
    required String shareCode,
  }) async {
    if (!settings.hasSupabaseConfig) {
      return (false, 'Configure Supabase first to fetch cloud share codes.');
    }
    try {
      final uri = Uri.parse(
        '${_baseUrl(settings)}/rest/v1/tempo_shares?share_code=eq.${Uri.encodeComponent(shareCode.trim().toUpperCase())}&select=payload_json',
      );
      final res = await _client
          .get(uri, headers: _headers(settings))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final list = jsonDecode(res.body) as List<dynamic>;
        if (list.isEmpty) return (false, 'Share code not found.');
        final payload = (list.first as Map<String, dynamic>)['payload_json']
            as String?;
        if (payload == null) return (false, 'Empty share payload.');
        return (true, payload);
      }
      return (false, 'Fetch failed (${res.statusCode}).');
    } catch (e) {
      return (false, 'Fetch error: $e');
    }
  }

  Map<String, dynamic> _itemToSupabaseRow(
    TempoItemModel item,
    String workspace,
  ) =>
      {
        'id': item.id,
        'workspace_key': workspace,
        'type': item.type.key,
        'title': item.title,
        'notes': item.notes,
        'start_at': item.startAt?.toUtc().toIso8601String(),
        'end_at': item.endAt?.toUtc().toIso8601String(),
        'due_at': item.dueAt?.toUtc().toIso8601String(),
        'start_by_at': item.startByAt?.toUtc().toIso8601String(),
        'repeat_rule_json': item.repeatRule.encode(),
        'priority': item.priority.value,
        'status': item.status.key,
        'snoozed_until': item.snoozedUntil?.toUtc().toIso8601String(),
        'subtasks_json':
            jsonEncode(item.subtasks.map((e) => e.toJson()).toList()),
        'routine_steps_json':
            jsonEncode(item.routineSteps.map((e) => e.toJson()).toList()),
        'links_json': jsonEncode(item.links.map((e) => e.toJson()).toList()),
        'attachments_json':
            jsonEncode(item.attachments.map((e) => e.toJson()).toList()),
        'location_json': item.locationReminder != null
            ? jsonEncode(item.locationReminder!.toJson())
            : null,
        'external_calendar_id': item.externalCalendarId,
        'extra_json': jsonEncode({
          'isAllDay': item.isAllDay,
          'bufferMinutes': item.bufferMinutes,
          if (item.tag != null) 'tag': item.tag,
          'targetCount': item.targetCount,
          if (item.reminderOffsetsMinutes != null)
            'reminderOffsetsMinutes': item.reminderOffsetsMinutes,
        }),
        'updated_at': item.updatedAt.toUtc().toIso8601String(),
        'deleted_at': item.deletedAt?.toUtc().toIso8601String(),
      };

  TempoItemModel _itemFromSupabaseRow(Map<String, dynamic> row) {
    List<T> parseList<T>(
      dynamic raw,
      T Function(Map<String, dynamic>) fromJson,
    ) {
      if (raw is! String || raw.trim().isEmpty) return [];
      try {
        return (jsonDecode(raw) as List<dynamic>)
            .map((e) => fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } catch (_) {
        return [];
      }
    }

    LocationReminder? loc;
    if (row['location_json'] is String &&
        (row['location_json'] as String).isNotEmpty) {
      try {
        loc = LocationReminder.fromJson(
          jsonDecode(row['location_json'] as String) as Map<String, dynamic>,
        );
      } catch (_) {}
    }

    Map<String, dynamic> extra = const {};
    if (row['extra_json'] is String && (row['extra_json'] as String).isNotEmpty) {
      try {
        extra = Map<String, dynamic>.from(
          jsonDecode(row['extra_json'] as String) as Map,
        );
      } catch (_) {}
    }

    return TempoItemModel(
      id: row['id'] as String,
      type: ItemType.fromKey(row['type'] as String? ?? 'schedule'),
      title: row['title'] as String? ?? 'Untitled',
      notes: row['notes'] as String? ?? '',
      startAt: row['start_at'] != null
          ? DateTime.tryParse(row['start_at'] as String)?.toLocal()
          : null,
      endAt: row['end_at'] != null
          ? DateTime.tryParse(row['end_at'] as String)?.toLocal()
          : null,
      dueAt: row['due_at'] != null
          ? DateTime.tryParse(row['due_at'] as String)?.toLocal()
          : null,
      startByAt: row['start_by_at'] != null
          ? DateTime.tryParse(row['start_by_at'] as String)?.toLocal()
          : null,
      repeatRule: RepeatRule.decode(row['repeat_rule_json'] as String? ?? '{}'),
      priority: ItemPriority.fromValue((row['priority'] as num?)?.toInt() ?? 1),
      status: ItemStatus.fromKey(row['status'] as String? ?? 'active'),
      snoozedUntil: row['snoozed_until'] != null
          ? DateTime.tryParse(row['snoozed_until'] as String)?.toLocal()
          : null,
      subtasks: parseList(row['subtasks_json'], Subtask.fromJson),
      routineSteps: parseList(row['routine_steps_json'], RoutineStep.fromJson),
      links: parseList(row['links_json'], ItemLink.fromJson),
      attachments: parseList(row['attachments_json'], ItemAttachment.fromJson),
      locationReminder: loc,
      externalCalendarId: row['external_calendar_id'] as String?,
      isAllDay: extra['isAllDay'] as bool? ?? false,
      bufferMinutes: (extra['bufferMinutes'] as num?)?.toInt() ?? 0,
      tag: extra['tag'] as String?,
      targetCount: (extra['targetCount'] as num?)?.toInt() ?? 1,
      reminderOffsetsMinutes: (extra['reminderOffsetsMinutes'] as List?)
          ?.map((e) => (e as num).toInt())
          .toList(),
      updatedAt: DateTime.tryParse(row['updated_at'] as String? ?? '')
              ?.toLocal() ??
          DateTime.now(),
      deletedAt: row['deleted_at'] != null
          ? DateTime.tryParse(row['deleted_at'] as String)?.toLocal()
          : null,
    );
  }

  CompletionRecord _compFromSupabaseRow(Map<String, dynamic> row) =>
      CompletionRecord(
        id: row['id'] as String,
        itemId: row['item_id'] as String,
        dateKey: row['date_key'] as String,
        state: CompletionState.fromKey(row['state'] as String? ?? 'done'),
        completedAt: DateTime.tryParse(row['completed_at'] as String? ?? '')
                ?.toLocal() ??
            DateTime.now(),
        updatedAt: DateTime.tryParse(row['updated_at'] as String? ?? '')
                ?.toLocal() ??
            DateTime.now(),
      );
}
