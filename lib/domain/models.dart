import 'dart:convert';

import 'package:material_ui/material_ui.dart';

enum DailyEnergyLevel {
  high('high', 'High Focus', 'Full pace & deep work'),
  steady('steady', 'Steady', 'Balanced daily rhythm'),
  gentle('gentle', 'Gentle Day', 'Soft pace · streaks protected');

  const DailyEnergyLevel(this.key, this.label, this.subtitle);
  final String key;
  final String label;
  final String subtitle;

  static DailyEnergyLevel? fromKey(String? key) {
    if (key == null || key.isEmpty) return null;
    for (final e in DailyEnergyLevel.values) {
      if (e.key == key) return e;
    }
    return null;
  }
}

enum ItemTag {
  work('work', 'Work'),
  study('study', 'Study'),
  personal('personal', 'Personal'),
  health('health', 'Health');

  const ItemTag(this.key, this.label);
  final String key;
  final String label;

  static ItemTag? fromKey(String? key) {
    if (key == null || key.isEmpty) return null;
    for (final t in ItemTag.values) {
      if (t.key == key) return t;
    }
    return null;
  }
}

enum FocusMediaPlatform {
  youtube('youtube', 'YouTube'),
  spotify('spotify', 'Spotify'),
  soundcloud('soundcloud', 'SoundCloud'),
  stream('stream', 'Direct Stream'),
  local('local', 'Local Audio');

  const FocusMediaPlatform(this.key, this.label);
  final String key;
  final String label;

  static FocusMediaPlatform fromKey(String? key) =>
      FocusMediaPlatform.values.firstWhere(
        (e) => e.key == key,
        orElse: () => FocusMediaPlatform.stream,
      );
}

@immutable
class FocusMediaLink {
  const FocusMediaLink({
    required this.id,
    required this.title,
    required this.url,
    required this.platform,
    this.subtitle = '',
  });

  final String id;
  final String title;
  final String url;
  final FocusMediaPlatform platform;
  final String subtitle;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'url': url,
        'platform': platform.key,
        'subtitle': subtitle,
      };

  factory FocusMediaLink.fromJson(Map<String, dynamic> json) => FocusMediaLink(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? 'Saved Audio',
        url: json['url'] as String? ?? '',
        platform: FocusMediaPlatform.fromKey(json['platform'] as String?),
        subtitle: json['subtitle'] as String? ?? '',
      );
}

enum ItemType {
  schedule('schedule', 'Schedule'),
  deadline('deadline', 'Deadline'),
  routine('routine', 'Routine');

  const ItemType(this.key, this.label);
  final String key;
  final String label;

  static ItemType fromKey(String key) => ItemType.values.firstWhere(
        (e) => e.key == key,
        orElse: () => ItemType.schedule,
      );
}

enum ItemPriority {
  low(0, 'Low'),
  medium(1, 'Medium'),
  high(2, 'High'),
  urgent(3, 'Urgent');

  const ItemPriority(this.value, this.label);
  final int value;
  final String label;

  static ItemPriority fromValue(int value) => ItemPriority.values.firstWhere(
        (e) => e.value == value,
        orElse: () => ItemPriority.medium,
      );
}

enum ItemStatus {
  active('active'),
  done('done'),
  archived('archived');

  const ItemStatus(this.key);
  final String key;

  static ItemStatus fromKey(String key) => ItemStatus.values.firstWhere(
        (e) => e.key == key,
        orElse: () => ItemStatus.active,
      );
}

enum RepeatFrequency {
  none('none', 'Once'),
  daily('daily', 'Every day'),
  weekdays('weekdays', 'Weekdays'),
  weekly('weekly', 'Weekly'),
  biweekly('biweekly', 'Alternating weeks'),
  monthly('monthly', 'Monthly'),
  yearly('yearly', 'Yearly'),
  nthWeekday('nthWeekday', 'Nth weekday'),
  timesPerWeek('timesPerWeek', 'X times / wk'),
  custom('custom', 'Custom days');

  const RepeatFrequency(this.key, this.label);
  final String key;
  final String label;

  static RepeatFrequency fromKey(String? key) =>
      RepeatFrequency.values.firstWhere(
        (e) => e.key == key,
        orElse: () => RepeatFrequency.none,
      );
}

@immutable
class RepeatRule {
  const RepeatRule({
    this.frequency = RepeatFrequency.none,
    this.interval = 1,
    this.weekdays = const [],
    this.endDate,
    this.count,
    this.nthWeek,
    this.timesPerWeek,
    this.exceptionDates = const [],
  });

  final RepeatFrequency frequency;
  final int interval; // e.g. 2 for alternating weeks
  final List<int> weekdays; // DateTime.monday (1) .. DateTime.sunday (7)
  final DateTime? endDate;
  final int? count; // Optional max occurrence count (e.g. repeat 10 times)
  final int? nthWeek; // 1..4 or -1 (last weekday of month)
  final int? timesPerWeek; // 1..7 flexible weekly quota for routines
  final List<String> exceptionDates; // YYYY-MM-DD skipped single occurrences

  bool get isRepeating => frequency != RepeatFrequency.none;

  RepeatRule copyWith({
    RepeatFrequency? frequency,
    int? interval,
    List<int>? weekdays,
    DateTime? endDate,
    bool clearEndDate = false,
    int? count,
    bool clearCount = false,
    int? nthWeek,
    int? timesPerWeek,
    List<String>? exceptionDates,
  }) =>
      RepeatRule(
        frequency: frequency ?? this.frequency,
        interval: interval ?? this.interval,
        weekdays: weekdays ?? this.weekdays,
        endDate: clearEndDate ? null : (endDate ?? this.endDate),
        count: clearCount ? null : (count ?? this.count),
        nthWeek: nthWeek ?? this.nthWeek,
        timesPerWeek: timesPerWeek ?? this.timesPerWeek,
        exceptionDates: exceptionDates ?? this.exceptionDates,
      );

