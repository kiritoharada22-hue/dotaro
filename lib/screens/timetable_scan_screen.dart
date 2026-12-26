import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../domain/models.dart';
import '../domain/quick_add_parser.dart';
import '../state/tempo_controller.dart';
import '../theme/tempo_theme.dart';
import '../widgets/clay_glass.dart';
import '../widgets/clay_motion.dart';

/// Timetable Photo Scanner & Batch Schedule Importer.
class TimetableScanScreen extends StatefulWidget {
  const TimetableScanScreen({super.key, required this.controller});

  final TempoController controller;

  @override
  State<TimetableScanScreen> createState() => _TimetableScanScreenState();
}

class _TimetableScanScreenState extends State<TimetableScanScreen> {
  final TextEditingController _textCtrl = TextEditingController(
    text:
        'Mon Wed 09:00-10:30 Linear Algebra\nTue Thu 13:00-14:30 Mobile App Studio\nFri 10:00-12:00 Physics Lab biweekly',
  );
  Uint8List? _imageBytes;
  String? _status;
  bool _extracting = false;
  List<TempoItemModel> _preview = const [];

  @override
  void initState() {
    super.initState();
    _reparse();
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  void _reparse() {
    setState(() {
      _preview = TimetableParser.parseLines(_textCtrl.text);
    });
  }

  Future<void> _pickPhoto({required bool fromCamera}) async {
    final file = await widget.controller.timetablePhotoService
        .pickImage(fromCamera: fromCamera);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      _imageBytes = bytes;
      _extracting = true;
      _status = 'Reading timetable photo...';
    });

    final (ok, textOrHint) = await widget.controller.timetablePhotoService
        .extractTextWithEndpoint(
      image: file,
      settings: widget.controller.settings,
    );

    if (!mounted) return;
    setState(() {
      _extracting = false;
      if (ok) {
        _textCtrl.text = textOrHint;
        _status = 'Extracted schedule lines from photo.';
        _reparse();
      } else {
        _status = textOrHint;
      }
    });
  }

  Future<void> _importAll() async {
    if (_preview.isEmpty) return;
    final count = await widget.controller.importTimetableItems(_preview);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Imported $count timetable schedules into Dotaro.')),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final tf = DateFormat('HH:mm');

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
                      'Timetable Scan',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                  const ClaySculpture(
                    assetName: 'clay_camera.png',
                    fallbackIcon: LucideIcons.camera,
                    fallbackColor: Color(0xFF4A7FB5),
                    size: 46,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              GlassSurface(
                strong: true,
                tint: p.scheduleCard,
                borderRadius: 28,
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Capture or pick a class or work timetable photo, then review the extracted repeating events.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        ClayButton(
                          label: 'Pick Photo',
                          icon: LucideIcons.image,
                          color: p.schedule,
                          compact: true,
                          loading: _extracting,
                          onPressed: () => _pickPhoto(fromCamera: false),
                        ),
                        ClayButton(
                          label: 'Take Photo',
                          icon: LucideIcons.camera,
                          color: p.claySurfaceElevated,
                          textColor: p.textPrimary,
                          compact: true,
                          loading: _extracting,
                          onPressed: () => _pickPhoto(fromCamera: true),
                        ),
                      ],
                    ),
                    if (_imageBytes != null) ...[
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Image.memory(
                          _imageBytes!,
                          height: 160,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ],
                    if (_status != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _status!,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: p.schedule),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              ClayCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Editable Timetable Lines',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _textCtrl,
                      maxLines: 5,
                      onChanged: (_) => _reparse(),
                      decoration: const InputDecoration(
                        hintText: 'Mon Wed 09:00-10:30 Design Class',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              Text(
                'Ready to Import (${_preview.length})',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),

              ..._preview.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ClayCard(
                    accentColor: p.schedule,
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Icon(LucideIcons.calendarClock, color: p.schedule),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.title,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                '${item.startAt != null ? tf.format(item.startAt!) : ''}'
                                '${item.endAt != null ? '–${tf.format(item.endAt!)}' : ''} · ${item.repeatRule.summary}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              ClayButton(
                label: 'Import ${_preview.length} Schedules',
                icon: LucideIcons.download,
                color: p.schedule,
                expanded: true,
                onPressed: _preview.isEmpty ? null : _importAll,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
