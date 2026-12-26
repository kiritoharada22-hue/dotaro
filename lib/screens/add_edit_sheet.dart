import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:uuid/uuid.dart';

import '../domain/models.dart';
import '../domain/quick_add_parser.dart';
import '../domain/repeat_engine.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';
import 'timetable_scan_screen.dart';

/// Morphing Clay Composer — opens seamlessly from the '+' pill (via ClayMorphRoute).
/// Houses natural-language Quick Add + Voice, Templates, Timetable Scan, and the
/// clean Title + Time capture form (with smooth expandable "More" details).
class AddEditItemSheet extends StatefulWidget {
  const AddEditItemSheet({
    super.key,
    required this.controller,
    this.existing,
    this.initialType,
    this.initialDate,
  });

  final TempoController controller;
  final TempoItemModel? existing;
  final ItemType? initialType;
  final DateTime? initialDate;

  static Future<TempoItemModel?> show(
    BuildContext context, {
    required TempoController controller,
    TempoItemModel? existing,
    ItemType? initialType,
    DateTime? initialDate,
    Color? sourceColor,
    double sourceRadius = 26,
  }) {
    final p = TempoPalette.of(context);
    return ClayMorphRoute.pushFromContext<TempoItemModel>(
      originContext: context,
      sourceColor: sourceColor ?? p.claySurface,
      sourceRadius: sourceRadius,
      builder: (ctx) => AddEditItemSheet(
        controller: controller,
        existing: existing,
        initialType: initialType,
        initialDate: initialDate,
      ),
    );
  }

  @override
  State<AddEditItemSheet> createState() => _AddEditItemSheetState();
}

class _AddEditItemSheetState extends State<AddEditItemSheet> {
  static const _uuid = Uuid();

  late ItemType _type;
  late TextEditingController _titleCtrl;
  late TextEditingController _quickCtrl;
  late TextEditingController _notesCtrl;
  late DateTime _primaryDate;
  late TimeOfDay _primaryTime;
  TimeOfDay? _endTime;
  DateTime? _startByAt;
  RepeatFrequency _freq = RepeatFrequency.none;
  int _repeatInterval = 1;
  DateTime? _repeatEndDate;
  List<int> _weekdays = [];
  ItemPriority _priority = ItemPriority.medium;

  late List<Subtask> _subtasks;
  late List<RoutineStep> _routineSteps;
  late List<ItemLink> _links;
  late List<ItemAttachment> _attachments;
  LocationReminder? _locationReminder;

  bool _showMore = false;
  bool _saveToInbox = false;
  bool _listeningVoice = false;
  String? _titleError;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final now = DateTime.now();
    final baseDay = widget.initialDate ?? now;

    _type = e?.type ?? widget.initialType ?? ItemType.schedule;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _quickCtrl = TextEditingController();
    _notesCtrl = TextEditingController(text: e?.notes ?? '');

    final initialDt = e != null
        ? (e.type == ItemType.deadline ? e.dueAt : e.startAt) ?? baseDay
        : DateTime(
            baseDay.year,
            baseDay.month,
            baseDay.day,
            (now.hour + 1).clamp(8, 21),
            0,
          );

    _primaryDate = RepeatEngine.dateOnly(initialDt);
    _primaryTime = TimeOfDay(hour: initialDt.hour, minute: initialDt.minute);

    if (e?.endAt != null) {
      _endTime = TimeOfDay(hour: e!.endAt!.hour, minute: e.endAt!.minute);
    } else {
      final endDt = initialDt.add(const Duration(minutes: 60));
      _endTime = TimeOfDay(hour: endDt.hour, minute: endDt.minute);
    }

    _startByAt = e?.startByAt;
    _freq = e?.repeatRule.frequency ??
        (_type == ItemType.routine
            ? RepeatFrequency.daily
            : RepeatFrequency.none);
    _repeatInterval = e?.repeatRule.interval ??
        (_freq == RepeatFrequency.biweekly ? 2 : 1);
    _repeatEndDate = e?.repeatRule.endDate;
    _weekdays = List<int>.from(e?.repeatRule.weekdays ?? []);
    _priority = e?.priority ?? ItemPriority.medium;

    _subtasks = List<Subtask>.from(e?.subtasks ?? const []);
    _routineSteps = List<RoutineStep>.from(e?.routineSteps ?? const []);
    _links = List<ItemLink>.from(e?.links ?? const []);
    _attachments = List<ItemAttachment>.from(e?.attachments ?? const []);
    _locationReminder = e?.locationReminder;