  String get summary {
    String base;
    switch (frequency) {
      case RepeatFrequency.none:
        return 'One-time';
      case RepeatFrequency.daily:
        base = interval <= 1 ? 'Daily' : 'Every $interval days';
      case RepeatFrequency.weekdays:
        base = 'Mon–Fri';
      case RepeatFrequency.weekly:
        base = _weekdayLabel(interval > 1 ? 'Every $interval wks' : 'Weekly');
      case RepeatFrequency.biweekly:
        base = _weekdayLabel('Every 2 weeks');
      case RepeatFrequency.monthly:
        base = interval <= 1 ? 'Monthly' : 'Every $interval mos';
      case RepeatFrequency.yearly:
        base = interval <= 1 ? 'Yearly' : 'Every $interval yrs';
      case RepeatFrequency.nthWeekday:
        final ord = switch (nthWeek ?? 1) {
          1 => '1st',
          2 => '2nd',
          3 => '3rd',
          4 => '4th',
          _ => 'Last',
        };
        const names = {
          1: 'Mon',
          2: 'Tue',
          3: 'Wed',
          4: 'Thu',
          5: 'Fri',
          6: 'Sat',
          7: 'Sun',
        };
        final wd = weekdays.isNotEmpty ? (names[weekdays.first] ?? 'day') : 'day';
        base = '$ord $wd monthly';
      case RepeatFrequency.timesPerWeek:
        base = '${(timesPerWeek ?? 3).clamp(1, 7)}× / week';
      case RepeatFrequency.custom:
        base = _weekdayLabel(
          interval > 1 ? 'Every $interval wks' : 'Custom',
        );
    }
    if (count != null && count! > 0) {
      return '$base · ${count!}×';
    }
    return base;
  }

  String _weekdayLabel(String prefix) {
    if (weekdays.isEmpty) return prefix;
    const names = {
      1: 'Mon',
      2: 'Tue',
      3: 'Wed',
      4: 'Thu',
      5: 'Fri',
      6: 'Sat',
      7: 'Sun',
    };
    final sorted = [...weekdays]..sort();
    final joined = sorted.map((d) => names[d] ?? '').join(', ');
    return '$prefix ($joined)';
  }

  Map<String, dynamic> toJson() => {
        'frequency': frequency.key,
        'interval': interval,
        'weekdays': weekdays,
        if (endDate != null) 'endDate': endDate!.toIso8601String(),
        if (count != null) 'count': count,
        if (nthWeek != null) 'nthWeek': nthWeek,
        if (timesPerWeek != null) 'timesPerWeek': timesPerWeek,
        if (exceptionDates.isNotEmpty) 'exceptionDates': exceptionDates,
      };

  factory RepeatRule.fromJson(Map<String, dynamic> json) {
    final freq = RepeatFrequency.fromKey(json['frequency'] as String?);
    final rawInterval = (json['interval'] as num?)?.toInt();
    final effectiveInterval =
        rawInterval ?? (freq == RepeatFrequency.biweekly ? 2 : 1);
    final rawDays = (json['weekdays'] as List<dynamic>? ?? [])
        .map((e) => (e as num).toInt())
        .where((d) => d >= 1 && d <= 7)
        .toList();
    final rawEx = (json['exceptionDates'] as List<dynamic>? ?? [])
        .map((e) => e.toString())
        .where((s) => s.isNotEmpty)
        .toList();
    return RepeatRule(
      frequency: freq,
      interval: effectiveInterval < 1 ? 1 : effectiveInterval,
      weekdays: rawDays,
      endDate: json['endDate'] != null
          ? DateTime.tryParse(json['endDate'] as String)
          : null,
      count: (json['count'] as num?)?.toInt(),
      nthWeek: (json['nthWeek'] as num?)?.toInt(),
      timesPerWeek: (json['timesPerWeek'] as num?)?.toInt(),
      exceptionDates: rawEx,
    );
  }

  static RepeatRule decode(String raw) {
    if (raw.trim().isEmpty || raw.trim() == '{}') return const RepeatRule();
    try {
      return RepeatRule.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const RepeatRule();
    }
  }

  String encode() => jsonEncode(toJson());
}

@immutable
class Subtask {
  const Subtask({
    required this.id,
    required this.title,
    this.done = false,
  });

  final String id;
  final String title;
  final bool done;

  Subtask copyWith({String? title, bool? done}) => Subtask(
        id: id,
        title: title ?? this.title,
        done: done ?? this.done,
      );

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'done': done};

  factory Subtask.fromJson(Map<String, dynamic> json) => Subtask(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        done: json['done'] as bool? ?? false,
      );
}

@immutable
class RoutineStep {
  const RoutineStep({
    required this.id,
    required this.title,
    required this.durationSeconds,
  });

  final String id;
  final String title;
  final int durationSeconds;

  String get formattedDuration {
    final mins = durationSeconds ~/ 60;
    final secs = durationSeconds % 60;
    if (mins == 0) return '${secs}s';
    if (secs == 0) return '${mins}m';
    return '${mins}m ${secs}s';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'durationSeconds': durationSeconds,
      };

  factory RoutineStep.fromJson(Map<String, dynamic> json) => RoutineStep(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 60,
      );
}

@immutable
class ItemLink {
  const ItemLink({required this.label, required this.url});

  final String label;
  final String url;

  Map<String, dynamic> toJson() => {'label': label, 'url': url};

  factory ItemLink.fromJson(Map<String, dynamic> json) => ItemLink(
        label: json['label'] as String? ?? '',
        url: json['url'] as String? ?? '',
      );
}

