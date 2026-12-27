import 'dart:convert';

import 'package:intl/intl.dart';

import '../domain/models.dart';

class BackupPayload {
  const BackupPayload({
    required this.schemaVersion,
    required this.exportedAt,
    required this.items,
    required this.completions,
    required this.templates,
    required this.focusSessions,
    this.settings,
    this.lifeOs,
  });

  final int schemaVersion;
  final DateTime exportedAt;
  final List<TempoItemModel> items;
  final List<CompletionRecord> completions;
  final List<TemplateModel> templates;
  final List<FocusSessionModel> focusSessions;
  final AppSettings? settings;
  final Map<String, dynamic>? lifeOs;

  Map<String, dynamic> toJson() => {
        'app': 'dotaro',
        'schemaVersion': schemaVersion,
        'exportedAt': exportedAt.toIso8601String(),
        'items': items.map((e) => e.toJson()).toList(),
        'completions': completions.map((e) => e.toJson()).toList(),
        'templates': templates.map((e) => e.toJson()).toList(),
        'focusSessions': focusSessions.map((e) => e.toJson()).toList(),
        if (settings != null) 'settings': settings!.toSafeBackupJson(),
        if (lifeOs != null) 'lifeOs': lifeOs,
      };

  static BackupPayload fromJsonString(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final version = (map['schemaVersion'] as num?)?.toInt() ?? 1;
    final items = (map['items'] as List<dynamic>? ?? [])
        .map((e) => TempoItemModel.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final completions = (map['completions'] as List<dynamic>? ?? [])
        .map(
          (e) => CompletionRecord.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
    final templates = (map['templates'] as List<dynamic>? ?? [])
        .map((e) => TemplateModel.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final focusSessions = (map['focusSessions'] as List<dynamic>? ?? [])
        .map(
          (e) =>
              FocusSessionModel.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
    final settings = map['settings'] is Map
        ? AppSettings.fromJson(
            Map<String, dynamic>.from(map['settings'] as Map),
          )
        : null;
    final lifeOs = map['lifeOs'] is Map
        ? Map<String, dynamic>.from(map['lifeOs'] as Map)
        : null;
    return BackupPayload(
      schemaVersion: version,
      exportedAt: DateTime.tryParse(map['exportedAt'] as String? ?? '') ??
          DateTime.now(),
      items: items,
      completions: completions,
      templates: templates,
      focusSessions: focusSessions,
      settings: settings,
      lifeOs: lifeOs,
    );
  }
}

class BackupService {
  const BackupService._();

  static String encodeBackup({
    required List<TempoItemModel> items,
    required List<CompletionRecord> completions,
    required List<TemplateModel> templates,
    required List<FocusSessionModel> focusSessions,
    required AppSettings settings,
    Map<String, dynamic>? lifeOs,
  }) {
    final payload = BackupPayload(
      schemaVersion: 3,
      exportedAt: DateTime.now(),
      items: items,
      completions: completions,
      templates: templates,
      focusSessions: focusSessions,
      settings: settings,
      lifeOs: lifeOs,
    );
    return const JsonEncoder.withIndent('  ').convert(payload.toJson());
  }

  static String buildShareableTextSummary(List<TempoItemModel> items) {
    final buf = StringBuffer();
    final df = DateFormat('EEE d MMM, HH:mm');
    buf.writeln('Dotaro Plan Snapshot (${DateFormat('d MMM yyyy').format(DateTime.now())})');
    buf.writeln('------------------------------------');

    final schedules =
        items.where((i) => !i.isDeleted && i.type == ItemType.schedule).toList();
    final deadlines =
        items.where((i) => !i.isDeleted && i.type == ItemType.deadline).toList();
    final routines =
        items.where((i) => !i.isDeleted && i.type == ItemType.routine).toList();

    if (schedules.isNotEmpty) {
      buf.writeln('\n[Schedules]');
      for (final s in schedules) {
        final t = s.startAt != null ? df.format(s.startAt!) : 'Anytime';
        buf.writeln('• ${s.title} — $t (${s.repeatRule.summary})');
      }
    }
    if (deadlines.isNotEmpty) {
      buf.writeln('\n[Deadlines]');
      for (final d in deadlines) {
        final t = d.dueAt != null ? df.format(d.dueAt!) : 'No due date';
        buf.writeln('• ${d.title} — Due $t [${d.priority.label}]');
      }
    }
    if (routines.isNotEmpty) {
      buf.writeln('\n[Routines]');
      for (final r in routines) {
        buf.writeln('• ${r.title} (${r.repeatRule.summary})');
      }
    }
    return buf.toString();
  }
}