    _saveToInbox = e?.isInbox ?? false;
    _showMore = e != null;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _quickCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  DateTime get _composedPrimary => DateTime(
        _primaryDate.year,
        _primaryDate.month,
        _primaryDate.day,
        _primaryTime.hour,
        _primaryTime.minute,
      );

  DateTime? get _composedEnd {
    if (_type != ItemType.schedule || _endTime == null) return null;
    final e = DateTime(
      _primaryDate.year,
      _primaryDate.month,
      _primaryDate.day,
      _endTime!.hour,
      _endTime!.minute,
    );
    return e.isAfter(_composedPrimary)
        ? e
        : _composedPrimary.add(const Duration(minutes: 45));
  }

  String? get _scheduleClashLabel {
    if (_type != ItemType.schedule || _saveToInbox) return null;
    final candidate = _buildModel();
    final others =
        widget.controller.items.where((i) => i.id != candidate.id).toList();
    final checkDays = _freq == RepeatFrequency.none ? 1 : 14;
    for (var offset = 0; offset < checkDays; offset++) {
      final day = _primaryDate.add(Duration(days: offset));
      if (!RepeatEngine.occursOn(candidate, day)) continue;
      final dayOccs = RepeatEngine.schedulesForDay([...others, candidate], day);
      if (RepeatEngine.clashingItemIds(dayOccs).contains(candidate.id)) {
        return offset == 0
            ? 'Overlaps another schedule on this day.'
            : 'Overlaps another schedule on ${DateFormat('EEE, d MMM').format(day)}.';
      }
    }
    return null;
  }

  TempoItemModel _buildModel() {
    final now = DateTime.now();
    final isUndatedInbox = _saveToInbox && _type != ItemType.routine;
    final primary = _composedPrimary;
    final effectiveInterval = _freq == RepeatFrequency.biweekly
        ? (_repeatInterval < 2 ? 2 : _repeatInterval)
        : _repeatInterval.clamp(1, 12);
    final repeat = RepeatRule(
      frequency: _freq,
      interval: effectiveInterval,
      weekdays: _weekdays,
      endDate: _repeatEndDate,
    );

    return TempoItemModel(
      id: widget.existing?.id ?? _uuid.v4(),
      type: _type,
      title: _titleCtrl.text.trim(),
      notes: _notesCtrl.text.trim(),
      startAt: isUndatedInbox || _type == ItemType.deadline ? null : primary,
      endAt: isUndatedInbox ? null : _composedEnd,
      dueAt: isUndatedInbox || _type != ItemType.deadline ? null : primary,
      startByAt:
          isUndatedInbox || _type != ItemType.deadline ? null : _startByAt,
      repeatRule:
          isUndatedInbox || _type == ItemType.deadline
              ? const RepeatRule()
              : repeat,
      priority: _priority,
      status: widget.existing?.status ?? ItemStatus.active,
      snoozedUntil: widget.existing?.snoozedUntil,
      subtasks: _subtasks,
      routineSteps: _routineSteps,
      links: _links,
      attachments: _attachments,
      locationReminder: _locationReminder,
      externalCalendarId: widget.existing?.externalCalendarId,
      updatedAt: now,
    );
  }

  Future<void> _submitQuickPhrase() async {
    final phrase = _quickCtrl.text.trim();
    if (phrase.isEmpty) return;
    final created = await widget.controller.quickAdd(phrase);
    if (mounted) Navigator.of(context).pop(created);
  }