@immutable
class ItemAttachment {
  const ItemAttachment({
    required this.name,
    required this.path,
    this.mimeType = 'application/octet-stream',
  });

  final String name;
  final String path;
  final String mimeType;

  Map<String, dynamic> toJson() => {
        'name': name,
        'path': path,
        'mimeType': mimeType,
      };

  factory ItemAttachment.fromJson(Map<String, dynamic> json) => ItemAttachment(
        name: json['name'] as String? ?? 'Attachment',
        path: json['path'] as String? ?? '',
        mimeType: json['mimeType'] as String? ?? 'application/octet-stream',
      );
}

@immutable
class LocationReminder {
  const LocationReminder({
    required this.label,
    required this.lat,
    required this.lng,
    this.radiusMeters = 200,
    this.triggerOnEnter = true,
  });

  final String label;
  final double lat;
  final double lng;
  final double radiusMeters;
  final bool triggerOnEnter;

  Map<String, dynamic> toJson() => {
        'label': label,
        'lat': lat,
        'lng': lng,
        'radiusMeters': radiusMeters,
        'triggerOnEnter': triggerOnEnter,
      };

  factory LocationReminder.fromJson(Map<String, dynamic> json) =>
      LocationReminder(
        label: json['label'] as String? ?? 'Saved Place',
        lat: (json['lat'] as num?)?.toDouble() ?? 0,
        lng: (json['lng'] as num?)?.toDouble() ?? 0,
        radiusMeters: (json['radiusMeters'] as num?)?.toDouble() ?? 200,
        triggerOnEnter: json['triggerOnEnter'] as bool? ?? true,
      );
}

