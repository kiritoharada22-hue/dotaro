import 'package:flutter/foundation.dart';

/// The 6 primary worlds orbiting Dotaro v3.0's Frosted Liquid-Glass Crescent.
enum DotaroWorld {
  today('today', 'Today', 0xFF6661E8),
  plan('plan', 'Plan', 0xFFEC6454),
  focus('focus', 'Focus', 0xFFD99B2E),
  life('life', 'Life', 0xFF2DA87F),
  mind('mind', 'Mind', 0xFF9B63E8),
  vault('vault', 'Vault', 0xFF249BB3);

  const DotaroWorld(this.key, this.label, this.accentHex);
  final String key;
  final String label;
  final int accentHex;

  static DotaroWorld fromKey(String? key) => DotaroWorld.values.firstWhere(
        (w) => w.key == key,
        orElse: () => DotaroWorld.today,
      );
}

enum LifePillar {
  work('work', 'Work & Study', 0xFF6661E8),
  health('health', 'Fitness & Health', 0xFF2DA87F),
  mind('mind', 'Mind & Calm', 0xFF9B63E8),
  creative('creative', 'Creativity', 0xFFEC6454),
  finance('finance', 'Finance', 0xFF249BB3),
  social('social', 'Social & Circle', 0xFFD99B2E);

  const LifePillar(this.key, this.label, this.accentHex);
  final String key;
  final String label;
  final int accentHex;

  static LifePillar fromKey(String? k) => LifePillar.values.firstWhere(
        (e) => e.key == k,
        orElse: () => LifePillar.work,
      );
}

enum MoodLevel {
  radiant('radiant', 'Radiant', 0xFFEAB85A, 5),
  calm('calm', 'Calm', 0xFF2DA87F, 4),
  steady('steady', 'Steady', 0xFF6661E8, 3),
  foggy('foggy', 'Foggy', 0xFF9493AA, 2),
  drained('drained', 'Drained', 0xFFEC6454, 1);

  const MoodLevel(this.key, this.label, this.colorHex, this.score);
  final String key;
  final String label;
  final int colorHex;
  final int score;

  static MoodLevel fromKey(String? k) => MoodLevel.values.firstWhere(
        (e) => e.key == k,
        orElse: () => MoodLevel.calm,
      );
}

// =============================================================================
// PLAN — BLUEPRINTS, GOALS, COUNTDOWNS, CUSTOM TAGS
// =============================================================================

@immutable
class BlueprintBlock {
  const BlueprintBlock({
    required this.title,
    required this.startHour,
    required this.startMinute,
    required this.durationMinutes,
    this.typeKey = 'schedule',
    this.tagKey,
  });

  final String title;
  final int startHour;
  final int startMinute;
  final int durationMinutes;
  final String typeKey;
  final String? tagKey;

  Map<String, dynamic> toJson() => {
        'title': title,
        'startHour': startHour,
        'startMinute': startMinute,
        'durationMinutes': durationMinutes,
        'typeKey': typeKey,
        'tagKey': tagKey,
      };

  factory BlueprintBlock.fromJson(Map<String, dynamic> j) => BlueprintBlock(
        title: j['title'] as String? ?? 'Block',
        startHour: (j['startHour'] as num?)?.toInt() ?? 9,
        startMinute: (j['startMinute'] as num?)?.toInt() ?? 0,
        durationMinutes: (j['durationMinutes'] as num?)?.toInt() ?? 45,
        typeKey: j['typeKey'] as String? ?? 'schedule',
        tagKey: j['tagKey'] as String?,
      );
}

@immutable
class DayBlueprint {
  const DayBlueprint({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.accentHex,
    required this.blocks,
  });