  Future<void> _save({bool alsoSaveTemplate = false}) async {
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _titleError = 'Give this item a short title');
      return;
    }
    final model = _buildModel();
    await widget.controller.saveItem(model);
    if (alsoSaveTemplate) {
      await widget.controller.saveAsTemplate(model);
    }
    if (mounted) Navigator.of(context).pop(model);
  }

  Future<void> _toggleVoice() async {
    if (_listeningVoice) {
      await widget.controller.voiceService.stop();
      setState(() => _listeningVoice = false);
      return;
    }
    setState(() => _listeningVoice = true);
    final started = await widget.controller.voiceService.startListening(
      onResult: (transcript, isFinal) {
        if (!mounted) return;
        final parsed = QuickAddParser.parse(transcript);
        setState(() {
          _titleCtrl.text = parsed.title;
          _titleError = null;
          _type = parsed.type;
          _priority = parsed.priority;
          _freq = parsed.repeatRule.frequency;
          _repeatInterval = parsed.repeatRule.interval;
          _weekdays = List<int>.from(parsed.repeatRule.weekdays);
          final dt = parsed.dueAt ?? parsed.startAt;
          if (dt != null) {
            _primaryDate = RepeatEngine.dateOnly(dt);
            _primaryTime = TimeOfDay(hour: dt.hour, minute: dt.minute);
          }
          if (parsed.endAt != null) {
            _endTime = TimeOfDay(
              hour: parsed.endAt!.hour,
              minute: parsed.endAt!.minute,
            );
          }
          if (isFinal) _listeningVoice = false;
        });
      },
    );
    if (!started && mounted) {
      setState(() => _listeningVoice = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Voice capture unavailable here — type naturally in Quick Add instead.',
          ),
        ),
      );
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: _primaryDate,
      firstDate: DateTime(2023),
      lastDate: DateTime(2035),
    );
    if (picked != null) setState(() => _primaryDate = picked);
  }

  Future<void> _pickTime({bool isEnd = false}) async {
    final picked = await showTimePicker(
      context: context,
      useRootNavigator: false,
      initialTime: isEnd ? (_endTime ?? _primaryTime) : _primaryTime,
    );
    if (picked != null) {
      setState(() {
        if (isEnd) {
          _endTime = picked;
        } else {
          _primaryTime = picked;
        }
      });
    }
  }

  Future<void> _pickStartBy() async {
    final d = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: _startByAt ?? _primaryDate.subtract(const Duration(days: 1)),
      firstDate: DateTime(2023),
      lastDate: DateTime(2035),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      useRootNavigator: false,
      initialTime: _startByAt != null
          ? TimeOfDay(hour: _startByAt!.hour, minute: _startByAt!.minute)
          : const TimeOfDay(hour: 10, minute: 0),
    );
    if (t == null) return;
    setState(() {
      _startByAt = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    });
  }

  Future<void> _addSubtaskDialog() async {
    final ctrl = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Subtask'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'e.g. Outline section 1'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (title != null && title.isNotEmpty) {
      setState(() => _subtasks.add(Subtask(id: _uuid.v4(), title: title)));
    }
  }

  Future<void> _addRoutineStepDialog() async {
    final titleCtrl = TextEditingController();
    final minsCtrl = TextEditingController(text: '5');
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Step Timer'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Step name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: minsCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Minutes'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      final mins = (int.tryParse(minsCtrl.text.trim()) ?? 5).clamp(1, 180);
      setState(() {
        _routineSteps.add(
          RoutineStep(
            id: _uuid.v4(),
            title: titleCtrl.text.trim(),
            durationSeconds: mins * 60,
          ),
        );
      });
    }
  }

  Future<void> _addLinkDialog() async {
    final labelCtrl = TextEditingController();
    final urlCtrl = TextEditingController(text: 'https://');
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Attach Link'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: labelCtrl,
              decoration: const InputDecoration(labelText: 'Label'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: urlCtrl,
              decoration: const InputDecoration(labelText: 'URL'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok == true && urlCtrl.text.trim().isNotEmpty) {
      setState(() {
        _links.add(
          ItemLink(
            label: labelCtrl.text.trim().isEmpty
                ? urlCtrl.text.trim()
                : labelCtrl.text.trim(),
            url: urlCtrl.text.trim(),
          ),
        );
      });
    }
  }

  Future<void> _pickAttachment() async {
    try {
      final f = await FilePicker.pickFile();
      if (f != null) {
        setState(() {
          _attachments.add(
            ItemAttachment(
              name: f.name,
              path: f.path ?? f.name,
              mimeType: f.extension ?? 'file',
            ),
          );
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Attachment picker skipped: $e')),
        );
      }
    }
  }

  Future<void> _configureLocationDialog() async {
    final labelCtrl = TextEditingController(
      text: _locationReminder?.label ?? 'Campus / Office',
    );
    final latCtrl = TextEditingController(
      text: (_locationReminder?.lat ?? -6.2000).toStringAsFixed(5),
    );
    final lngCtrl = TextEditingController(
      text: (_locationReminder?.lng ?? 106.8167).toStringAsFixed(5),
    );
    final radCtrl = TextEditingController(
      text: (_locationReminder?.radiusMeters ?? 200).round().toString(),
    );
    var onEnter = _locationReminder?.triggerOnEnter ?? true;

    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Location Reminder'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: labelCtrl,
                  decoration: const InputDecoration(labelText: 'Place name'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: latCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        decoration: const InputDecoration(labelText: 'Lat'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: lngCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        decoration: const InputDecoration(labelText: 'Lng'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () async {
                    final (okGps, msg, lat, lng) = await widget
                        .controller.locationService
                        .captureCurrentLocation();
                    if (okGps && lat != null && lng != null) {
                      setDlg(() {
                        latCtrl.text = lat.toStringAsFixed(5);
                        lngCtrl.text = lng.toStringAsFixed(5);
                      });
                    } else if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx)
                          .showSnackBar(SnackBar(content: Text(msg)));
                    }
                  },
                  icon: const Icon(LucideIcons.locateFixed, size: 16),
                  label: const Text('Use Current GPS'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: radCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Radius (meters)'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title:
                      Text(onEnter ? 'Trigger on arrival' : 'Trigger on leave'),
                  value: onEnter,
                  onChanged: (v) => setDlg(() => onEnter = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      setState(() {
        _locationReminder = LocationReminder(
          label: labelCtrl.text.trim().isEmpty
              ? 'Saved Place'
              : labelCtrl.text.trim(),
          lat: double.tryParse(latCtrl.text) ?? -6.2,
          lng: double.tryParse(lngCtrl.text) ?? 106.8167,
          radiusMeters: (double.tryParse(radCtrl.text) ?? 200).clamp(50, 5000),
          triggerOnEnter: onEnter,
        );
      });
    }
  }

  String _assetForType(ItemType t) => switch (t) {
        ItemType.schedule => 'clay_schedule.png',
        ItemType.deadline => 'clay_deadline.png',
        ItemType.routine => 'clay_routine.png',
      };

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final accent = p.colorForType(_type.key);
    final clashLabel = _scheduleClashLabel;

    return Scaffold(
      body: AmbientMeshBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              // Clean editorial top bar
              Row(
                children: [
                  ClayIconButton(
                    icon: LucideIcons.x,
                    tooltip: 'Close',
                    size: 42,
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.existing == null ? 'New Entry' : 'Edit Entry',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 280),
                    transitionBuilder: (child, anim) => ScaleTransition(
                      scale: anim,
                      child: FadeTransition(opacity: anim, child: child),
                    ),
                    child: ClaySculpture(
                      key: ValueKey<ItemType>(_type),
                      assetName: _assetForType(_type),
                      fallbackIcon: TypeBadge.iconFor(_type.key),
                      fallbackColor: accent,
                      size: 46,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Natural-language Quick Add + Voice + Templates + Timetable Scan (for new items)
              if (widget.existing == null) ...[
                ClayCard(
                  borderRadius: 24,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _quickCtrl,
                              onSubmitted: (_) => _submitQuickPhrase(),
                              decoration: InputDecoration(
                                hintText: 'Report due Fri 5pm',
                                isDense: true,
                                prefixIcon: Icon(
                                  LucideIcons.sparkles,
                                  size: 16,
                                  color: accent,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ClayIconButton(
                            icon: _listeningVoice
                                ? LucideIcons.micOff
                                : LucideIcons.mic,
                            tooltip: 'Speak title & time',
                            size: 42,
                            color: _listeningVoice ? p.danger : p.clayWell,
                            iconColor: _listeningVoice
                                ? Colors.white
                                : p.textPrimary,
                            filled: _listeningVoice,
                            onPressed: _toggleVoice,
                          ),
                          const SizedBox(width: 6),
                          TapRegion(
                            groupId: EditableText,
                            child: ClayIconButton(
                              icon: LucideIcons.arrowUp,
                              tooltip: 'Quick add',
                              size: 42,
                              color: accent,
                              filled: true,
                              onPressed: _submitQuickPhrase,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ...widget.controller.templates.take(2).map(
                                (tpl) => ClayChip(
                                  label: tpl.name,
                                  icon: LucideIcons.bookmark,
                                  selected: false,
                                  color: p.colorForType(tpl.itemType.key),
                                  onTap: () async {
                                    final created = await widget.controller
                                        .createFromTemplate(tpl);
                                    if (context.mounted) {
                                      Navigator.pop(context, created);
                                    }
                                  },
                                ),
                              ),
                          ClayChip(
                            label: 'Scan Timetable',
                            icon: LucideIcons.camera,
                            selected: false,
                            color: p.schedule,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => TimetableScanScreen(
                                  controller: widget.controller,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],

              // Gliding Clay-Taffy Type Switcher
              ClayMorphSegmentBar(
                labels: const ['Schedule', 'Deadline', 'Routine'],
                selectedIndex: _type.index,
                activeColor: accent,
                onSelected: (idx) {
                  final next = ItemType.values[idx];
                  setState(() {
                    _type = next;
                    if (next == ItemType.routine) {
                      _saveToInbox = false;
                      if (_freq == RepeatFrequency.none) {
                        _freq = RepeatFrequency.daily;
                      }
                    }
                  });
                },
              ),
              const SizedBox(height: 16),

              // Minimal Title + Time card (< 10 seconds to save)
              ClayCard(
                borderRadius: 26,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _titleCtrl,
                      textInputAction: TextInputAction.done,
                      onChanged: (_) {
                        if (_titleError != null) {
                          setState(() => _titleError = null);
                        }
                      },
                      onSubmitted: (_) => _save(),
                      decoration: InputDecoration(
                        labelText: 'Title',
                        hintText: _type == ItemType.deadline
                            ? 'e.g. Submit architecture report'
                            : _type == ItemType.routine
                                ? 'e.g. Read 20 minutes'
                                : 'e.g. Team design review',
                        errorText: _titleError,
                      ),
                    ),
                    if (_type != ItemType.routine) ...[
                      const SizedBox(height: 12),
                      ClayChip(
                        label: _saveToInbox
                            ? 'Saving to Brain Dump Inbox (no date)'
                            : 'Save to Inbox (pick date later)',
                        icon: LucideIcons.inbox,
                        selected: _saveToInbox,
                        color: p.warning,
                        onTap: () =>
                            setState(() => _saveToInbox = !_saveToInbox),
                      ),
                    ],
                    AnimatedSize(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeInOutCubic,
                      child: (_saveToInbox && _type != ItemType.routine)
                          ? const SizedBox.shrink()
                          : Column(
                              children: [
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ClayWell(
                                        borderRadius: 18,
                                        padding: EdgeInsets.zero,
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(18),
                                          onTap: _pickDate,
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 12,
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(LucideIcons.calendar,
                                                    size: 16, color: accent),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        _type ==
                                                                ItemType
                                                                    .deadline
                                                            ? 'Due date'
                                                            : 'Date',
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .labelSmall,
                                                      ),
                                                      Text(
                                                        DateFormat('EEE, d MMM')
                                                            .format(
                                                                _primaryDate),
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .titleSmall,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: ClayWell(
                                        borderRadius: 18,
                                        padding: EdgeInsets.zero,
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(18),
                                          onTap: () => _pickTime(),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 12,
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(LucideIcons.clock,
                                                    size: 16, color: accent),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        _type ==
                                                                ItemType
                                                                    .deadline
                                                            ? 'Due time'
                                                            : 'Time',
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .labelSmall,
                                                      ),
                                                      Text(
                                                        _primaryTime
                                                            .format(context),
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .titleSmall,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                    ),
                    if (clashLabel != null) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Icon(LucideIcons.triangleAlert,
                              size: 15, color: p.danger),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              clashLabel,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: p.danger),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Smooth Morphing "More" Accordion
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => setState(() => _showMore = !_showMore),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _showMore
                            ? LucideIcons.chevronUp
                            : LucideIcons.slidersHorizontal,
                        size: 16,
                        color: accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _showMore
                              ? 'Hide details'
                              : 'More options (repeat, priority, subtasks, steps, links, place)',
                          style: Theme.of(context)
                              .textTheme
                              .labelLarge
                              ?.copyWith(color: accent),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              AnimatedSize(
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeInOutCubicEmphasized,
                child: _showMore
                    ? ClayCard(
                        borderRadius: 26,
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_type == ItemType.schedule) ...[
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                leading: Icon(LucideIcons.clockArrowUp,
                                    size: 18, color: accent),
                                title: const Text('End time'),
                                trailing: Text(
                                  (_endTime ?? _primaryTime).format(context),
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                onTap: () => _pickTime(isEnd: true),
                              ),
                              const Divider(height: 16),
                            ],
                            if (_type != ItemType.deadline) ...[
                              Text('Repeat',
                                  style:
                                      Theme.of(context).textTheme.labelLarge),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: RepeatFrequency.values
                                    .map(
                                      (f) => ClayChip(
                                        label: f.label,
                                        selected: _freq == f,
                                        color: accent,
                                        onTap: () => setState(() {
                                          _freq = f;
                                          if (f == RepeatFrequency.biweekly &&
                                              _repeatInterval < 2) {
                                            _repeatInterval = 2;
                                          } else if (f ==
                                              RepeatFrequency.none) {
                                            _repeatEndDate = null;
                                          }
                                        }),
                                      ),
                                    )
                                    .toList(),
                              ),
                              if (_freq != RepeatFrequency.none &&
                                  _freq != RepeatFrequency.weekdays) ...[
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Text(
                                      'Every',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium,
                                    ),
                                    const SizedBox(width: 10),
                                    ClayIconButton(
                                      icon: LucideIcons.minus,
                                      tooltip: 'Decrease interval',
                                      size: 36,
                                      onPressed: _repeatInterval > 1
                                          ? () => setState(
                                                () => _repeatInterval--,
                                              )
                                          : null,
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      child: Text(
                                        '$_repeatInterval',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                    ),
                                    ClayIconButton(
                                      icon: LucideIcons.plus,
                                      tooltip: 'Increase interval',
                                      size: 36,
                                      onPressed: _repeatInterval < 12
                                          ? () => setState(
                                                () => _repeatInterval++,
                                              )
                                          : null,
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      _freq == RepeatFrequency.daily
                                          ? (_repeatInterval == 1
                                              ? 'day'
                                              : 'days')
                                          : _freq == RepeatFrequency.monthly
                                              ? (_repeatInterval == 1
                                                  ? 'month'
                                                  : 'months')
                                              : (_repeatInterval == 1
                                                  ? 'week'
                                                  : 'weeks'),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium,
                                    ),
                                  ],
                                ),
                              ],
                              if (_freq != RepeatFrequency.none) ...[
                                const SizedBox(height: 6),
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  leading: Icon(LucideIcons.calendarOff,
                                      size: 17, color: accent),
                                  title: Text(
                                    _repeatEndDate == null
                                        ? 'Repeat ends: Never'
                                        : 'Repeat ends: ${DateFormat('d MMM yyyy').format(_repeatEndDate!)}',
                                  ),
                                  trailing: _repeatEndDate != null
                                      ? IconButton(
                                          icon: const Icon(LucideIcons.x,
                                              size: 16),
                                          onPressed: () => setState(
                                              () => _repeatEndDate = null),
                                        )
                                      : const Icon(LucideIcons.chevronRight,
                                          size: 16),
                                  onTap: () async {
                                    final picked = await showDatePicker(
                                      context: context,
                                      useRootNavigator: false,
                                      initialDate: _repeatEndDate ??
                                          _primaryDate
                                              .add(const Duration(days: 60)),
                                      firstDate: _primaryDate,
                                      lastDate: DateTime(2036),
                                    );
                                    if (picked != null) {
                                      setState(() => _repeatEndDate = picked);
                                    }
                                  },
                                ),
                              ],
                              if (_freq == RepeatFrequency.weekly ||
                                  _freq == RepeatFrequency.biweekly ||
                                  _freq == RepeatFrequency.custom) ...[
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: const [
                                    (1, 'Mon'),
                                    (2, 'Tue'),
                                    (3, 'Wed'),
                                    (4, 'Thu'),
                                    (5, 'Fri'),
                                    (6, 'Sat'),
                                    (7, 'Sun'),
                                  ].map((pair) {
                                    final active = _weekdays.contains(pair.$1);
                                    return ClayChip(
                                      label: pair.$2,
                                      selected: active,
                                      color: accent,
                                      onTap: () {
                                        setState(() {
                                          if (active) {
                                            _weekdays.remove(pair.$1);
                                          } else {
                                            _weekdays.add(pair.$1);
                                          }
                                        });
                                      },
                                    );
                                  }).toList(),
                                ),
                              ],
                              const SizedBox(height: 16),
                            ],
                            if (_type == ItemType.deadline) ...[
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                leading: Icon(LucideIcons.bellRing,
                                    size: 18, color: accent),
                                title: Text(
                                  _startByAt == null
                                      ? 'Add "Start by" reminder'
                                      : 'Start by ${DateFormat('d MMM, HH:mm').format(_startByAt!)}',
                                ),
                                trailing: _startByAt != null
                                    ? IconButton(
                                        icon: const Icon(LucideIcons.x,
                                            size: 16),
                                        onPressed: () =>
                                            setState(() => _startByAt = null),
                                      )
                                    : const Icon(LucideIcons.chevronRight,
                                        size: 16),
                                onTap: _pickStartBy,
                              ),
                              const Divider(height: 16),
                            ],
                            Text('Priority',
                                style: Theme.of(context).textTheme.labelLarge),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: ItemPriority.values
                                  .map(
                                    (pr) => ClayChip(
                                      label: pr.label,
                                      selected: _priority == pr,
                                      color: pr == ItemPriority.urgent
                                          ? p.danger
                                          : accent,
                                      onTap: () =>
                                          setState(() => _priority = pr),
                                    ),
                                  )
                                  .toList(),
                            ),
                            const SizedBox(height: 14),
                            if (_type == ItemType.deadline) ...[
                              Row(
                                children: [
                                  Text('Subtasks',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge),
                                  const Spacer(),
                                  TextButton.icon(
                                    onPressed: _addSubtaskDialog,
                                    icon: const Icon(LucideIcons.plus, size: 15),
                                    label: const Text('Add'),
                                  ),
                                ],
                              ),
                              ..._subtasks.map(
                                (s) => ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: Checkbox(
                                    value: s.done,
                                    onChanged: (v) {
                                      setState(() {
                                        _subtasks = _subtasks
                                            .map((e) => e.id == s.id
                                                ? e.copyWith(done: v ?? false)
                                                : e)
                                            .toList();
                                      });
                                    },
                                  ),
                                  title: Text(s.title),
                                  trailing: IconButton(
                                    icon:
                                        const Icon(LucideIcons.trash2, size: 15),
                                    onPressed: () => setState(() => _subtasks
                                        .removeWhere((e) => e.id == s.id)),
                                  ),
                                ),
                              ),
                            ],
                            if (_type == ItemType.routine) ...[
                              Row(
                                children: [
                                  Text('Step timers',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge),
                                  const Spacer(),
                                  TextButton.icon(
                                    onPressed: _addRoutineStepDialog,
                                    icon:
                                        const Icon(LucideIcons.timer, size: 15),
                                    label: const Text('Add step'),
                                  ),
                                ],
                              ),
                              ..._routineSteps.map(
                                (st) => ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(st.title),
                                  subtitle: Text(st.formattedDuration),
                                  trailing: IconButton(
                                    icon:
                                        const Icon(LucideIcons.trash2, size: 15),
                                    onPressed: () => setState(() =>
                                        _routineSteps
                                            .removeWhere((e) => e.id == st.id)),
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            TextField(
                              controller: _notesCtrl,
                              maxLines: 3,
                              decoration: const InputDecoration(
                                labelText: 'Notes',
                                hintText: 'Context, room, links...',
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ClayChip(
                                  label: 'Link (${_links.length})',
                                  icon: LucideIcons.link,
                                  selected: _links.isNotEmpty,
                                  color: p.accent,
                                  onTap: _addLinkDialog,
                                ),
                                ClayChip(
                                  label: 'File (${_attachments.length})',
                                  icon: LucideIcons.paperclip,
                                  selected: _attachments.isNotEmpty,
                                  color: p.accentSecondary,
                                  onTap: _pickAttachment,
                                ),
                                ClayChip(
                                  label: _locationReminder == null
                                      ? 'Location'
                                      : _locationReminder!.label,
                                  icon: LucideIcons.mapPin,
                                  selected: _locationReminder != null,
                                  color: p.routine,
                                  onTap: _configureLocationDialog,
                                ),
                              ],
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),

              const SizedBox(height: 20),
              Row(
                children: [
                  if (_showMore) ...[
                    Expanded(
                      child: ClayButton(
                        label: 'Save Template',
                        color: p.accent,
                        compact: true,
                        onPressed: () => _save(alsoSaveTemplate: true),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: ClayButton(
                      label: widget.existing == null
                          ? 'Save Entry'
                          : 'Update Entry',
                      icon: LucideIcons.check,
                      color: accent,
                      expanded: true,
                      onPressed: () => _save(),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