@immutable
class TempoItemModel {
  const TempoItemModel({
    required this.id,
    required this.type,
    required this.title,
    this.notes = '',
    this.startAt,
    this.endAt,
    this.dueAt,
    this.startByAt,
    this.repeatRule = const RepeatRule(),
    this.priority = ItemPriority.medium,
    this.status = ItemStatus.active,
    this.snoozedUntil,
    this.subtasks = const [],
    this.routineSteps = const [],
    this.links = const [],
    this.attachments = const [],
    this.locationReminder,
    this.externalCalendarId,
    this.isAllDay = false,
    this.reminderOffsetsMinutes,
    this.tag,
    this.bufferMinutes = 0,
    this.targetCount = 1,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final ItemType type;
  final String title;
  final String notes;
  final DateTime? startAt;
  final DateTime? endAt;
  final DateTime? dueAt;
  final DateTime? startByAt;
  final RepeatRule repeatRule;
  final ItemPriority priority;
  final ItemStatus status;
  final DateTime? snoozedUntil;
  final List<Subtask> subtasks;
  final List<RoutineStep> routineSteps;
  final List<ItemLink> links;
  final List<ItemAttachment> attachments;
  final LocationReminder? locationReminder;
  final String? externalCalendarId;

  /// All-day schedule/event (no specific clock hour).
  final bool isAllDay;

  /// Per-item reminder offsets in minutes before start/due.
  /// `null` = smart defaults, `[]` = muted/silent, `[120, 15, 0]` = custom multi-alerts.
  final List<int>? reminderOffsetsMinutes;

  /// Lightweight ceramic lens tag (`work`, `study`, `personal`, `health`).
  final String? tag;

  /// Optional prep/travel transition buffer in minutes (0, 10, 15).
  final int bufferMinutes;

  /// Target daily count for Quantity Routines (1 = binary, >1 = e.g. 8 glasses).
  final int targetCount;

  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;
  bool get isDone => status == ItemStatus.done;
  bool get isMuted =>
      reminderOffsetsMinutes != null && reminderOffsetsMinutes!.isEmpty;
  bool get isQuantityRoutine => type == ItemType.routine && targetCount > 1;

  /// Undated Brain Dump Inbox item (captured quickly without a date/time yet).
  bool get isInbox =>
      !isDeleted &&
      status == ItemStatus.active &&
      type != ItemType.routine &&
      startAt == null &&
      dueAt == null;

  /// Items anchored at 17:00 or later belong to the quiet "This Evening" fold.
  bool get isEveningItem {
    if (isAllDay) return false;
    final t = primaryTime;
    return t != null && t.hour >= 17;
  }

  double get subtaskProgress {
    if (subtasks.isEmpty) return isDone ? 1.0 : 0.0;
    final completed = subtasks.where((s) => s.done).length;
    return completed / subtasks.length;
  }

  int get totalRoutineSeconds =>
      routineSteps.fold<int>(0, (sum, step) => sum + step.durationSeconds);

  bool isSnoozedAt(DateTime now) =>
      snoozedUntil != null && snoozedUntil!.isAfter(now);

  DateTime? get primaryTime => type == ItemType.deadline ? dueAt : startAt;

  TempoItemModel copyWith({
    ItemType? type,
    String? title,
    String? notes,
    DateTime? startAt,
    bool clearStartAt = false,
    DateTime? endAt,
    bool clearEndAt = false,
    DateTime? dueAt,
    bool clearDueAt = false,
    DateTime? startByAt,
    bool clearStartByAt = false,
    RepeatRule? repeatRule,
    ItemPriority? priority,
    ItemStatus? status,
    DateTime? snoozedUntil,
    bool clearSnoozedUntil = false,
    List<Subtask>? subtasks,
    List<RoutineStep>? routineSteps,
    List<ItemLink>? links,
    List<ItemAttachment>? attachments,
    LocationReminder? locationReminder,
    bool clearLocationReminder = false,
    String? externalCalendarId,
    bool? isAllDay,
    List<int>? reminderOffsetsMinutes,
    bool clearReminderOffsets = false,
    String? tag,
    bool clearTag = false,
    int? bufferMinutes,
    int? targetCount,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return TempoItemModel(
      id: id,
      type: type ?? this.type,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      startAt: clearStartAt ? null : (startAt ?? this.startAt),
      endAt: clearEndAt ? null : (endAt ?? this.endAt),
      dueAt: clearDueAt ? null : (dueAt ?? this.dueAt),
      startByAt: clearStartByAt ? null : (startByAt ?? this.startByAt),
      repeatRule: repeatRule ?? this.repeatRule,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      snoozedUntil:
          clearSnoozedUntil ? null : (snoozedUntil ?? this.snoozedUntil),
      subtasks: subtasks ?? this.subtasks,
      routineSteps: routineSteps ?? this.routineSteps,
      links: links ?? this.links,
      attachments: attachments ?? this.attachments,
      locationReminder: clearLocationReminder
          ? null
          : (locationReminder ?? this.locationReminder),
      externalCalendarId: externalCalendarId ?? this.externalCalendarId,
      isAllDay: isAllDay ?? this.isAllDay,
      reminderOffsetsMinutes: clearReminderOffsets
          ? null
          : (reminderOffsetsMinutes ?? this.reminderOffsetsMinutes),
      tag: clearTag ? null : (tag ?? this.tag),
      bufferMinutes: bufferMinutes ?? this.bufferMinutes,
      targetCount: targetCount ?? this.targetCount,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  /// Packs optional v2 metadata inside the existing `repeatRuleJson` column so
  /// existing SQLite/WASM databases upgrade with zero schema migrations.
  String encodeRepeatRuleWithMeta() {
    final map = repeatRule.toJson();
    final meta = <String, dynamic>{};
    if (isAllDay) meta['allDay'] = true;
    if (reminderOffsetsMinutes != null) {
      meta['rem'] = reminderOffsetsMinutes;
    }
    if (tag != null && tag!.isNotEmpty) meta['tag'] = tag;
    if (bufferMinutes > 0) meta['buf'] = bufferMinutes;
    if (targetCount > 1) meta['target'] = targetCount;
    if (meta.isNotEmpty) map['_meta'] = meta;
    return jsonEncode(map);
  }

  static ({
    RepeatRule rule,
    bool isAllDay,
    List<int>? reminderOffsetsMinutes,
    String? tag,
    int bufferMinutes,
    int targetCount,
  }) decodeRepeatRuleWithMeta(String raw) {
    if (raw.trim().isEmpty || raw.trim() == '{}') {
      return (
        rule: const RepeatRule(),
        isAllDay: false,
        reminderOffsetsMinutes: null,
        tag: null,
        bufferMinutes: 0,
        targetCount: 1,
      );
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final rule = RepeatRule.fromJson(map);
      final meta = map['_meta'] is Map
          ? Map<String, dynamic>.from(map['_meta'] as Map)
          : const <String, dynamic>{};
      final rawRem = meta['rem'];
      final rem = rawRem is List
          ? rawRem.map((e) => (e as num).toInt()).toList()
          : null;
      return (
        rule: rule,
        isAllDay: meta['allDay'] as bool? ?? false,
        reminderOffsetsMinutes: rem,
        tag: meta['tag'] as String?,
        bufferMinutes: ((meta['buf'] as num?)?.toInt() ?? 0).clamp(0, 120),
        targetCount: ((meta['target'] as num?)?.toInt() ?? 1).clamp(1, 99),
      );
    } catch (_) {
      return (
        rule: const RepeatRule(),
        isAllDay: false,
        reminderOffsetsMinutes: null,
        tag: null,
        bufferMinutes: 0,
        targetCount: 1,
      );
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.key,
        'title': title,
        'notes': notes,
        'startAt': startAt?.toIso8601String(),
        'endAt': endAt?.toIso8601String(),
        'dueAt': dueAt?.toIso8601String(),
        'startByAt': startByAt?.toIso8601String(),
        'repeatRule': repeatRule.toJson(),
        'priority': priority.value,
        'status': status.key,
        'snoozedUntil': snoozedUntil?.toIso8601String(),
        'subtasks': subtasks.map((e) => e.toJson()).toList(),
        'routineSteps': routineSteps.map((e) => e.toJson()).toList(),
        'links': links.map((e) => e.toJson()).toList(),
        'attachments': attachments.map((e) => e.toJson()).toList(),
        'locationReminder': locationReminder?.toJson(),
        'externalCalendarId': externalCalendarId,
        if (isAllDay) 'isAllDay': true,
        if (reminderOffsetsMinutes != null)
          'reminderOffsetsMinutes': reminderOffsetsMinutes,
        if (tag != null) 'tag': tag,
        if (bufferMinutes > 0) 'bufferMinutes': bufferMinutes,
        if (targetCount > 1) 'targetCount': targetCount,
        'updatedAt': updatedAt.toIso8601String(),
        'deletedAt': deletedAt?.toIso8601String(),
      };

  factory TempoItemModel.fromJson(Map<String, dynamic> json) {
    final repeatRaw = json['repeatRule'];
    RepeatRule rule;
    bool metaAllDay = false;
    List<int>? metaRem;
    String? metaTag;
    int metaBuf = 0;
    int metaTarget = 1;

    if (repeatRaw is Map<String, dynamic>) {
      rule = RepeatRule.fromJson(repeatRaw);
    } else if (repeatRaw is String) {
      final decoded = decodeRepeatRuleWithMeta(repeatRaw);
      rule = decoded.rule;
      metaAllDay = decoded.isAllDay;
      metaRem = decoded.reminderOffsetsMinutes;
      metaTag = decoded.tag;
      metaBuf = decoded.bufferMinutes;
      metaTarget = decoded.targetCount;
    } else {
      rule = const RepeatRule();
    }

    final rawRem = json['reminderOffsetsMinutes'];
    final rem = rawRem is List
        ? rawRem.map((e) => (e as num).toInt()).toList()
        : metaRem;

    return TempoItemModel(
      id: json['id'] as String,
      type: ItemType.fromKey(json['type'] as String? ?? 'schedule'),
      title: json['title'] as String? ?? 'Untitled',
      notes: json['notes'] as String? ?? '',
      startAt: json['startAt'] != null
          ? DateTime.tryParse(json['startAt'] as String)
          : null,
      endAt: json['endAt'] != null
          ? DateTime.tryParse(json['endAt'] as String)
          : null,
      dueAt: json['dueAt'] != null
          ? DateTime.tryParse(json['dueAt'] as String)
          : null,
      startByAt: json['startByAt'] != null
          ? DateTime.tryParse(json['startByAt'] as String)
          : null,
      repeatRule: rule,
      priority: ItemPriority.fromValue((json['priority'] as num?)?.toInt() ?? 1),
      status: ItemStatus.fromKey(json['status'] as String? ?? 'active'),
      snoozedUntil: json['snoozedUntil'] != null
          ? DateTime.tryParse(json['snoozedUntil'] as String)
          : null,
      subtasks: (json['subtasks'] as List<dynamic>? ?? [])
          .map((e) => Subtask.fromJson(e as Map<String, dynamic>))
          .toList(),
      routineSteps: (json['routineSteps'] as List<dynamic>? ?? [])
          .map((e) => RoutineStep.fromJson(e as Map<String, dynamic>))
          .toList(),
      links: (json['links'] as List<dynamic>? ?? [])
          .map((e) => ItemLink.fromJson(e as Map<String, dynamic>))
          .toList(),
      attachments: (json['attachments'] as List<dynamic>? ?? [])
          .map((e) => ItemAttachment.fromJson(e as Map<String, dynamic>))
          .toList(),
      locationReminder: json['locationReminder'] != null
          ? LocationReminder.fromJson(
              json['locationReminder'] as Map<String, dynamic>,
            )
          : null,
      externalCalendarId: json['externalCalendarId'] as String?,
      isAllDay: json['isAllDay'] as bool? ?? metaAllDay,
      reminderOffsetsMinutes: rem,
      tag: json['tag'] as String? ?? metaTag,
      bufferMinutes:
          ((json['bufferMinutes'] as num?)?.toInt() ?? metaBuf).clamp(0, 120),
      targetCount:
          ((json['targetCount'] as num?)?.toInt() ?? metaTarget).clamp(1, 99),
      updatedAt: json['updatedAt'] != null
          ? (DateTime.tryParse(json['updatedAt'] as String) ?? DateTime.now())
          : DateTime.now(),
      deletedAt: json['deletedAt'] != null
          ? DateTime.tryParse(json['deletedAt'] as String)
          : null,
    );
  }
}

enum CompletionState {
  done('done'),
  skipped('skipped'),
  removed('removed'); // Sync-safe deletion tombstone (prevents zombie re-checks)

  const CompletionState(this.key);
  final String key;

  static CompletionState fromKey(String key) {
    if (key == 'skipped') return CompletionState.skipped;
    if (key == 'removed') return CompletionState.removed;
    return CompletionState.done;
  }
}

@immutable
class CompletionRecord {
  const CompletionRecord({
    required this.id,
    required this.itemId,
    required this.dateKey,
    required this.state,
    required this.completedAt,
    required this.updatedAt,
  });

  final String id;
  final String itemId;
  final String dateKey; // YYYY-MM-DD local calendar day
  final CompletionState state;
  final DateTime completedAt;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'itemId': itemId,
        'dateKey': dateKey,
        'state': state.key,
        'completedAt': completedAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory CompletionRecord.fromJson(Map<String, dynamic> json) =>
      CompletionRecord(
        id: json['id'] as String,
        itemId: json['itemId'] as String,
        dateKey: json['dateKey'] as String,
        state: CompletionState.fromKey(json['state'] as String? ?? 'done'),
        completedAt: DateTime.tryParse(json['completedAt'] as String? ?? '') ??
            DateTime.now(),
        updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
            DateTime.now(),
      );
}

@immutable
class ReminderRecord {
  const ReminderRecord({
    required this.id,
    required this.itemId,
    required this.fireAt,
    required this.notificationId,
    required this.kind,
  });

  final String id;
  final String itemId;
  final DateTime fireAt;
  final int notificationId;
  final String kind;
}

@immutable
class TemplateModel {
  const TemplateModel({
    required this.id,
    required this.name,
    required this.itemType,
    required this.payload,
    required this.createdAt,
  });

  final String id;
  final String name;
  final ItemType itemType;
  final Map<String, dynamic> payload;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'itemType': itemType.key,
        'payload': payload,
        'createdAt': createdAt.toIso8601String(),
      };

  factory TemplateModel.fromJson(Map<String, dynamic> json) => TemplateModel(
        id: json['id'] as String,
        name: json['name'] as String,
        itemType: ItemType.fromKey(json['itemType'] as String? ?? 'schedule'),
        payload: Map<String, dynamic>.from(
          json['payload'] as Map<dynamic, dynamic>? ?? {},
        ),
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.now(),
      );
}

@immutable
class FocusSessionModel {
  const FocusSessionModel({
    required this.id,
    this.itemId,
    required this.startedAt,
    required this.durationMinutes,
    required this.completed,
  });

  final String id;
  final String? itemId;
  final DateTime startedAt;
  final int durationMinutes;
  final bool completed;

  Map<String, dynamic> toJson() => {
        'id': id,
        'itemId': itemId,
        'startedAt': startedAt.toIso8601String(),
        'durationMinutes': durationMinutes,
        'completed': completed,
      };

  factory FocusSessionModel.fromJson(Map<String, dynamic> json) =>
      FocusSessionModel(
        id: json['id'] as String,
        itemId: json['itemId'] as String?,
        startedAt: DateTime.tryParse(json['startedAt'] as String? ?? '') ??
            DateTime.now(),
        durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 25,
        completed: json['completed'] as bool? ?? true,
      );
}

@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.light,
    this.themePreset = 'candySky',
    this.holidayMode = false,
    this.holidayStart,
    this.holidayEnd,
    this.quietHoursEnabled = true,
    this.quietStartMinutes = 22 * 60,
    this.quietEndMinutes = 7 * 60,
    this.morningSummaryEnabled = true,
    this.morningSummaryMinutes = 8 * 60,
    this.eveningSummaryEnabled = true,
    this.eveningSummaryMinutes = 20 * 60,
    this.notificationSound = 'default',
    this.scheduleReminderLeadMinutes = 10,
    this.pomodoroWorkMinutes = 25,
    this.pomodoroBreakMinutes = 5,
    this.supabaseUrl = '',
    this.supabaseAnonKey = '',
    this.supabaseWorkspaceKey = 'personal',
    this.supabaseAccessToken = '',
    this.googleCalendarToken = '',
    this.googleClientId = '',
    this.ocrApiEndpoint = '',
    this.ocrApiKey = '',
    this.audioServerUrl = '',
    this.audioServerToken = '',
    this.lastSyncedAt,
    this.phoneFrameOnWeb = true,
    this.soundEffectsEnabled = true,
    this.showSampleBanner = false,
    this.dailyEnergyKey = '',
    this.dailyEnergyDateKey = '',
    this.eveningShutdownDateKey = '',
    this.morningPlanDateKey = '',
    this.focusSoundscape = 'off',
    this.ambientVolume = 0.55,
    this.dailyCapacityMinutes = 360,
    this.hapticPulseEnabled = true,
    this.selectedRadioStationId = '',
    this.savedFocusLinks = const [],
    this.dailyEnergyHistory = const {},
    this.routineProgressCounts = const {},
  });

  final ThemeMode themeMode;
  final String themePreset;
  final bool holidayMode;
  final DateTime? holidayStart;
  final DateTime? holidayEnd;
  final bool quietHoursEnabled;
  final int quietStartMinutes;
  final int quietEndMinutes;
  final bool morningSummaryEnabled;
  final int morningSummaryMinutes;
  final bool eveningSummaryEnabled;
  final int eveningSummaryMinutes;
  final String notificationSound;
  final int scheduleReminderLeadMinutes;
  final int pomodoroWorkMinutes;
  final int pomodoroBreakMinutes;
  final String supabaseUrl;
  final String supabaseAnonKey;
  final String supabaseWorkspaceKey;
  final String supabaseAccessToken;
  final String googleCalendarToken;
  final String googleClientId;
  final String ocrApiEndpoint;
  final String ocrApiKey;
  final String audioServerUrl;
  final String audioServerToken;
  final DateTime? lastSyncedAt;
  final bool phoneFrameOnWeb;
  final bool soundEffectsEnabled;
  final bool showSampleBanner;
  final String dailyEnergyKey;
  final String dailyEnergyDateKey;
  final String eveningShutdownDateKey;
  final String morningPlanDateKey;
  final String focusSoundscape;
  final double ambientVolume;
  final int dailyCapacityMinutes;
  final bool hapticPulseEnabled;
  final String selectedRadioStationId;
  final List<FocusMediaLink> savedFocusLinks;
  final Map<String, String> dailyEnergyHistory;
  final Map<String, int> routineProgressCounts;

  DailyEnergyLevel? energyForDateKey(String todayKey) {
    if (dailyEnergyHistory.containsKey(todayKey)) {
      return DailyEnergyLevel.fromKey(dailyEnergyHistory[todayKey]);
    }
    if (dailyEnergyDateKey != todayKey) return null;
    return DailyEnergyLevel.fromKey(dailyEnergyKey);
  }

  bool isGentleDayFor(String todayKey) =>
      energyForDateKey(todayKey) == DailyEnergyLevel.gentle;

  bool hasShutdownFor(String todayKey) => eveningShutdownDateKey == todayKey;
  bool hasMorningPlanFor(String todayKey) => morningPlanDateKey == todayKey;

  bool get hasSupabaseConfig =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  bool get hasGoogleCalendarConfig => googleCalendarToken.trim().isNotEmpty;

  bool get hasAudioServerConfig => audioServerUrl.trim().isNotEmpty;

  AppSettings copyWith({
    ThemeMode? themeMode,
    String? themePreset,
    bool? holidayMode,
    DateTime? holidayStart,
    bool clearHolidayStart = false,
    DateTime? holidayEnd,
    bool clearHolidayEnd = false,
    bool? quietHoursEnabled,
    int? quietStartMinutes,
    int? quietEndMinutes,
    bool? morningSummaryEnabled,
    int? morningSummaryMinutes,
    bool? eveningSummaryEnabled,
    int? eveningSummaryMinutes,
    String? notificationSound,
    int? scheduleReminderLeadMinutes,
    int? pomodoroWorkMinutes,
    int? pomodoroBreakMinutes,
    String? supabaseUrl,
    String? supabaseAnonKey,
    String? supabaseWorkspaceKey,
    String? supabaseAccessToken,
    String? googleCalendarToken,
    String? googleClientId,
    String? ocrApiEndpoint,
    String? ocrApiKey,
    String? audioServerUrl,
    String? audioServerToken,
    DateTime? lastSyncedAt,
    bool? phoneFrameOnWeb,
    bool? soundEffectsEnabled,
    bool? showSampleBanner,
    String? dailyEnergyKey,
    String? dailyEnergyDateKey,
    String? eveningShutdownDateKey,
    String? morningPlanDateKey,
    String? focusSoundscape,
    double? ambientVolume,
    int? dailyCapacityMinutes,
    bool? hapticPulseEnabled,
    String? selectedRadioStationId,
    List<FocusMediaLink>? savedFocusLinks,
    Map<String, String>? dailyEnergyHistory,
    Map<String, int>? routineProgressCounts,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      themePreset: themePreset ?? this.themePreset,
      holidayMode: holidayMode ?? this.holidayMode,
      holidayStart:
          clearHolidayStart ? null : (holidayStart ?? this.holidayStart),
      holidayEnd: clearHolidayEnd ? null : (holidayEnd ?? this.holidayEnd),
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietStartMinutes: quietStartMinutes ?? this.quietStartMinutes,
      quietEndMinutes: quietEndMinutes ?? this.quietEndMinutes,
      morningSummaryEnabled:
          morningSummaryEnabled ?? this.morningSummaryEnabled,
      morningSummaryMinutes:
          morningSummaryMinutes ?? this.morningSummaryMinutes,
      eveningSummaryEnabled:
          eveningSummaryEnabled ?? this.eveningSummaryEnabled,
      eveningSummaryMinutes:
          eveningSummaryMinutes ?? this.eveningSummaryMinutes,
      notificationSound: notificationSound ?? this.notificationSound,
      scheduleReminderLeadMinutes:
          scheduleReminderLeadMinutes ?? this.scheduleReminderLeadMinutes,
      pomodoroWorkMinutes: pomodoroWorkMinutes ?? this.pomodoroWorkMinutes,
      pomodoroBreakMinutes: pomodoroBreakMinutes ?? this.pomodoroBreakMinutes,
      supabaseUrl: supabaseUrl ?? this.supabaseUrl,
      supabaseAnonKey: supabaseAnonKey ?? this.supabaseAnonKey,
      supabaseWorkspaceKey: supabaseWorkspaceKey ?? this.supabaseWorkspaceKey,
      supabaseAccessToken: supabaseAccessToken ?? this.supabaseAccessToken,
      googleCalendarToken: googleCalendarToken ?? this.googleCalendarToken,
      googleClientId: googleClientId ?? this.googleClientId,
      ocrApiEndpoint: ocrApiEndpoint ?? this.ocrApiEndpoint,
      ocrApiKey: ocrApiKey ?? this.ocrApiKey,
      audioServerUrl: audioServerUrl ?? this.audioServerUrl,
      audioServerToken: audioServerToken ?? this.audioServerToken,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      phoneFrameOnWeb: phoneFrameOnWeb ?? this.phoneFrameOnWeb,
      soundEffectsEnabled: soundEffectsEnabled ?? this.soundEffectsEnabled,
      showSampleBanner: showSampleBanner ?? this.showSampleBanner,
      dailyEnergyKey: dailyEnergyKey ?? this.dailyEnergyKey,
      dailyEnergyDateKey: dailyEnergyDateKey ?? this.dailyEnergyDateKey,
      eveningShutdownDateKey:
          eveningShutdownDateKey ?? this.eveningShutdownDateKey,
      morningPlanDateKey: morningPlanDateKey ?? this.morningPlanDateKey,
      focusSoundscape: focusSoundscape ?? this.focusSoundscape,
      ambientVolume: ambientVolume ?? this.ambientVolume,
      dailyCapacityMinutes: dailyCapacityMinutes ?? this.dailyCapacityMinutes,
      hapticPulseEnabled: hapticPulseEnabled ?? this.hapticPulseEnabled,
      selectedRadioStationId:
          selectedRadioStationId ?? this.selectedRadioStationId,
      savedFocusLinks: savedFocusLinks ?? this.savedFocusLinks,
      dailyEnergyHistory: dailyEnergyHistory ?? this.dailyEnergyHistory,
      routineProgressCounts:
          routineProgressCounts ?? this.routineProgressCounts,
    );
  }

  /// Safe serialization for backups & cloud share snapshots — strips ALL
  /// API keys, OAuth tokens, and private backend endpoints so secrets never leak.
  Map<String, dynamic> toSafeBackupJson() => {
        'themeMode': themeMode.name,
        'themePreset': themePreset,
        'holidayMode': holidayMode,
        'holidayStart': holidayStart?.toIso8601String(),
        'holidayEnd': holidayEnd?.toIso8601String(),
        'quietHoursEnabled': quietHoursEnabled,
        'quietStartMinutes': quietStartMinutes,
        'quietEndMinutes': quietEndMinutes,
        'morningSummaryEnabled': morningSummaryEnabled,
        'morningSummaryMinutes': morningSummaryMinutes,
        'eveningSummaryEnabled': eveningSummaryEnabled,
        'eveningSummaryMinutes': eveningSummaryMinutes,
        'notificationSound': notificationSound,
        'scheduleReminderLeadMinutes': scheduleReminderLeadMinutes,
        'pomodoroWorkMinutes': pomodoroWorkMinutes,
        'pomodoroBreakMinutes': pomodoroBreakMinutes,
        'phoneFrameOnWeb': phoneFrameOnWeb,
        'soundEffectsEnabled': soundEffectsEnabled,
        'focusSoundscape': focusSoundscape,
        'ambientVolume': ambientVolume,
        'dailyCapacityMinutes': dailyCapacityMinutes,
        'hapticPulseEnabled': hapticPulseEnabled,
        'selectedRadioStationId': selectedRadioStationId,
        'savedFocusLinks': savedFocusLinks.map((e) => e.toJson()).toList(),
      };

  Map<String, dynamic> toJson() => {
        ...toSafeBackupJson(),
        'supabaseUrl': supabaseUrl,
        'supabaseAnonKey': supabaseAnonKey,
        'supabaseWorkspaceKey': supabaseWorkspaceKey,
        'supabaseAccessToken': supabaseAccessToken,
        'googleCalendarToken': googleCalendarToken,
        'googleClientId': googleClientId,
        'ocrApiEndpoint': ocrApiEndpoint,
        'ocrApiKey': ocrApiKey,
        'audioServerUrl': audioServerUrl,
        'audioServerToken': audioServerToken,
        'lastSyncedAt': lastSyncedAt?.toIso8601String(),
        'showSampleBanner': showSampleBanner,
        'dailyEnergyKey': dailyEnergyKey,
        'dailyEnergyDateKey': dailyEnergyDateKey,
        'eveningShutdownDateKey': eveningShutdownDateKey,
        'morningPlanDateKey': morningPlanDateKey,
        'dailyEnergyHistory': dailyEnergyHistory,
        'routineProgressCounts': routineProgressCounts,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final tm = ThemeMode.values.firstWhere(
      (e) => e.name == json['themeMode'],
      orElse: () => ThemeMode.light,
    );
    final savedLinks = (json['savedFocusLinks'] as List<dynamic>? ?? [])
        .map((e) => FocusMediaLink.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final energyHist = <String, String>{};
    if (json['dailyEnergyHistory'] is Map) {
      (json['dailyEnergyHistory'] as Map).forEach((k, v) {
        if (k is String && v is String) energyHist[k] = v;
      });
    }
    final progCounts = <String, int>{};
    if (json['routineProgressCounts'] is Map) {
      (json['routineProgressCounts'] as Map).forEach((k, v) {
        if (k is String && v is num) progCounts[k] = v.toInt();
      });
    }
    return AppSettings(
      themeMode: tm,
      themePreset: json['themePreset'] as String? ?? 'candySky',
      holidayMode: json['holidayMode'] as bool? ?? false,
      holidayStart: json['holidayStart'] != null
          ? DateTime.tryParse(json['holidayStart'] as String)
          : null,
      holidayEnd: json['holidayEnd'] != null
          ? DateTime.tryParse(json['holidayEnd'] as String)
          : null,
      quietHoursEnabled: json['quietHoursEnabled'] as bool? ?? true,
      quietStartMinutes: (json['quietStartMinutes'] as num?)?.toInt() ?? 22 * 60,
      quietEndMinutes: (json['quietEndMinutes'] as num?)?.toInt() ?? 7 * 60,
      morningSummaryEnabled: json['morningSummaryEnabled'] as bool? ?? true,
      morningSummaryMinutes:
          (json['morningSummaryMinutes'] as num?)?.toInt() ?? 8 * 60,
      eveningSummaryEnabled: json['eveningSummaryEnabled'] as bool? ?? true,
      eveningSummaryMinutes:
          (json['eveningSummaryMinutes'] as num?)?.toInt() ?? 20 * 60,
      notificationSound: json['notificationSound'] as String? ?? 'default',
      scheduleReminderLeadMinutes:
          (json['scheduleReminderLeadMinutes'] as num?)?.toInt() ?? 10,
      pomodoroWorkMinutes: (json['pomodoroWorkMinutes'] as num?)?.toInt() ?? 25,
      pomodoroBreakMinutes: (json['pomodoroBreakMinutes'] as num?)?.toInt() ?? 5,
      supabaseUrl: json['supabaseUrl'] as String? ?? '',
      supabaseAnonKey: json['supabaseAnonKey'] as String? ?? '',
      supabaseWorkspaceKey:
          json['supabaseWorkspaceKey'] as String? ?? 'personal',
      supabaseAccessToken: json['supabaseAccessToken'] as String? ?? '',
      googleCalendarToken: json['googleCalendarToken'] as String? ?? '',
      googleClientId: json['googleClientId'] as String? ?? '',
      ocrApiEndpoint: json['ocrApiEndpoint'] as String? ?? '',
      ocrApiKey: json['ocrApiKey'] as String? ?? '',
      audioServerUrl: json['audioServerUrl'] as String? ?? '',
      audioServerToken: json['audioServerToken'] as String? ?? '',
      lastSyncedAt: json['lastSyncedAt'] != null
          ? DateTime.tryParse(json['lastSyncedAt'] as String)
          : null,
      phoneFrameOnWeb: json['phoneFrameOnWeb'] as bool? ?? true,
      soundEffectsEnabled: json['soundEffectsEnabled'] as bool? ?? true,
      showSampleBanner: json['showSampleBanner'] as bool? ?? false,
      dailyEnergyKey: json['dailyEnergyKey'] as String? ?? '',
      dailyEnergyDateKey: json['dailyEnergyDateKey'] as String? ?? '',
      eveningShutdownDateKey: json['eveningShutdownDateKey'] as String? ?? '',
      morningPlanDateKey: json['morningPlanDateKey'] as String? ?? '',
      focusSoundscape: json['focusSoundscape'] as String? ?? 'off',
      ambientVolume:
          ((json['ambientVolume'] as num?)?.toDouble() ?? 0.55).clamp(0.0, 1.0),
      dailyCapacityMinutes:
          ((json['dailyCapacityMinutes'] as num?)?.toInt() ?? 360)
              .clamp(120, 720),
      hapticPulseEnabled: json['hapticPulseEnabled'] as bool? ?? true,
      selectedRadioStationId: json['selectedRadioStationId'] as String? ?? '',
      savedFocusLinks: savedLinks,
      dailyEnergyHistory: energyHist,
      routineProgressCounts: progCounts,
    );
  }
}