  final String id;
  final String name;
  final String subtitle;
  final int accentHex;
  final List<BlueprintBlock> blocks;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'subtitle': subtitle,
        'accentHex': accentHex,
        'blocks': blocks.map((b) => b.toJson()).toList(),
      };

  factory DayBlueprint.fromJson(Map<String, dynamic> j) => DayBlueprint(
        id: j['id'] as String? ?? '',
        name: j['name'] as String? ?? 'Day Plan',
        subtitle: j['subtitle'] as String? ?? '',
        accentHex: (j['accentHex'] as num?)?.toInt() ?? 0xFF6661E8,
        blocks: (j['blocks'] as List<dynamic>? ?? [])
            .map((e) => BlueprintBlock.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

@immutable
class GoalMilestone {
  const GoalMilestone({
    required this.id,
    required this.title,
    this.done = false,
    this.rewarded = false,
  });

  final String id;
  final String title;
  final bool done;
  final bool rewarded;

  GoalMilestone copyWith({String? title, bool? done, bool? rewarded}) =>
      GoalMilestone(
        id: id,
        title: title ?? this.title,
        done: done ?? this.done,
        rewarded: rewarded ?? this.rewarded,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'done': done,
        'rewarded': rewarded,
      };

  factory GoalMilestone.fromJson(Map<String, dynamic> j) => GoalMilestone(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? '',
        done: j['done'] as bool? ?? false,
        rewarded: j['rewarded'] as bool? ?? (j['done'] as bool? ?? false),
      );
}

@immutable
class LifeGoal {
  const LifeGoal({
    required this.id,
    required this.title,
    required this.pillar,
    this.targetDate,
    this.milestones = const [],
    this.notes = '',
  });

  final String id;
  final String title;
  final LifePillar pillar;
  final DateTime? targetDate;
  final List<GoalMilestone> milestones;
  final String notes;

  double get progress {
    if (milestones.isEmpty) return 0;
    final done = milestones.where((m) => m.done).length;
    return done / milestones.length;
  }

  LifeGoal copyWith({
    String? title,
    LifePillar? pillar,
    DateTime? targetDate,
    List<GoalMilestone>? milestones,
    String? notes,
  }) =>
      LifeGoal(
        id: id,
        title: title ?? this.title,
        pillar: pillar ?? this.pillar,
        targetDate: targetDate ?? this.targetDate,
        milestones: milestones ?? this.milestones,
        notes: notes ?? this.notes,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'pillar': pillar.key,
        'targetDate': targetDate?.toIso8601String(),
        'milestones': milestones.map((m) => m.toJson()).toList(),
        'notes': notes,
      };

  factory LifeGoal.fromJson(Map<String, dynamic> j) => LifeGoal(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? '',
        pillar: LifePillar.fromKey(j['pillar'] as String?),
        targetDate: j['targetDate'] != null
            ? DateTime.tryParse(j['targetDate'] as String)
            : null,
        milestones: (j['milestones'] as List<dynamic>? ?? [])
            .map((e) => GoalMilestone.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        notes: j['notes'] as String? ?? '',
      );
}

@immutable
class CountdownEvent {
  const CountdownEvent({
    required this.id,
    required this.title,
    required this.targetDate,
    this.accentHex = 0xFFEC6454,
    this.pinned = false,
  });

  final String id;
  final String title;
  final DateTime targetDate;
  final int accentHex;
  final bool pinned;

  int daysRemaining([DateTime? now]) {
    final base = now ?? DateTime.now();
    final a = DateTime(base.year, base.month, base.day);
    final b = DateTime(targetDate.year, targetDate.month, targetDate.day);
    return b.difference(a).inDays;
  }

  CountdownEvent copyWith({
    String? title,
    DateTime? targetDate,
    int? accentHex,
    bool? pinned,
  }) =>
      CountdownEvent(
        id: id,
        title: title ?? this.title,
        targetDate: targetDate ?? this.targetDate,
        accentHex: accentHex ?? this.accentHex,
        pinned: pinned ?? this.pinned,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'targetDate': targetDate.toIso8601String(),
        'accentHex': accentHex,
        'pinned': pinned,
      };

  factory CountdownEvent.fromJson(Map<String, dynamic> j) => CountdownEvent(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? '',
        targetDate: DateTime.tryParse(j['targetDate'] as String? ?? '') ??
            DateTime.now().add(const Duration(days: 14)),
        accentHex: (j['accentHex'] as num?)?.toInt() ?? 0xFFEC6454,
        pinned: j['pinned'] as bool? ?? false,
      );
}

@immutable
class CustomTagModel {
  const CustomTagModel({
    required this.id,
    required this.name,
    required this.colorHex,
  });

  final String id;
  final String name;
  final int colorHex;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'colorHex': colorHex,
      };

  factory CustomTagModel.fromJson(Map<String, dynamic> j) => CustomTagModel(
        id: j['id'] as String? ?? '',
        name: j['name'] as String? ?? 'Tag',
        colorHex: (j['colorHex'] as num?)?.toInt() ?? 0xFF6661E8,
      );
}

// =============================================================================
// FOCUS — CHAINED RITUALS & SPACED-REPETITION FLASHCARDS
// =============================================================================

@immutable
class RitualStepModel {
  const RitualStepModel({
    required this.id,
    required this.title,
    required this.durationSeconds,
  });

  final String id;
  final String title;
  final int durationSeconds;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'durationSeconds': durationSeconds,
      };

  factory RitualStepModel.fromJson(Map<String, dynamic> j) => RitualStepModel(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? 'Step',
        durationSeconds: (j['durationSeconds'] as num?)?.toInt() ?? 180,
      );
}

@immutable
class ChainedRitual {
  const ChainedRitual({
    required this.id,
    required this.name,
    required this.accentHex,
    required this.steps,
    this.completions = 0,
  });

  final String id;
  final String name;
  final int accentHex;
  final List<RitualStepModel> steps;
  final int completions;

  int get totalSeconds =>
      steps.fold<int>(0, (sum, s) => sum + s.durationSeconds);

  ChainedRitual copyWith({
    String? name,
    int? accentHex,
    List<RitualStepModel>? steps,
    int? completions,
  }) =>
      ChainedRitual(
        id: id,
        name: name ?? this.name,
        accentHex: accentHex ?? this.accentHex,
        steps: steps ?? this.steps,
        completions: completions ?? this.completions,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'accentHex': accentHex,
        'steps': steps.map((s) => s.toJson()).toList(),
        'completions': completions,
      };

  factory ChainedRitual.fromJson(Map<String, dynamic> j) => ChainedRitual(
        id: j['id'] as String? ?? '',
        name: j['name'] as String? ?? 'Ritual',
        accentHex: (j['accentHex'] as num?)?.toInt() ?? 0xFF2DA87F,
        steps: (j['steps'] as List<dynamic>? ?? [])
            .map((e) => RitualStepModel.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        completions: (j['completions'] as num?)?.toInt() ?? 0,
      );
}

@immutable
class StudyFlashcard {
  const StudyFlashcard({
    required this.id,
    required this.deck,
    required this.front,
    required this.back,
    this.box = 1,
    required this.nextReviewAt,
  });

  final String id;
  final String deck;
  final String front;
  final String back;
  final int box; // Leitner box 1..5
  final DateTime nextReviewAt;

  bool isDue([DateTime? now]) => !nextReviewAt.isAfter(now ?? DateTime.now());

  StudyFlashcard copyWith({
    String? deck,
    String? front,
    String? back,
    int? box,
    DateTime? nextReviewAt,
  }) =>
      StudyFlashcard(
        id: id,
        deck: deck ?? this.deck,
        front: front ?? this.front,
        back: back ?? this.back,
        box: box ?? this.box,
        nextReviewAt: nextReviewAt ?? this.nextReviewAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'deck': deck,
        'front': front,
        'back': back,
        'box': box,
        'nextReviewAt': nextReviewAt.toIso8601String(),
      };

  factory StudyFlashcard.fromJson(Map<String, dynamic> j) => StudyFlashcard(
        id: j['id'] as String? ?? '',
        deck: j['deck'] as String? ?? 'General',
        front: j['front'] as String? ?? '',
        back: j['back'] as String? ?? '',
        box: ((j['box'] as num?)?.toInt() ?? 1).clamp(1, 5),
        nextReviewAt: DateTime.tryParse(j['nextReviewAt'] as String? ?? '') ??
            DateTime.now(),
      );
}

// =============================================================================
// LIFE — GYM STUDIO, STRAVA GPS RUN, FUEL (HYDRATION/CAFFEINE/PROTEIN), REST
// =============================================================================

@immutable
class GymSetLog {
  const GymSetLog({
    required this.weightKg,
    required this.reps,
    this.done = false,
  });

  final double weightKg;
  final int reps;
  final bool done;

  /// Epley estimated 1RM formula.
  double get estimated1Rm =>
      reps <= 1 ? weightKg : weightKg * (1 + reps / 30.0);

  double get volume => weightKg * reps;

  GymSetLog copyWith({double? weightKg, int? reps, bool? done}) => GymSetLog(
        weightKg: weightKg ?? this.weightKg,
        reps: reps ?? this.reps,
        done: done ?? this.done,
      );

  Map<String, dynamic> toJson() => {
        'weightKg': weightKg,
        'reps': reps,
        'done': done,
      };

  factory GymSetLog.fromJson(Map<String, dynamic> j) => GymSetLog(
        weightKg: (j['weightKg'] as num?)?.toDouble() ?? 0,
        reps: (j['reps'] as num?)?.toInt() ?? 8,
        done: j['done'] as bool? ?? false,
      );
}

@immutable
class GymExerciseLog {
  const GymExerciseLog({
    required this.name,
    required this.muscleGroup,
    required this.sets,
    this.restSeconds = 90,
  });

  final String name;
  final String muscleGroup;
  final List<GymSetLog> sets;
  final int restSeconds;

  double get totalVolume =>
      sets.where((s) => s.done).fold<double>(0, (sum, s) => sum + s.volume);

  double get best1Rm => sets
      .where((s) => s.done)
      .fold<double>(0, (m, s) => s.estimated1Rm > m ? s.estimated1Rm : m);

  GymExerciseLog copyWith({
    String? name,
    String? muscleGroup,
    List<GymSetLog>? sets,
    int? restSeconds,
  }) =>
      GymExerciseLog(
        name: name ?? this.name,
        muscleGroup: muscleGroup ?? this.muscleGroup,
        sets: sets ?? this.sets,
        restSeconds: restSeconds ?? this.restSeconds,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'muscleGroup': muscleGroup,
        'sets': sets.map((s) => s.toJson()).toList(),
        'restSeconds': restSeconds,
      };

  factory GymExerciseLog.fromJson(Map<String, dynamic> j) => GymExerciseLog(
        name: j['name'] as String? ?? 'Exercise',
        muscleGroup: j['muscleGroup'] as String? ?? 'Full Body',
        sets: (j['sets'] as List<dynamic>? ?? [])
            .map((e) => GymSetLog.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        restSeconds: (j['restSeconds'] as num?)?.toInt() ?? 90,
      );
}

@immutable
class GymSplitTemplate {
  const GymSplitTemplate({
    required this.id,
    required this.name,
    required this.focusArea,
    required this.exercises,
  });

  final String id;
  final String name;
  final String focusArea;
  final List<GymExerciseLog> exercises;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'focusArea': focusArea,
        'exercises': exercises.map((e) => e.toJson()).toList(),
      };

  factory GymSplitTemplate.fromJson(Map<String, dynamic> j) => GymSplitTemplate(
        id: j['id'] as String? ?? '',
        name: j['name'] as String? ?? 'Split',
        focusArea: j['focusArea'] as String? ?? 'Strength',
        exercises: (j['exercises'] as List<dynamic>? ?? [])
            .map((e) => GymExerciseLog.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

@immutable
class GymWorkoutSession {
  const GymWorkoutSession({
    required this.id,
    required this.splitName,
    required this.startedAt,
    required this.durationSeconds,
    required this.exercises,
    this.prCount = 0,
  });

  final String id;
  final String splitName;
  final DateTime startedAt;
  final int durationSeconds;
  final List<GymExerciseLog> exercises;
  final int prCount;

  double get totalVolume =>
      exercises.fold<double>(0, (sum, e) => sum + e.totalVolume);

  int get completedSets =>
      exercises.fold<int>(0, (sum, e) => sum + e.sets.where((s) => s.done).length);

  Map<String, dynamic> toJson() => {
        'id': id,
        'splitName': splitName,
        'startedAt': startedAt.toIso8601String(),
        'durationSeconds': durationSeconds,
        'exercises': exercises.map((e) => e.toJson()).toList(),
        'prCount': prCount,
      };

  factory GymWorkoutSession.fromJson(Map<String, dynamic> j) => GymWorkoutSession(
        id: j['id'] as String? ?? '',
        splitName: j['splitName'] as String? ?? 'Workout',
        startedAt: DateTime.tryParse(j['startedAt'] as String? ?? '') ??
            DateTime.now(),
        durationSeconds: (j['durationSeconds'] as num?)?.toInt() ?? 0,
        exercises: (j['exercises'] as List<dynamic>? ?? [])
            .map((e) => GymExerciseLog.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        prCount: (j['prCount'] as num?)?.toInt() ?? 0,
      );
}

@immutable
class BodyWeightEntry {
  const BodyWeightEntry({required this.dateKey, required this.weightKg});

  final String dateKey;
  final double weightKg;

  Map<String, dynamic> toJson() => {'dateKey': dateKey, 'weightKg': weightKg};

  factory BodyWeightEntry.fromJson(Map<String, dynamic> j) => BodyWeightEntry(
        dateKey: j['dateKey'] as String? ?? '',
        weightKg: (j['weightKg'] as num?)?.toDouble() ?? 68.0,
      );
}

@immutable
class GpsTrackPoint {
  const GpsTrackPoint({
    required this.lat,
    required this.lng,
    this.altitude = 0,
    this.timestampMs = 0,
  });

  final double lat;
  final double lng;
  final double altitude;
  final int timestampMs;

  Map<String, dynamic> toJson() => {
        'lat': lat,
        'lng': lng,
        'alt': altitude,
        'ts': timestampMs,
      };

  factory GpsTrackPoint.fromJson(Map<String, dynamic> j) => GpsTrackPoint(
        lat: (j['lat'] as num?)?.toDouble() ?? 0,
        lng: (j['lng'] as num?)?.toDouble() ?? 0,
        altitude: (j['alt'] as num?)?.toDouble() ?? 0,
        timestampMs: (j['ts'] as num?)?.toInt() ?? 0,
      );
}

@immutable
class RunSplitRecord {
  const RunSplitRecord({required this.kmNumber, required this.splitSeconds});

  final int kmNumber;
  final int splitSeconds;

  Map<String, dynamic> toJson() => {'km': kmNumber, 'sec': splitSeconds};

  factory RunSplitRecord.fromJson(Map<String, dynamic> j) => RunSplitRecord(
        kmNumber: (j['km'] as num?)?.toInt() ?? 1,
        splitSeconds: (j['sec'] as num?)?.toInt() ?? 330,
      );
}

@immutable
class RunRouteRecommendation {
  const RunRouteRecommendation({
    required this.id,
    required this.title,
    required this.vibe,
    required this.distanceKm,
    required this.estimatedMinutes,
    required this.points,
    required this.summary,
    this.isOfflineFallback = false,
  });

  final String id;
  final String title;
  final String vibe;
  final double distanceKm;
  final int estimatedMinutes;
  final List<GpsTrackPoint> points;
  final String summary;
  final bool isOfflineFallback;
}

@immutable
class RunSessionLog {
  const RunSessionLog({
    required this.id,
    required this.title,
    required this.startedAt,
    required this.distanceMeters,
    required this.durationSeconds,
    this.elevationGainMeters = 0,
    this.calories = 0,
    this.points = const [],
    this.splits = const [],
  });

  final String id;
  final String title;
  final DateTime startedAt;
  final double distanceMeters;
  final int durationSeconds;
  final double elevationGainMeters;
  final int calories;
  final List<GpsTrackPoint> points;
  final List<RunSplitRecord> splits;

  double get distanceKm => distanceMeters / 1000.0;

  double get paceMinPerKm {
    if (distanceKm <= 0.02 || durationSeconds <= 0) return 0;
    return (durationSeconds / 60.0) / distanceKm;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'startedAt': startedAt.toIso8601String(),
        'distanceMeters': distanceMeters,
        'durationSeconds': durationSeconds,
        'elevationGainMeters': elevationGainMeters,
        'calories': calories,
        'points': points.map((p) => p.toJson()).toList(),
        'splits': splits.map((s) => s.toJson()).toList(),
      };

  factory RunSessionLog.fromJson(Map<String, dynamic> j) => RunSessionLog(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? 'Morning Run',
        startedAt: DateTime.tryParse(j['startedAt'] as String? ?? '') ??
            DateTime.now(),
        distanceMeters: (j['distanceMeters'] as num?)?.toDouble() ?? 0,
        durationSeconds: (j['durationSeconds'] as num?)?.toInt() ?? 0,
        elevationGainMeters: (j['elevationGainMeters'] as num?)?.toDouble() ?? 0,
        calories: (j['calories'] as num?)?.toInt() ?? 0,
        points: (j['points'] as List<dynamic>? ?? [])
            .map((e) => GpsTrackPoint.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        splits: (j['splits'] as List<dynamic>? ?? [])
            .map((e) => RunSplitRecord.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

@immutable
class DrinkEntry {
  const DrinkEntry({
    required this.id,
    required this.name,
    required this.ml,
    required this.hydrationFactor,
    required this.caffeineMg,
    required this.timestamp,
  });

  final String id;
  final String name;
  final int ml;
  final double hydrationFactor;
  final int caffeineMg;
  final DateTime timestamp;

  int get effectiveHydrationMl => (ml * hydrationFactor).round();

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'ml': ml,
        'hydrationFactor': hydrationFactor,
        'caffeineMg': caffeineMg,
        'timestamp': timestamp.toIso8601String(),
      };

  factory DrinkEntry.fromJson(Map<String, dynamic> j) => DrinkEntry(
        id: j['id'] as String? ?? '',
        name: j['name'] as String? ?? 'Water',
        ml: (j['ml'] as num?)?.toInt() ?? 250,
        hydrationFactor: (j['hydrationFactor'] as num?)?.toDouble() ?? 1.0,
        caffeineMg: (j['caffeineMg'] as num?)?.toInt() ?? 0,
        timestamp: DateTime.tryParse(j['timestamp'] as String? ?? '') ??
            DateTime.now(),
      );
}

@immutable
class ProteinEntry {
  const ProteinEntry({
    required this.id,
    required this.label,
    required this.grams,
    required this.calories,
    required this.timestamp,
  });

  final String id;
  final String label;
  final int grams;
  final int calories;
  final DateTime timestamp;

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'grams': grams,
        'calories': calories,
        'timestamp': timestamp.toIso8601String(),
      };

  factory ProteinEntry.fromJson(Map<String, dynamic> j) => ProteinEntry(
        id: j['id'] as String? ?? '',
        label: j['label'] as String? ?? 'Fuel',
        grams: (j['grams'] as num?)?.toInt() ?? 20,
        calories: (j['calories'] as num?)?.toInt() ?? 220,
        timestamp: DateTime.tryParse(j['timestamp'] as String? ?? '') ??
            DateTime.now(),
      );
}

@immutable
class SleepEntry {
  const SleepEntry({
    required this.dateKey,
    required this.hours,
    required this.quality,
    this.bedtimeLabel = '23:00',
    this.fellAsleepAt,
    this.wokeUpAt,
    this.autoDetected = false,
  });

  final String dateKey;
  final double hours;
  final int quality; // 1..5
  final String bedtimeLabel;
  final DateTime? fellAsleepAt;
  final DateTime? wokeUpAt;
  final bool autoDetected;

  SleepEntry copyWith({
    double? hours,
    int? quality,
    String? bedtimeLabel,
    DateTime? fellAsleepAt,
    DateTime? wokeUpAt,
    bool? autoDetected,
  }) =>
      SleepEntry(
        dateKey: dateKey,
        hours: hours ?? this.hours,
        quality: quality ?? this.quality,
        bedtimeLabel: bedtimeLabel ?? this.bedtimeLabel,
        fellAsleepAt: fellAsleepAt ?? this.fellAsleepAt,
        wokeUpAt: wokeUpAt ?? this.wokeUpAt,
        autoDetected: autoDetected ?? this.autoDetected,
      );

  Map<String, dynamic> toJson() => {
        'dateKey': dateKey,
        'hours': hours,
        'quality': quality,
        'bedtimeLabel': bedtimeLabel,
        'fellAsleepAt': fellAsleepAt?.toIso8601String(),
        'wokeUpAt': wokeUpAt?.toIso8601String(),
        'autoDetected': autoDetected,
      };

  factory SleepEntry.fromJson(Map<String, dynamic> j) => SleepEntry(
        dateKey: j['dateKey'] as String? ?? '',
        hours: (j['hours'] as num?)?.toDouble() ?? 7.5,
        quality: ((j['quality'] as num?)?.toInt() ?? 4).clamp(1, 5),
        bedtimeLabel: j['bedtimeLabel'] as String? ?? '23:00',
        fellAsleepAt: j['fellAsleepAt'] != null
            ? DateTime.tryParse(j['fellAsleepAt'] as String)
            : null,
        wokeUpAt: j['wokeUpAt'] != null
            ? DateTime.tryParse(j['wokeUpAt'] as String)
            : null,
        autoDetected: j['autoDetected'] as bool? ?? false,
      );
}

/// Customizable Auto-Sleep & Dynamic Island Check-In Rules.
@immutable
class AutoSleepConfig {
  const AutoSleepConfig({
    this.enabled = true,
    this.windowStartHour = 22,
    this.windowEndHour = 8,
    this.idleMinutesBeforeAsk = 30,
    this.confirmGraceMinutes = 15,
    this.minAutoLogMinutes = 90,
    this.targetSleepHours = 8.0,
  });

  final bool enabled;
  final int windowStartHour; // 0..23
  final int windowEndHour; // 0..23
  final int idleMinutesBeforeAsk; // 10..120
  final int confirmGraceMinutes; // 1..60
  final int minAutoLogMinutes; // 30..240
  final double targetSleepHours;

  bool isInsideSleepWindow(DateTime dt) {
    final h = dt.hour;
    if (windowStartHour == windowEndHour) return true;
    if (windowStartHour > windowEndHour) {
      return h >= windowStartHour || h < windowEndHour;
    }
    return h >= windowStartHour && h < windowEndHour;
  }

  AutoSleepConfig copyWith({
    bool? enabled,
    int? windowStartHour,
    int? windowEndHour,
    int? idleMinutesBeforeAsk,
    int? confirmGraceMinutes,
    int? minAutoLogMinutes,
    double? targetSleepHours,
  }) =>
      AutoSleepConfig(
        enabled: enabled ?? this.enabled,
        windowStartHour: windowStartHour ?? this.windowStartHour,
        windowEndHour: windowEndHour ?? this.windowEndHour,
        idleMinutesBeforeAsk: idleMinutesBeforeAsk ?? this.idleMinutesBeforeAsk,
        confirmGraceMinutes: confirmGraceMinutes ?? this.confirmGraceMinutes,
        minAutoLogMinutes: minAutoLogMinutes ?? this.minAutoLogMinutes,
        targetSleepHours: targetSleepHours ?? this.targetSleepHours,
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'windowStartHour': windowStartHour,
        'windowEndHour': windowEndHour,
        'idleMinutesBeforeAsk': idleMinutesBeforeAsk,
        'confirmGraceMinutes': confirmGraceMinutes,
        'minAutoLogMinutes': minAutoLogMinutes,
        'targetSleepHours': targetSleepHours,
      };

  factory AutoSleepConfig.fromJson(Map<String, dynamic> j) => AutoSleepConfig(
        enabled: j['enabled'] as bool? ?? true,
        windowStartHour: (j['windowStartHour'] as num?)?.toInt() ?? 22,
        windowEndHour: (j['windowEndHour'] as num?)?.toInt() ?? 8,
        idleMinutesBeforeAsk:
            (j['idleMinutesBeforeAsk'] as num?)?.toInt() ?? 30,
        confirmGraceMinutes:
            (j['confirmGraceMinutes'] as num?)?.toInt() ?? 15,
        minAutoLogMinutes: (j['minAutoLogMinutes'] as num?)?.toInt() ?? 90,
        targetSleepHours:
            (j['targetSleepHours'] as num?)?.toDouble() ?? 8.0,
      );
}

@immutable
class CustomTrackerSession {
  const CustomTrackerSession({
    required this.id,
    required this.startedAt,
    required this.endedAt,
    this.autoConfirmed = false,
  });

  final String id;
  final DateTime startedAt;
  final DateTime endedAt;
  final bool autoConfirmed;

  int get durationMinutes =>
      endedAt.difference(startedAt).inMinutes.clamp(1, 1440);

  Map<String, dynamic> toJson() => {
        'id': id,
        'startedAt': startedAt.toIso8601String(),
        'endedAt': endedAt.toIso8601String(),
        'autoConfirmed': autoConfirmed,
      };

  factory CustomTrackerSession.fromJson(Map<String, dynamic> j) =>
      CustomTrackerSession(
        id: j['id'] as String? ?? '',
        startedAt: DateTime.tryParse(j['startedAt'] as String? ?? '') ??
            DateTime.now(),
        endedAt: DateTime.tryParse(j['endedAt'] as String? ?? '') ??
            DateTime.now(),
        autoConfirmed: j['autoConfirmed'] as bool? ?? false,
      );
}

/// User-customizable auto-confirm tracker using the exact same Dynamic Island
/// "Are you [doing X]? Tap Cancel if not, otherwise silence confirms!" engine.
@immutable
class CustomIdleTracker {
  const CustomIdleTracker({
    required this.id,
    required this.name,
    required this.promptQuestion,
    this.cancelLabel = 'No, Cancel',
    this.confirmLabel = 'Yes, Track',
    this.idleMinutesBeforeAsk = 15,
    this.confirmGraceMinutes = 5,
    this.accentHex = 0xFF6661E8,
    this.sessions = const [],
  });

  final String id;
  final String name;
  final String promptQuestion;
  final String cancelLabel;
  final String confirmLabel;
  final int idleMinutesBeforeAsk;
  final int confirmGraceMinutes;
  final int accentHex;
  final List<CustomTrackerSession> sessions;

  int get totalMinutesLogged =>
      sessions.fold<int>(0, (sum, s) => sum + s.durationMinutes);

  CustomIdleTracker copyWith({
    String? name,
    String? promptQuestion,
    String? cancelLabel,
    String? confirmLabel,
    int? idleMinutesBeforeAsk,
    int? confirmGraceMinutes,
    int? accentHex,
    List<CustomTrackerSession>? sessions,
  }) =>
      CustomIdleTracker(
        id: id,
        name: name ?? this.name,
        promptQuestion: promptQuestion ?? this.promptQuestion,
        cancelLabel: cancelLabel ?? this.cancelLabel,
        confirmLabel: confirmLabel ?? this.confirmLabel,
        idleMinutesBeforeAsk: idleMinutesBeforeAsk ?? this.idleMinutesBeforeAsk,
        confirmGraceMinutes: confirmGraceMinutes ?? this.confirmGraceMinutes,
        accentHex: accentHex ?? this.accentHex,
        sessions: sessions ?? this.sessions,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'promptQuestion': promptQuestion,
        'cancelLabel': cancelLabel,
        'confirmLabel': confirmLabel,
        'idleMinutesBeforeAsk': idleMinutesBeforeAsk,
        'confirmGraceMinutes': confirmGraceMinutes,
        'accentHex': accentHex,
        'sessions': sessions.map((s) => s.toJson()).toList(),
      };

  factory CustomIdleTracker.fromJson(Map<String, dynamic> j) =>
      CustomIdleTracker(
        id: j['id'] as String? ?? '',
        name: j['name'] as String? ?? 'Tracker',
        promptQuestion: j['promptQuestion'] as String? ?? 'Still tracking?',
        cancelLabel: j['cancelLabel'] as String? ?? 'No, Cancel',
        confirmLabel: j['confirmLabel'] as String? ?? 'Yes, Track',
        idleMinutesBeforeAsk:
            (j['idleMinutesBeforeAsk'] as num?)?.toInt() ?? 15,
        confirmGraceMinutes: (j['confirmGraceMinutes'] as num?)?.toInt() ?? 5,
        accentHex: (j['accentHex'] as num?)?.toInt() ?? 0xFF6661E8,
        sessions: (j['sessions'] as List<dynamic>? ?? [])
            .map((e) => CustomTrackerSession.fromJson(
                Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

/// Persisted in-flight Dynamic Island Check-In or Active Sleep/Custom Session
/// (survives phone lock & iOS overnight termination cleanly!).
@immutable
class ActiveIdleSession {
  const ActiveIdleSession({
    required this.trackerId,
    required this.trackerName,
    required this.promptQuestion,
    required this.startedAt,
    this.checkExpiresAt,
    this.confirmed = false,
    this.autoArmed = false,
    this.accentHex = 0xFF6661E8,
  });

  final String trackerId; // 'sleep' or CustomIdleTracker.id
  final String trackerName;
  final String promptQuestion;
  final DateTime startedAt;
  final DateTime? checkExpiresAt;
  final bool confirmed;
  final bool autoArmed;
  final int accentHex;

  bool get isSleep => trackerId == 'sleep';

  ActiveIdleSession copyWith({
    bool? confirmed,
    bool? autoArmed,
    DateTime? checkExpiresAt,
    bool clearCheckExpires = false,
  }) =>
      ActiveIdleSession(
        trackerId: trackerId,
        trackerName: trackerName,
        promptQuestion: promptQuestion,
        startedAt: startedAt,
        checkExpiresAt:
            clearCheckExpires ? null : (checkExpiresAt ?? this.checkExpiresAt),
        confirmed: confirmed ?? this.confirmed,
        autoArmed: autoArmed ?? this.autoArmed,
        accentHex: accentHex,
      );

  Map<String, dynamic> toJson() => {
        'trackerId': trackerId,
        'trackerName': trackerName,
        'promptQuestion': promptQuestion,
        'startedAt': startedAt.toIso8601String(),
        'checkExpiresAt': checkExpiresAt?.toIso8601String(),
        'confirmed': confirmed,
        'autoArmed': autoArmed,
        'accentHex': accentHex,
      };

  factory ActiveIdleSession.fromJson(Map<String, dynamic> j) =>
      ActiveIdleSession(
        trackerId: j['trackerId'] as String? ?? 'sleep',
        trackerName: j['trackerName'] as String? ?? 'Sleep',
        promptQuestion: j['promptQuestion'] as String? ?? 'Are you sleeping?',
        startedAt: DateTime.tryParse(j['startedAt'] as String? ?? '') ??
            DateTime.now(),
        checkExpiresAt: j['checkExpiresAt'] != null
            ? DateTime.tryParse(j['checkExpiresAt'] as String)
            : null,
        confirmed: j['confirmed'] as bool? ?? false,
        autoArmed: j['autoArmed'] as bool? ?? false,
        accentHex: (j['accentHex'] as num?)?.toInt() ?? 0xFF6661E8,
      );
}

@immutable
class CareTrayItem {
  const CareTrayItem({
    required this.id,
    required this.title,
    required this.isMorning,
    this.doneDateKeys = const [],
  });

  final String id;
  final String title;
  final bool isMorning;
  final List<String> doneDateKeys;

  bool isDoneOn(String dateKey) => doneDateKeys.contains(dateKey);

  CareTrayItem copyWith({
    String? title,
    bool? isMorning,
    List<String>? doneDateKeys,
  }) =>
      CareTrayItem(
        id: id,
        title: title ?? this.title,
        isMorning: isMorning ?? this.isMorning,
        doneDateKeys: doneDateKeys ?? this.doneDateKeys,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'isMorning': isMorning,
        'doneDateKeys': doneDateKeys,
      };

  factory CareTrayItem.fromJson(Map<String, dynamic> j) => CareTrayItem(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? '',
        isMorning: j['isMorning'] as bool? ?? true,
        doneDateKeys: (j['doneDateKeys'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
      );
}

@immutable
class CleanStreakModel {
  const CleanStreakModel({
    required this.id,
    required this.title,
    required this.startedAt,
    this.savedPerDay = 0,
  });

  final String id;
  final String title;
  final DateTime startedAt;
  final double savedPerDay;

  Duration cleanDuration([DateTime? now]) {
    final diff = (now ?? DateTime.now()).difference(startedAt);
    return diff.isNegative ? Duration.zero : diff;
  }

  CleanStreakModel copyWith({
    String? title,
    DateTime? startedAt,
    double? savedPerDay,
  }) =>
      CleanStreakModel(
        id: id,
        title: title ?? this.title,
        startedAt: startedAt ?? this.startedAt,
        savedPerDay: savedPerDay ?? this.savedPerDay,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'startedAt': startedAt.toIso8601String(),
        'savedPerDay': savedPerDay,
      };

  factory CleanStreakModel.fromJson(Map<String, dynamic> j) => CleanStreakModel(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? '',
        startedAt: DateTime.tryParse(j['startedAt'] as String? ?? '') ??
            DateTime.now(),
        savedPerDay: (j['savedPerDay'] as num?)?.toDouble() ?? 0,
      );
}

// =============================================================================
// MIND — MOOD JOURNAL, GRATITUDE JAR, KILN COLLECTIBLES & REWARDS
// =============================================================================

@immutable
class JournalEntry {
  const JournalEntry({
    required this.dateKey,
    required this.mood,
    this.emotionTags = const [],
    this.prompt = '',
    this.reflection = '',
    required this.updatedAt,
  });

  final String dateKey;
  final MoodLevel mood;
  final List<String> emotionTags;
  final String prompt;
  final String reflection;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
        'dateKey': dateKey,
        'mood': mood.key,
        'emotionTags': emotionTags,
        'prompt': prompt,
        'reflection': reflection,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory JournalEntry.fromJson(Map<String, dynamic> j) => JournalEntry(
        dateKey: j['dateKey'] as String? ?? '',
        mood: MoodLevel.fromKey(j['mood'] as String?),
        emotionTags: (j['emotionTags'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
        prompt: j['prompt'] as String? ?? '',
        reflection: j['reflection'] as String? ?? '',
        updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? '') ??
            DateTime.now(),
      );
}

@immutable
class GratitudeEntry {
  const GratitudeEntry({
    required this.id,
    required this.text,
    required this.createdAt,
  });

  final String id;
  final String text;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'createdAt': createdAt.toIso8601String(),
      };

  factory GratitudeEntry.fromJson(Map<String, dynamic> j) => GratitudeEntry(
        id: j['id'] as String? ?? '',
        text: j['text'] as String? ?? '',
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ??
            DateTime.now(),
      );
}

@immutable
class KilnVesselSpec {
  const KilnVesselSpec({
    required this.id,
    required this.name,
    required this.assetName,
    required this.cost,
    required this.glazeStory,
  });

  final String id;
  final String name;
  final String assetName;
  final int cost;
  final String glazeStory;

  static const List<KilnVesselSpec> catalog = [
    KilnVesselSpec(
      id: 'terracotta_vase',
      name: 'Terracotta Dawn Vase',
      assetName: 'keepsake_vessel.png',
      cost: 0,
      glazeStory: 'Hand-dipped raw ivory stoneware & warm clay glaze.',
    ),
    KilnVesselSpec(
      id: 'celadon_matcha',
      name: 'Celadon Matcha Chawan',
      assetName: 'kiln_matcha.png',
      cost: 45,
      glazeStory: 'Kyoto sage glaze with a calm indigo rim bead.',
    ),
    KilnVesselSpec(
      id: 'obsidian_incense',
      name: 'Obsidian Smoke Stone',
      assetName: 'kiln_incense.png',
      cost: 70,
      glazeStory: 'Matte slate pebble crowned with frosted glass vapor.',
    ),
    KilnVesselSpec(
      id: 'kyoto_chime',
      name: 'Frosted Furin Chime',
      assetName: 'kiln_chime.png',
      cost: 95,
      glazeStory: 'Translucent summer glass bell with buttercream clapper.',
    ),
    KilnVesselSpec(
      id: 'kyusu_teapot',
      name: 'Stoneware Kyusu Teapot',
      assetName: 'kiln_teapot.png',
      cost: 120,
      glazeStory: 'Side-handle ceremonial vessel dipped in burnt terracotta.',
    ),
    KilnVesselSpec(
      id: 'moonstone_lantern',
      name: 'Moonstone Arch Lantern',
      assetName: 'kiln_lantern.png',
      cost: 160,
      glazeStory: 'Pearl bisque porcelain arch holding a warm glowing orb.',
    ),
  ];
}

@immutable
class PersonalRewardItem {
  const PersonalRewardItem({
    required this.id,
    required this.title,
    required this.cost,
    this.redeemedCount = 0,
  });

  final String id;
  final String title;
  final int cost;
  final int redeemedCount;

  PersonalRewardItem copyWith({
    String? title,
    int? cost,
    int? redeemedCount,
  }) =>
      PersonalRewardItem(
        id: id,
        title: title ?? this.title,
        cost: cost ?? this.cost,
        redeemedCount: redeemedCount ?? this.redeemedCount,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'cost': cost,
        'redeemedCount': redeemedCount,
      };

  factory PersonalRewardItem.fromJson(Map<String, dynamic> j) =>
      PersonalRewardItem(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? 'Treat',
        cost: (j['cost'] as num?)?.toInt() ?? 40,
        redeemedCount: (j['redeemedCount'] as num?)?.toInt() ?? 0,
      );
}

// =============================================================================
// VAULT — NOTES, MONEY, SAVINGS JARS, SUBSCRIPTIONS, SHELF & CIRCLE
// =============================================================================

@immutable
class NoteCheckLine {
  const NoteCheckLine({required this.text, this.done = false});

  final String text;
  final bool done;

  NoteCheckLine copyWith({String? text, bool? done}) =>
      NoteCheckLine(text: text ?? this.text, done: done ?? this.done);

  Map<String, dynamic> toJson() => {'text': text, 'done': done};

  factory NoteCheckLine.fromJson(Map<String, dynamic> j) => NoteCheckLine(
        text: j['text'] as String? ?? '',
        done: j['done'] as bool? ?? false,
      );
}

@immutable
class PorcelainNote {
  const PorcelainNote({
    required this.id,
    required this.title,
    this.body = '',
    this.checklist = const [],
    this.pinned = false,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String body;
  final List<NoteCheckLine> checklist;
  final bool pinned;
  final DateTime updatedAt;

  PorcelainNote copyWith({
    String? title,
    String? body,
    List<NoteCheckLine>? checklist,
    bool? pinned,
    DateTime? updatedAt,
  }) =>
      PorcelainNote(
        id: id,
        title: title ?? this.title,
        body: body ?? this.body,
        checklist: checklist ?? this.checklist,
        pinned: pinned ?? this.pinned,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'checklist': checklist.map((c) => c.toJson()).toList(),
        'pinned': pinned,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory PorcelainNote.fromJson(Map<String, dynamic> j) => PorcelainNote(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? 'Note',
        body: j['body'] as String? ?? '',
        checklist: (j['checklist'] as List<dynamic>? ?? [])
            .map((e) => NoteCheckLine.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        pinned: j['pinned'] as bool? ?? false,
        updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? '') ??
            DateTime.now(),
      );
}

@immutable
class ExpenseEntry {
  const ExpenseEntry({
    required this.id,
    required this.title,
    required this.amount,
    required this.category,
    required this.timestamp,
  });

  final String id;
  final String title;
  final double amount;
  final String category;
  final DateTime timestamp;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'amount': amount,
        'category': category,
        'timestamp': timestamp.toIso8601String(),
      };

  factory ExpenseEntry.fromJson(Map<String, dynamic> j) => ExpenseEntry(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? 'Expense',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        category: j['category'] as String? ?? 'Food',
        timestamp: DateTime.tryParse(j['timestamp'] as String? ?? '') ??
            DateTime.now(),
      );
}

@immutable
class SavingsJar {
  const SavingsJar({
    required this.id,
    required this.title,
    required this.saved,
    required this.target,
    this.accentHex = 0xFF6661E8,
  });

  final String id;
  final String title;
  final double saved;
  final double target;
  final int accentHex;

  double get progress => target <= 0 ? 0 : (saved / target).clamp(0.0, 1.0);

  SavingsJar copyWith({
    String? title,
    double? saved,
    double? target,
    int? accentHex,
  }) =>
      SavingsJar(
        id: id,
        title: title ?? this.title,
        saved: saved ?? this.saved,
        target: target ?? this.target,
        accentHex: accentHex ?? this.accentHex,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'saved': saved,
        'target': target,
        'accentHex': accentHex,
      };

  factory SavingsJar.fromJson(Map<String, dynamic> j) => SavingsJar(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? 'Jar',
        saved: (j['saved'] as num?)?.toDouble() ?? 0,
        target: (j['target'] as num?)?.toDouble() ?? 100,
        accentHex: (j['accentHex'] as num?)?.toInt() ?? 0xFF6661E8,
      );
}

int _clampedDayForMonth(int year, int month, int desiredDay) {
  final lastDay = DateTime(year, month + 1, 0).day;
  return desiredDay.clamp(1, lastDay);
}

@immutable
class SubscriptionRadarItem {
  const SubscriptionRadarItem({
    required this.id,
    required this.name,
    required this.amount,
    required this.billingDay,
    this.cycle = 'Monthly',
  });

  final String id;
  final String name;
  final double amount;
  final int billingDay; // 1..31 (clamped cleanly to month length)
  final String cycle;

  int daysUntilRenewal([DateTime? now]) {
    final c = now ?? DateTime.now();
    final today = DateTime(c.year, c.month, c.day);
    final desired = billingDay.clamp(1, 31);
    var next = DateTime(c.year, c.month, _clampedDayForMonth(c.year, c.month, desired));
    if (next.isBefore(today)) {
      final ny = c.month == 12 ? c.year + 1 : c.year;
      final nm = c.month == 12 ? 1 : c.month + 1;
      next = DateTime(ny, nm, _clampedDayForMonth(ny, nm, desired));
    }
    return next.difference(today).inDays;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'amount': amount,
        'billingDay': billingDay,
        'cycle': cycle,
      };

  factory SubscriptionRadarItem.fromJson(Map<String, dynamic> j) =>
      SubscriptionRadarItem(
        id: j['id'] as String? ?? '',
        name: j['name'] as String? ?? 'Subscription',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        billingDay: (j['billingDay'] as num?)?.toInt() ?? 1,
        cycle: j['cycle'] as String? ?? 'Monthly',
      );
}

@immutable
class BillDeadlineItem {
  const BillDeadlineItem({
    required this.id,
    required this.title,
    required this.amount,
    required this.dueDate,
    this.category = 'Bills',
    this.recurringMonthly = true,
    this.paid = false,
    this.linkedDeadlineId,
    this.notes = '',
  });

  final String id;
  final String title;
  final double amount;
  final DateTime dueDate;
  final String category;
  final bool recurringMonthly;
  final bool paid;
  final String? linkedDeadlineId;
  final String notes;

  int daysUntilDue([DateTime? now]) {
    final base = now ?? DateTime.now();
    final a = DateTime(base.year, base.month, base.day);
    final b = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return b.difference(a).inDays;
  }

  bool get isOverdue => !paid && daysUntilDue() < 0;

  DateTime get nextMonthlyDueDate {
    final targetMonth = dueDate.month == 12 ? 1 : dueDate.month + 1;
    final targetYear = dueDate.month == 12 ? dueDate.year + 1 : dueDate.year;
    final lastDayOfNextMonth = DateTime(targetYear, targetMonth + 1, 0).day;
    final clampedDay =
        dueDate.day > lastDayOfNextMonth ? lastDayOfNextMonth : dueDate.day;
    return DateTime(
      targetYear,
      targetMonth,
      clampedDay,
      dueDate.hour,
      dueDate.minute,
    );
  }

  BillDeadlineItem copyWith({
    String? title,
    double? amount,
    DateTime? dueDate,
    String? category,
    bool? recurringMonthly,
    bool? paid,
    String? linkedDeadlineId,
    String? notes,
  }) =>
      BillDeadlineItem(
        id: id,
        title: title ?? this.title,
        amount: amount ?? this.amount,
        dueDate: dueDate ?? this.dueDate,
        category: category ?? this.category,
        recurringMonthly: recurringMonthly ?? this.recurringMonthly,
        paid: paid ?? this.paid,
        linkedDeadlineId: linkedDeadlineId ?? this.linkedDeadlineId,
        notes: notes ?? this.notes,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'amount': amount,
        'dueDate': dueDate.toIso8601String(),
        'category': category,
        'recurringMonthly': recurringMonthly,
        'paid': paid,
        'linkedDeadlineId': linkedDeadlineId,
        'notes': notes,
      };

  factory BillDeadlineItem.fromJson(Map<String, dynamic> j) => BillDeadlineItem(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? 'Bill',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        dueDate: DateTime.tryParse(j['dueDate'] as String? ?? '') ??
            DateTime.now().add(const Duration(days: 7)),
        category: j['category'] as String? ?? 'Bills',
        recurringMonthly: j['recurringMonthly'] as bool? ?? true,
        paid: j['paid'] as bool? ?? false,
        linkedDeadlineId: j['linkedDeadlineId'] as String?,
        notes: j['notes'] as String? ?? '',
      );
}

enum ShelfCategory {
  book('book', 'Books'),
  watch('watch', 'Watchlist'),
  place('place', 'Places'),
  game('game', 'Games');

  const ShelfCategory(this.key, this.label);
  final String key;
  final String label;

  static ShelfCategory fromKey(String? k) => ShelfCategory.values.firstWhere(
        (e) => e.key == k,
        orElse: () => ShelfCategory.book,
      );
}

@immutable
class ShelfItem {
  const ShelfItem({
    required this.id,
    required this.title,
    required this.category,
    this.progress = 0,
    this.total = 100,
    this.rating = 0,
    this.readingSeconds = 0,
    this.notes = '',
  });

  final String id;
  final String title;
  final ShelfCategory category;
  final int progress;
  final int total;
  final int rating; // 0..5
  final int readingSeconds;
  final String notes;

  double get ratio => total <= 0 ? 0 : (progress / total).clamp(0.0, 1.0);

  ShelfItem copyWith({
    String? title,
    ShelfCategory? category,
    int? progress,
    int? total,
    int? rating,
    int? readingSeconds,
    String? notes,
  }) =>
      ShelfItem(
        id: id,
        title: title ?? this.title,
        category: category ?? this.category,
        progress: progress ?? this.progress,
        total: total ?? this.total,
        rating: rating ?? this.rating,
        readingSeconds: readingSeconds ?? this.readingSeconds,
        notes: notes ?? this.notes,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category.key,
        'progress': progress,
        'total': total,
        'rating': rating,
        'readingSeconds': readingSeconds,
        'notes': notes,
      };

  factory ShelfItem.fromJson(Map<String, dynamic> j) => ShelfItem(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? '',
        category: ShelfCategory.fromKey(j['category'] as String?),
        progress: (j['progress'] as num?)?.toInt() ?? 0,
        total: (j['total'] as num?)?.toInt() ?? 100,
        rating: (j['rating'] as num?)?.toInt() ?? 0,
        readingSeconds: (j['readingSeconds'] as num?)?.toInt() ?? 0,
        notes: j['notes'] as String? ?? '',
      );
}

@immutable
class CirclePerson {
  const CirclePerson({
    required this.id,
    required this.name,
    required this.birthdayMonth,
    required this.birthdayDay,
    this.giftIdeas = '',
    this.lastCaughtUp,
  });

  final String id;
  final String name;
  final int birthdayMonth;
  final int birthdayDay;
  final String giftIdeas;
  final DateTime? lastCaughtUp;

  int daysUntilBirthday([DateTime? now]) {
    final c = now ?? DateTime.now();
    final today = DateTime(c.year, c.month, c.day);
    final m = birthdayMonth.clamp(1, 12);
    final d = birthdayDay.clamp(1, 31);
    var next = DateTime(c.year, m, _clampedDayForMonth(c.year, m, d));
    if (next.isBefore(today)) {
      next = DateTime(c.year + 1, m, _clampedDayForMonth(c.year + 1, m, d));
    }
    return next.difference(today).inDays;
  }

  CirclePerson copyWith({
    String? name,
    int? birthdayMonth,
    int? birthdayDay,
    String? giftIdeas,
    DateTime? lastCaughtUp,
  }) =>
      CirclePerson(
        id: id,
        name: name ?? this.name,
        birthdayMonth: birthdayMonth ?? this.birthdayMonth,
        birthdayDay: birthdayDay ?? this.birthdayDay,
        giftIdeas: giftIdeas ?? this.giftIdeas,
        lastCaughtUp: lastCaughtUp ?? this.lastCaughtUp,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'birthdayMonth': birthdayMonth,
        'birthdayDay': birthdayDay,
        'giftIdeas': giftIdeas,
        'lastCaughtUp': lastCaughtUp?.toIso8601String(),
      };

  factory CirclePerson.fromJson(Map<String, dynamic> j) => CirclePerson(
        id: j['id'] as String? ?? '',
        name: j['name'] as String? ?? '',
        birthdayMonth: (j['birthdayMonth'] as num?)?.toInt() ?? 1,
        birthdayDay: (j['birthdayDay'] as num?)?.toInt() ?? 1,
        giftIdeas: j['giftIdeas'] as String? ?? '',
        lastCaughtUp: j['lastCaughtUp'] != null
            ? DateTime.tryParse(j['lastCaughtUp'] as String)
            : null,
      );
}

// =============================================================================
// OS PREFERENCES & PRIVACY LOCK
// =============================================================================

@immutable
class LifeOsPreferences {
  const LifeOsPreferences({
    this.livingSkyEnabled = true,
    this.showGlanceStrip = true,
    this.dynamicIslandForAllAlerts = true,
    this.hydrationRemindersEnabled = true,
    this.sideStoreReminderEnabled = false,
    this.sideStoreRefreshedAt,
    this.useLbs = false,
    this.dailyWaterGoalMl = 2200,
    this.dailyProteinGoalG = 130,
    this.dailyBudget = 45.0,
    this.currencySymbol = '\$',
    this.pinCode,
    this.lockJournal = false,
    this.lockMoney = false,
    this.hiddenSubtabs = const [],
    this.lastWeeklyReviewDateKey,
  });

  final bool livingSkyEnabled;
  final bool showGlanceStrip;
  final bool dynamicIslandForAllAlerts;
  final bool hydrationRemindersEnabled;
  final bool sideStoreReminderEnabled;
  final DateTime? sideStoreRefreshedAt;
  final bool useLbs;
  final int dailyWaterGoalMl;
  final int dailyProteinGoalG;
  final double dailyBudget;
  final String currencySymbol;
  final String? pinCode;
  final bool lockJournal;
  final bool lockMoney;
  final List<String> hiddenSubtabs;
  final String? lastWeeklyReviewDateKey;

  LifeOsPreferences copyWith({
    bool? livingSkyEnabled,
    bool? showGlanceStrip,
    bool? dynamicIslandForAllAlerts,
    bool? hydrationRemindersEnabled,
    bool? sideStoreReminderEnabled,
    DateTime? sideStoreRefreshedAt,
    bool? useLbs,
    int? dailyWaterGoalMl,
    int? dailyProteinGoalG,
    double? dailyBudget,
    String? currencySymbol,
    String? pinCode,
    bool clearPinCode = false,
    bool? lockJournal,
    bool? lockMoney,
    List<String>? hiddenSubtabs,
    String? lastWeeklyReviewDateKey,
  }) =>
      LifeOsPreferences(
        livingSkyEnabled: livingSkyEnabled ?? this.livingSkyEnabled,
        showGlanceStrip: showGlanceStrip ?? this.showGlanceStrip,
        dynamicIslandForAllAlerts:
            dynamicIslandForAllAlerts ?? this.dynamicIslandForAllAlerts,
        hydrationRemindersEnabled:
            hydrationRemindersEnabled ?? this.hydrationRemindersEnabled,
        sideStoreReminderEnabled:
            sideStoreReminderEnabled ?? this.sideStoreReminderEnabled,
        sideStoreRefreshedAt: sideStoreRefreshedAt ?? this.sideStoreRefreshedAt,
        useLbs: useLbs ?? this.useLbs,
        dailyWaterGoalMl: dailyWaterGoalMl ?? this.dailyWaterGoalMl,
        dailyProteinGoalG: dailyProteinGoalG ?? this.dailyProteinGoalG,
        dailyBudget: dailyBudget ?? this.dailyBudget,
        currencySymbol: currencySymbol ?? this.currencySymbol,
        pinCode: clearPinCode ? null : (pinCode ?? this.pinCode),
        lockJournal: lockJournal ?? this.lockJournal,
        lockMoney: lockMoney ?? this.lockMoney,
        hiddenSubtabs: hiddenSubtabs ?? this.hiddenSubtabs,
        lastWeeklyReviewDateKey:
            lastWeeklyReviewDateKey ?? this.lastWeeklyReviewDateKey,
      );

  Map<String, dynamic> toJson() => {
        'livingSkyEnabled': livingSkyEnabled,
        'showGlanceStrip': showGlanceStrip,
        'dynamicIslandForAllAlerts': dynamicIslandForAllAlerts,
        'hydrationRemindersEnabled': hydrationRemindersEnabled,
        'sideStoreReminderEnabled': sideStoreReminderEnabled,
        'sideStoreRefreshedAt': sideStoreRefreshedAt?.toIso8601String(),
        'useLbs': useLbs,
        'dailyWaterGoalMl': dailyWaterGoalMl,
        'dailyProteinGoalG': dailyProteinGoalG,
        'dailyBudget': dailyBudget,
        'currencySymbol': currencySymbol,
        'pinCode': pinCode,
        'lockJournal': lockJournal,
        'lockMoney': lockMoney,
        'hiddenSubtabs': hiddenSubtabs,
        'lastWeeklyReviewDateKey': lastWeeklyReviewDateKey,
      };

  factory LifeOsPreferences.fromJson(Map<String, dynamic> j) =>
      LifeOsPreferences(
        livingSkyEnabled: j['livingSkyEnabled'] as bool? ?? true,
        showGlanceStrip: j['showGlanceStrip'] as bool? ?? true,
        dynamicIslandForAllAlerts:
            j['dynamicIslandForAllAlerts'] as bool? ?? true,
        hydrationRemindersEnabled:
            j['hydrationRemindersEnabled'] as bool? ?? true,
        sideStoreReminderEnabled:
            j['sideStoreReminderEnabled'] as bool? ?? false,
        sideStoreRefreshedAt: j['sideStoreRefreshedAt'] != null
            ? DateTime.tryParse(j['sideStoreRefreshedAt'] as String)
            : null,
        useLbs: j['useLbs'] as bool? ?? false,
        dailyWaterGoalMl: (j['dailyWaterGoalMl'] as num?)?.toInt() ?? 2200,
        dailyProteinGoalG: (j['dailyProteinGoalG'] as num?)?.toInt() ?? 130,
        dailyBudget: (j['dailyBudget'] as num?)?.toDouble() ?? 45.0,
        currencySymbol: j['currencySymbol'] as String? ?? '\$',
        pinCode: j['pinCode'] as String?,
        lockJournal: j['lockJournal'] as bool? ?? false,
        lockMoney: j['lockMoney'] as bool? ?? false,
        hiddenSubtabs: (j['hiddenSubtabs'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
        lastWeeklyReviewDateKey: j['lastWeeklyReviewDateKey'] as String?,
      );
}
