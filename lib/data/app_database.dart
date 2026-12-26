import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../domain/models.dart';

part 'app_database.g.dart';

class TempoItems extends Table {
  TextColumn get id => text()();
  TextColumn get type => text()();
  TextColumn get title => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get startAt => dateTime().nullable()();
  DateTimeColumn get endAt => dateTime().nullable()();
  DateTimeColumn get dueAt => dateTime().nullable()();
  DateTimeColumn get startByAt => dateTime().nullable()();
  TextColumn get repeatRuleJson => text().withDefault(const Constant('{}'))();
  IntColumn get priority => integer().withDefault(const Constant(1))();
  TextColumn get status => text().withDefault(const Constant('active'))();
  DateTimeColumn get snoozedUntil => dateTime().nullable()();
  TextColumn get subtasksJson => text().withDefault(const Constant('[]'))();
  TextColumn get routineStepsJson => text().withDefault(const Constant('[]'))();
  TextColumn get linksJson => text().withDefault(const Constant('[]'))();
  TextColumn get attachmentsJson => text().withDefault(const Constant('[]'))();
  TextColumn get locationJson => text().nullable()();
  TextColumn get externalCalendarId => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Completions extends Table {
  TextColumn get id => text()();
  TextColumn get itemId => text()();
  TextColumn get dateKey => text()();
  TextColumn get state => text()();
  DateTimeColumn get completedAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Reminders extends Table {
  TextColumn get id => text()();
  TextColumn get itemId => text()();
  DateTimeColumn get fireAt => dateTime()();
  IntColumn get notificationId => integer()();
  TextColumn get kind => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Templates extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get itemType => text()();
  TextColumn get payloadJson => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class FocusSessions extends Table {
  TextColumn get id => text()();
  TextColumn get itemId => text().nullable()();
  DateTimeColumn get startedAt => dateTime()();
  IntColumn get durationMinutes => integer()();
  BoolColumn get completed => boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(
  tables: [TempoItems, Completions, Reminders, Templates, FocusSessions],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 1;

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'tempo_app_db',
      native: const DriftNativeOptions(shareAcrossIsolates: true),
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    );
  }

  // ---- Items ----

  Stream<List<TempoItemModel>> watchActiveItems() {
    return (select(tempoItems)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .watch()
        .map((rows) => rows.map(_rowToItem).toList());
  }

  Future<List<TempoItemModel>> getAllItems({bool includeDeleted = false}) async {
    final query = select(tempoItems);
    if (!includeDeleted) {
      query.where((t) => t.deletedAt.isNull());
    }
    final rows = await query.get();
    return rows.map(_rowToItem).toList();
  }

  Future<void> upsertItem(TempoItemModel item) async {
    await into(tempoItems).insertOnConflictUpdate(_itemToCompanion(item));
  }

  Future<void> upsertItemsBatch(List<TempoItemModel> list) async {
    if (list.isEmpty) return;
    await transaction(() async {
      for (final item in list) {
        await into(tempoItems).insertOnConflictUpdate(_itemToCompanion(item));
      }
    });
  }

  Future<void> softDeleteItem(String id) async {
    final now = DateTime.now();
    await (update(tempoItems)..where((t) => t.id.equals(id))).write(
      TempoItemsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> clearAllData() async {
    await transaction(() async {
      await delete(tempoItems).go();
      await delete(completions).go();
      await delete(reminders).go();
      await delete(templates).go();
      await delete(focusSessions).go();
    });
  }

  // ---- Completions ----

  Stream<List<CompletionRecord>> watchAllCompletions() {
    return select(completions)
        .watch()
        .map((rows) => rows.map(_rowToCompletion).toList());
  }

  Future<List<CompletionRecord>> getAllCompletions() async {
    final rows = await select(completions).get();
    return rows.map(_rowToCompletion).toList();
  }

  Future<void> upsertCompletion(CompletionRecord record) async {
    await into(completions).insertOnConflictUpdate(
      CompletionsCompanion(
        id: Value(record.id),
        itemId: Value(record.itemId),
        dateKey: Value(record.dateKey),
        state: Value(record.state.key),
        completedAt: Value(record.completedAt),
        updatedAt: Value(record.updatedAt),
      ),
    );
  }

  Future<void> upsertCompletionsBatch(List<CompletionRecord> list) async {
    if (list.isEmpty) return;
    await transaction(() async {
      for (final record in list) {
        await into(completions).insertOnConflictUpdate(
          CompletionsCompanion(
            id: Value(record.id),
            itemId: Value(record.itemId),
            dateKey: Value(record.dateKey),
            state: Value(record.state.key),
            completedAt: Value(record.completedAt),
            updatedAt: Value(record.updatedAt),
          ),
        );
      }
    });
  }

  Future<void> deleteCompletionForItemDate(String itemId, String dateKey) async {
    await (delete(completions)
          ..where((t) => t.itemId.equals(itemId) & t.dateKey.equals(dateKey)))
        .go();
  }

  // ---- Reminders ----

  Future<List<ReminderRecord>> getAllReminders() async {
    final rows = await (select(reminders)
          ..orderBy([(t) => OrderingTerm.asc(t.fireAt)]))
        .get();
    return rows
        .map(
          (r) => ReminderRecord(
            id: r.id,
            itemId: r.itemId,
            fireAt: r.fireAt,
            notificationId: r.notificationId,
            kind: r.kind,
          ),
        )
        .toList();
  }

  Future<void> replaceReminders(List<ReminderRecord> next) async {
    await transaction(() async {
      await delete(reminders).go();
      for (final r in next) {
        await into(reminders).insert(
          RemindersCompanion(
            id: Value(r.id),
            itemId: Value(r.itemId),
            fireAt: Value(r.fireAt),
            notificationId: Value(r.notificationId),
            kind: Value(r.kind),
          ),
        );
      }
    });
  }

  // ---- Templates ----

  Stream<List<TemplateModel>> watchTemplates() {
    return (select(templates)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch()
        .map((rows) => rows.map(_rowToTemplate).toList());
  }

  Future<List<TemplateModel>> getAllTemplates() async {
    final rows = await select(templates).get();
    return rows.map(_rowToTemplate).toList();
  }

  Future<void> upsertTemplate(TemplateModel template) async {
    await into(templates).insertOnConflictUpdate(
      TemplatesCompanion(
        id: Value(template.id),
        name: Value(template.name),
        itemType: Value(template.itemType.key),
        payloadJson: Value(jsonEncode(template.payload)),
        createdAt: Value(template.createdAt),
      ),
    );
  }

  Future<void> upsertTemplatesBatch(List<TemplateModel> list) async {
    if (list.isEmpty) return;
    await transaction(() async {
      for (final template in list) {
        await into(templates).insertOnConflictUpdate(
          TemplatesCompanion(
            id: Value(template.id),
            name: Value(template.name),
            itemType: Value(template.itemType.key),
            payloadJson: Value(jsonEncode(template.payload)),
            createdAt: Value(template.createdAt),
          ),
        );
      }
    });
  }

  Future<void> deleteTemplate(String id) async {
    await (delete(templates)..where((t) => t.id.equals(id))).go();
  }

  // ---- Focus Sessions ----

  Stream<List<FocusSessionModel>> watchFocusSessions() {
    return (select(focusSessions)
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]))
        .watch()
        .map((rows) => rows.map(_rowToFocusSession).toList());
  }

  Future<List<FocusSessionModel>> getAllFocusSessions() async {
    final rows = await select(focusSessions).get();
    return rows.map(_rowToFocusSession).toList();
  }

  Future<void> insertFocusSession(FocusSessionModel session) async {
    await into(focusSessions).insertOnConflictUpdate(
      FocusSessionsCompanion(
        id: Value(session.id),
        itemId: Value(session.itemId),
        startedAt: Value(session.startedAt),
        durationMinutes: Value(session.durationMinutes),
        completed: Value(session.completed),
      ),
    );
  }

  Future<void> insertFocusSessionsBatch(List<FocusSessionModel> list) async {
    if (list.isEmpty) return;
    await transaction(() async {
      for (final session in list) {
        await into(focusSessions).insertOnConflictUpdate(
          FocusSessionsCompanion(
            id: Value(session.id),
            itemId: Value(session.itemId),
            startedAt: Value(session.startedAt),
            durationMinutes: Value(session.durationMinutes),
            completed: Value(session.completed),
          ),
        );
      }
    });
  }

  // ---- Mappers ----

  TempoItemModel _rowToItem(TempoItem row) {
    List<T> decodeList<T>(
      String raw,
      T Function(Map<String, dynamic>) fromJson,
    ) {
      if (raw.trim().isEmpty || raw.trim() == '[]') return [];
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        return list
            .map((e) => fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } catch (_) {
        return [];
      }
    }

    LocationReminder? loc;
    if (row.locationJson != null && row.locationJson!.trim().isNotEmpty) {
      try {
        loc = LocationReminder.fromJson(
          jsonDecode(row.locationJson!) as Map<String, dynamic>,
        );
      } catch (_) {
        loc = null;
      }
    }

    final meta = TempoItemModel.decodeRepeatRuleWithMeta(row.repeatRuleJson);

    return TempoItemModel(
      id: row.id,
      type: ItemType.fromKey(row.type),
      title: row.title,
      notes: row.notes,
      startAt: row.startAt,
      endAt: row.endAt,
      dueAt: row.dueAt,
      startByAt: row.startByAt,
      repeatRule: meta.rule,
      priority: ItemPriority.fromValue(row.priority),
      status: ItemStatus.fromKey(row.status),
      snoozedUntil: row.snoozedUntil,
      subtasks: decodeList(row.subtasksJson, Subtask.fromJson),
      routineSteps: decodeList(row.routineStepsJson, RoutineStep.fromJson),
      links: decodeList(row.linksJson, ItemLink.fromJson),
      attachments: decodeList(row.attachmentsJson, ItemAttachment.fromJson),
      locationReminder: loc,
      externalCalendarId: row.externalCalendarId,
      isAllDay: meta.isAllDay,
      reminderOffsetsMinutes: meta.reminderOffsetsMinutes,
      tag: meta.tag,
      bufferMinutes: meta.bufferMinutes,
      targetCount: meta.targetCount,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
    );
  }

  TempoItemsCompanion _itemToCompanion(TempoItemModel item) {
    return TempoItemsCompanion(
      id: Value(item.id),
      type: Value(item.type.key),
      title: Value(item.title),
      notes: Value(item.notes),
      startAt: Value(item.startAt),
      endAt: Value(item.endAt),
      dueAt: Value(item.dueAt),
      startByAt: Value(item.startByAt),
      repeatRuleJson: Value(item.encodeRepeatRuleWithMeta()),
      priority: Value(item.priority.value),
      status: Value(item.status.key),
      snoozedUntil: Value(item.snoozedUntil),
      subtasksJson:
          Value(jsonEncode(item.subtasks.map((e) => e.toJson()).toList())),
      routineStepsJson:
          Value(jsonEncode(item.routineSteps.map((e) => e.toJson()).toList())),
      linksJson: Value(jsonEncode(item.links.map((e) => e.toJson()).toList())),
      attachmentsJson:
          Value(jsonEncode(item.attachments.map((e) => e.toJson()).toList())),
      locationJson: Value(
        item.locationReminder != null
            ? jsonEncode(item.locationReminder!.toJson())
            : null,
      ),
      externalCalendarId: Value(item.externalCalendarId),
      updatedAt: Value(item.updatedAt),
      deletedAt: Value(item.deletedAt),
    );
  }

  CompletionRecord _rowToCompletion(Completion row) => CompletionRecord(
        id: row.id,
        itemId: row.itemId,
        dateKey: row.dateKey,
        state: CompletionState.fromKey(row.state),
        completedAt: row.completedAt,
        updatedAt: row.updatedAt,
      );

  TemplateModel _rowToTemplate(Template row) {
    Map<String, dynamic> payload = {};
    try {
      payload = Map<String, dynamic>.from(jsonDecode(row.payloadJson) as Map);
    } catch (_) {}
    return TemplateModel(
      id: row.id,
      name: row.name,
      itemType: ItemType.fromKey(row.itemType),
      payload: payload,
      createdAt: row.createdAt,
    );
  }

  FocusSessionModel _rowToFocusSession(FocusSession row) => FocusSessionModel(
        id: row.id,
        itemId: row.itemId,
        startedAt: row.startedAt,
        durationMinutes: row.durationMinutes,
        completed: row.completed,
      );
}
