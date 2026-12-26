import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/app_database.dart';
import 'domain/models.dart';
import 'domain/repeat_engine.dart';
import 'screens/add_edit_sheet.dart';
import 'screens/all_items_screen.dart';
import 'screens/calendar_screen.dart';
import 'screens/focus_screen.dart';
import 'screens/item_detail_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/today_screen.dart';
import 'services/clay_shader_loader.dart';
import 'services/sound_haptics.dart';
import 'services/widget_sync_service.dart';
import 'state/tempo_controller.dart';
import 'theme/tempo_theme.dart';
import 'widgets/clay_glass.dart';
import 'widgets/clay_motion.dart';
import 'widgets/dotaro_opening_morph.dart';

/// Background isolate callback for Android interactive Routine Checklist Widget:
/// toggles routine done/undone directly in Drift & refreshes all home widgets
/// without opening the app!
@pragma('vm:entry-point')
Future<void> tempoHomeWidgetInteractivityCallback(Uri? uri) async {
  if (uri == null || uri.host != 'toggle_routine') return;
  final routineId = uri.queryParameters['id'];
  if (routineId == null || routineId.isEmpty) return;

  WidgetsFlutterBinding.ensureInitialized();
  final db = AppDatabase();
  try {
    final now = DateTime.now();
    final key = RepeatEngine.dateKey(now);
    final comps = await db.getAllCompletions();
    final existing = comps
        .where((c) => c.itemId == routineId && c.dateKey == key)
        .firstOrNull;
    final nextState = existing?.state == CompletionState.done
        ? CompletionState.removed
        : CompletionState.done;
    await db.upsertCompletion(
      CompletionRecord(
        id: '${routineId}_$key',
        itemId: routineId,
        dateKey: key,
        state: nextState,
        completedAt: now,
        updatedAt: now,
      ),
    );
    if (nextState == CompletionState.done) {
      final all = await db.getAllItems();
      final match = all.where((i) => i.id == routineId).firstOrNull;
      if (match != null && match.snoozedUntil != null) {
        await db.upsertItem(
          match.copyWith(clearSnoozedUntil: true, updatedAt: now),
        );
      }
    }

    final prefs = await SharedPreferences.getInstance();
    var settings = const AppSettings();
    final raw = prefs.getString('tempo_app_settings_v1');
    if (raw != null) {
      try {
        settings = AppSettings.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      } catch (_) {}
    }

    final items = await db.getAllItems();
    final updatedComps = await db.getAllCompletions();
    await WidgetSyncService().syncToHomeWidgets(
      items: items,
      completions: updatedComps,
      settings: settings,
    );
  } catch (e) {
    debugPrint('HomeWidget interactivity error: $e');
  } finally {
    await db.close();
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LucideIcons.forceCompileTimeTreeShaking();

  await ClayShaderLoader.preload();
  if (!kIsWeb) {
    try {
      await HomeWidget.registerInteractivityCallback(
        tempoHomeWidgetInteractivityCallback,
      );
    } catch (_) {}
  }

  final db = AppDatabase();
  final controller = TempoController(db: db);
  await controller.initialize();

  runApp(TempoApp(controller: controller));
}

/// Global trigger allowing the user (or studio bar) to replay the silky
/// Dotaro opening morph animation anytime.
final ValueNotifier<int> dotaroMorphReplayTrigger = ValueNotifier<int>(0);

class TempoApp extends StatelessWidget {
  const TempoApp({super.key, required this.controller});

  final TempoController controller;

  @override
  Widget build(BuildContext context) {
    // Only listens to Settings changes (Theme/Preset/Frame) so routine ticks
    // never rebuild the entire MaterialApp tree!
    return ValueListenableBuilder<AppSettings>(
      valueListenable: controller.settingsListenable,
      builder: (context, settings, _) {
        final preset = TempoThemePreset.fromKey(settings.themePreset);
        return MaterialApp(
          title: 'Dotaro',
          debugShowCheckedModeBanner: false,
          scrollBehavior: const MaterialScrollBehavior().copyWith(
            dragDevices: {
              PointerDeviceKind.touch,
              PointerDeviceKind.mouse,
              PointerDeviceKind.trackpad,
              PointerDeviceKind.stylus,
            },
          ),
          themeAnimationDuration: const Duration(milliseconds: 220),
          themeMode: settings.themeMode,
          theme: TempoTheme.build(preset, Brightness.light),
          darkTheme: TempoTheme.build(preset, Brightness.dark),
          home: _ResponsivePreviewHost(
            controller: controller,
            child: DotaroOpeningMorph(
              replayListenable: dotaroMorphReplayTrigger,
              child: TempoHomeShell(controller: controller),
            ),
          ),
        );
      },
    );
  }
}

/// Minimal warm ceramic mobile studio frame on wide Web screens (> 580px).
/// Native edge-to-edge full screen on mobile devices & Android APK.
class _ResponsivePreviewHost extends StatelessWidget {
  const _ResponsivePreviewHost({
    required this.controller,
    required this.child,
  });

  final TempoController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final showFrame =
        kIsWeb && size.width > 580 && controller.settings.phoneFrameOnWeb;
    if (!showFrame) return child;

    final p = TempoPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final preset = TempoThemePreset.fromKey(controller.settings.themePreset);

    return Scaffold(
      body: AmbientMeshBackground(
        child: Column(
          children: [
            // Quiet, understated studio bar
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
              child: GlassSurface(
                borderRadius: 22,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: () {
                        SoundHaptics.tap();
                        dotaroMorphReplayTrigger.value++;
                      },
                      child: Tooltip(
                        message: 'Replay Dotaro opening morph',
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: Image.asset(
                            'assets/clay/app_icon.png',
                            width: 28,
                            height: 28,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Icon(
                              LucideIcons.clock,
                              size: 18,
                              color: p.schedule,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Dotaro',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '· ${preset.label}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(width: 12),
                    IconButton(
                      tooltip:
                          isDark ? 'Switch to Light' : 'Switch to Espresso Dark',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        SoundHaptics.tap();
                        controller.updateSettings(
                          controller.settings.copyWith(
                            themeMode:
                                isDark ? ThemeMode.light : ThemeMode.dark,
                          ),
                        );
                      },
                      icon: Icon(
                        isDark ? LucideIcons.sun : LucideIcons.moon,
                        size: 17,
                        color: p.textSecondary,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cycle Ceramic Palette',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        SoundHaptics.tap();
                        final idx = (TempoThemePreset.values.indexOf(preset) + 1) %
                            TempoThemePreset.values.length;
                        controller.updateSettings(
                          controller.settings.copyWith(
                            themePreset: TempoThemePreset.values[idx].name,
                          ),
                        );
                      },
                      icon: Icon(
                        LucideIcons.palette,
                        size: 17,
                        color: p.textSecondary,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Expand Fullscreen',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        SoundHaptics.tap();
                        controller.updateSettings(
                          controller.settings.copyWith(phoneFrameOnWeb: false),
                        );
                      },
                      icon: Icon(
                        LucideIcons.maximize2,
                        size: 16,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: Container(
                  width: 402,
                  height: (size.height - 92).clamp(620.0, 848.0),
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1D1D26)
                        : const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(48),
                    boxShadow: [
                      BoxShadow(
                        color: p.clayShadow.withValues(
                          alpha: isDark ? 0.55 : 0.30,
                        ),
                        blurRadius: 42,
                        offset: const Offset(0, 20),
                        spreadRadius: -6,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(40),
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        size: Size(
                          386,
                          (size.height - 108).clamp(604.0, 832.0),
                        ),
                        padding: const EdgeInsets.only(top: 12, bottom: 8),
                      ),
                      child: ScaffoldMessenger(
                        child: Navigator(
                          onGenerateRoute: (_) => MaterialPageRoute<void>(
                            builder: (_) => child,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TempoHomeShell extends StatefulWidget {
  const TempoHomeShell({super.key, required this.controller});

  final TempoController controller;

  @override
  State<TempoHomeShell> createState() => _TempoHomeShellState();
}

class _TempoHomeShellState extends State<TempoHomeShell>
    with WidgetsBindingObserver {
  int _tabIndex = 0;
  bool _dockMinimized = false;
  bool _userDragging = false;
  Timer? _restoreDockTimer;
  StreamSubscription<String>? _openItemSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _openItemSub = widget.controller.openItemStream.listen(_openItemFromNotif);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pending = widget.controller.consumePendingLaunchItemId();
      if (pending != null) _openItemFromNotif(pending);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _openItemSub?.cancel();
    _restoreDockTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.controller.onAppResumed();
    }
  }

  void _openItemFromNotif(String itemId) {
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ItemDetailScreen(
          controller: widget.controller,
          itemId: itemId,
        ),
      ),
    );
  }

  void _selectTab(int idx) {
    _expandDock();
    if (_tabIndex == idx) return;
    SoundHaptics.tap();
    setState(() => _tabIndex = idx);
  }

  void _expandDock() {
    _restoreDockTimer?.cancel();
    if (_dockMinimized && mounted) {
      setState(() => _dockMinimized = false);
    }
  }

  void _minimizeDockOnScroll() {
    if (!_dockMinimized && mounted) {
      setState(() => _dockMinimized = true);
    }
    _restoreDockTimer?.cancel();
    _restoreDockTimer = Timer(const Duration(milliseconds: 1150), () {
      if (mounted && !_userDragging && _dockMinimized) {
        setState(() => _dockMinimized = false);
      }
    });
  }

  bool _onScrollNotification(ScrollNotification notification) {
    // Only respond to primary vertical page scrolling (never horizontal carousels)
    if (notification.metrics.axis != Axis.vertical ||
        notification.metrics.maxScrollExtent <= 24) {
      return false;
    }

    if (notification is ScrollStartNotification) {
      if (notification.dragDetails != null) {
        _userDragging = true;
      }
    } else if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0;
      if (delta.abs() < 1.2) return false;
      // Scrolling UP immediately restores the full floating pill anywhere on the page!
      if (delta < -2.2 || notification.metrics.pixels <= 8) {
        _expandDock();
      } else if (delta > 1.4 && notification.metrics.pixels > 16) {
        // Scrolling DOWN smoothly folds into the 54×54 '+' orb!
        _minimizeDockOnScroll();
      }
    } else if (notification is ScrollEndNotification) {
      _userDragging = false;
      if (_dockMinimized) {
        _restoreDockTimer?.cancel();
        _restoreDockTimer = Timer(const Duration(milliseconds: 1100), () {
          if (mounted && !_userDragging && _dockMinimized) {
            setState(() => _dockMinimized = false);
          }
        });
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final focusNotice = widget.controller.consumeFocusNotice();
        if (focusNotice != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(focusNotice)),
              );
            }
          });
        }

        final showMiniFocus = widget.controller.focusHasActiveSession;

        return Scaffold(
          body: AmbientMeshBackground(
            child: Stack(
              children: [
                // Main page content wrapped in vertical scroll listener
                SafeArea(
                  bottom: false,
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onScrollNotification,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: child,
                      ),
                      child: KeyedSubtree(
                        key: ValueKey<int>(_tabIndex),
                        child: switch (_tabIndex) {
                          0 => TodayScreen(controller: widget.controller),
                          1 => CalendarScreen(controller: widget.controller),
                          2 => AllItemsScreen(controller: widget.controller),
                          _ => SettingsScreen(controller: widget.controller),
                        },
                      ),
                    ),
                  ),
                ),

                // Subtle bottom fade scrim (shrinks cleanly while dock is minimized)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 340),
                      curve: Curves.easeInOutCubicEmphasized,
                      height: _dockMinimized ? 44 : 80,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            p.canvasBgBottom.withValues(alpha: 0.0),
                            p.canvasBgBottom.withValues(alpha: 0.88),
                          ],
                          stops: const [0.0, 0.72],
                        ),
                      ),
                    ),
                  ),
                ),

                // Persistent Floating Mini Focus Timer Pill (visible across all tabs while Pomodoro runs!)
                if (showMiniFocus)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 92,
                    child: SafeArea(
                      top: false,
                      child: Center(
                        child: _FloatingMiniFocusPill(
                          controller: widget.controller,
                        ),
                      ),
                    ),
                  ),

                // Floating Centered-'+' Morphing Clay Pill Navbar
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
                      child: _MorphingClayDock(
                        selectedIndex: _tabIndex,
                        minimized: _dockMinimized,
                        onSelectTab: _selectTab,
                        onTapAdd: (fabCtx) {
                          _expandDock();
                          final palette = TempoPalette.of(fabCtx);
                          AddEditItemSheet.show(
                            fabCtx,
                            controller: widget.controller,
                            sourceColor: palette.deadline,
                            sourceRadius: 27,
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Persistent compact floating clay timer pill when a Focus Pomodoro sprint is active.
class _FloatingMiniFocusPill extends StatelessWidget {
  const _FloatingMiniFocusPill({required this.controller});

  final TempoController controller;

  String _fmt(int secs) {
    final m = (secs ~/ 60).toString().padLeft(2, '0');
    final s = (secs % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final accent = controller.focusIsBreak ? p.routine : p.deadline;
    final linked = controller.focusLinkedItem;
    final rem = controller.focusRemainingSeconds;
    final running = controller.focusRunning;

    return Builder(
      builder: (pillCtx) => ClayCard(
        borderRadius: 24,
        surfaceColor: controller.focusIsBreak ? p.routineCard : p.deadlineCard,
        accentColor: accent,
        elevation: 0.9,
        padding: const EdgeInsets.fromLTRB(14, 7, 8, 7),
        onTap: () {
          ClayMorphRoute.pushFromContext<void>(
            originContext: pillCtx,
            sourceColor:
                controller.focusIsBreak ? p.routineCard : p.deadlineCard,
            sourceRadius: 24,
            builder: (_) => FocusScreen(
              controller: controller,
              linkedItem: linked,
            ),
          );
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: running ? accent : p.textMuted,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              _fmt(rem),
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: accent,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (linked != null) ...[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 120),
                child: Text(
                  linked.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
            const SizedBox(width: 6),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: running ? 'Pause focus' : 'Resume focus',
              onPressed: () {
                SoundHaptics.tap();
                controller.toggleFocusStartPause();
              },
              icon: Icon(
                running ? LucideIcons.pause : LucideIcons.play,
                size: 16,
                color: accent,
              ),
            ),
            if (!running)
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Dismiss paused timer',
                onPressed: () {
                  SoundHaptics.tap();
                  controller.dismissFocusTimer();
                },
                icon: Icon(
                  LucideIcons.x,
                  size: 15,
                  color: p.textMuted,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Unified Centered-'+' Floating Ceramic Clay Pill Navbar:
/// - Full pill when resting/staying or scrolling up (~350×58):
///   [Today] [Calendar] [(+)] [All] [Settings] with gliding clay lozenge.
/// - While scrolling down, both side wings symmetrically tuck inward & fade
///   behind the centered '+' medallion, collapsing all the way down into an
///   ultra-minimal 54×54 porcelain-rimmed floating '+' orb.
class _MorphingClayDock extends StatefulWidget {
  const _MorphingClayDock({
    required this.selectedIndex,
    required this.minimized,
    required this.onSelectTab,
    required this.onTapAdd,
  });

  final int selectedIndex;
  final bool minimized;
  final ValueChanged<int> onSelectTab;
  final void Function(BuildContext fabCtx) onTapAdd;

  @override
  State<_MorphingClayDock> createState() => _MorphingClayDockState();
}

class _MorphingClayDockState extends State<_MorphingClayDock>
    with TickerProviderStateMixin {
  late final AnimationController _glideCtrl;
  late final AnimationController _morphCtrl;
  late double _fromSlot;
  late double _toSlot;
  bool _plusPressed = false;

  double _slotForTab(int tabIdx) =>
      (tabIdx < 2 ? tabIdx : tabIdx + 1).toDouble();

  @override
  void initState() {
    super.initState();
    _fromSlot = _slotForTab(widget.selectedIndex);
    _toSlot = _fromSlot;
    _glideCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
      value: 1.0,
    );
    _morphCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
      reverseDuration: const Duration(milliseconds: 400),
      value: widget.minimized ? 1.0 : 0.0,
    );
  }

  @override
  void didUpdateWidget(covariant _MorphingClayDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      _fromSlot = _currentSlot;
      _toSlot = _slotForTab(widget.selectedIndex);
      _glideCtrl.forward(from: 0.0);
    }
    if (oldWidget.minimized != widget.minimized) {
      if (widget.minimized) {
        _morphCtrl.forward();
      } else {
        _morphCtrl.reverse();
      }
    }
  }

  double get _currentSlot {
    final t = Curves.easeInOutCubicEmphasized.transform(_glideCtrl.value);
    return _fromSlot + (_toSlot - _fromSlot) * t;
  }

  double _lerp(double a, double b, double t) => a + (b - a) * t;

  @override
  void dispose() {
    _glideCtrl.dispose();
    _morphCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final leftTabs = <(int, IconData, String)>[
      (0, LucideIcons.sun, 'Today'),
      (1, LucideIcons.calendarDays, 'Calendar'),
    ];
    final rightTabs = <(int, IconData, String)>[
      (2, LucideIcons.layers, 'All'),
      (3, LucideIcons.settings, 'Settings'),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final fullW = constraints.maxWidth.clamp(280.0, 368.0);
        const miniSize = 54.0;
        const fullH = 58.0;
        const fullPad = 5.0;
        final fullInnerW = fullW - fullPad * 2;
        const fullInnerH = fullH - fullPad * 2;
        final slotW = fullInnerW / 5.0;

        return AnimatedBuilder(
          animation: Listenable.merge([_glideCtrl, _morphCtrl]),
          builder: (context, _) {
            final t =
                Curves.easeInOutCubicEmphasized.transform(_morphCtrl.value);
            final dockW = _lerp(fullW, miniSize, t);
            final dockH = _lerp(fullH, miniSize, t);
            final outerRadius = dockH * 0.5;
            final pad = _lerp(fullPad, 5.0, t);

            final wingsOpacity = (1.0 - t * 2.15).clamp(0.0, 1.0);
            final wingSlide = t * 22.0;

            final plusSize = _lerp(44.0, 42.0, t);
            final plusIconSize = _lerp(21.0, 20.0, t);

            final glideRaw = _glideCtrl.value;
            final slotPos = _currentSlot;
            final stretch = math.sin(glideRaw * math.pi) * 0.16;
            final lozengeW = slotW * (1.0 + stretch);
            final lozengeLeft = (slotPos * slotW - (lozengeW - slotW) * 0.5)
                .clamp(0.0, fullInnerW - lozengeW);

            final plusBg = p.isDark ? p.deadline : p.textPrimary;

            return Align(
              // Glides smoothly from centered pill -> bottom-right corner when
              // scrolling down so it NEVER blocks center list card text!
              alignment: Alignment.lerp(
                Alignment.bottomCenter,
                Alignment.bottomRight,
                t,
              )!,
              child: SizedBox(
                width: dockW,
                height: dockH,
                child: GlassSurface(
                  strong: true,
                  borderRadius: outerRadius,
                  padding: EdgeInsets.all(pad),
                  child: ClipRRect(
                    borderRadius:
                        BorderRadius.circular((dockH - pad * 2) * 0.5),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (wingsOpacity > 0.005)
                          IgnorePointer(
                            ignoring: t > 0.30,
                            child: Opacity(
                              opacity: wingsOpacity,
                              child: OverflowBox(
                                alignment: Alignment.center,
                                minWidth: fullInnerW,
                                maxWidth: fullInnerW,
                                minHeight: fullInnerH,
                                maxHeight: fullInnerH,
                                child: SizedBox(
                                  width: fullInnerW,
                                  height: fullInnerH,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Positioned(
                                        left: lozengeLeft,
                                        top: 0,
                                        bottom: 0,
                                        width: lozengeW,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: p.clayWell,
                                            borderRadius: BorderRadius.circular(
                                              fullInnerH * 0.5,
                                            ),
                                          ),
                                        ),
                                      ),
                                      Row(
                                        children: [
                                          ...leftTabs.map(
                                            (tab) => Expanded(
                                              child: Transform.translate(
                                                offset: Offset(wingSlide, 0),
                                                child: _buildTabCell(
                                                  context: context,
                                                  p: p,
                                                  tabIndex: tab.$1,
                                                  icon: tab.$2,
                                                  label: tab.$3,
                                                ),
                                              ),
                                            ),
                                          ),
                                          const Expanded(
                                            child: SizedBox.shrink(),
                                          ),
                                          ...rightTabs.map(
                                            (tab) => Expanded(
                                              child: Transform.translate(
                                                offset: Offset(-wingSlide, 0),
                                                child: _buildTabCell(
                                                  context: context,
                                                  p: p,
                                                  tabIndex: tab.$1,
                                                  icon: tab.$2,
                                                  label: tab.$3,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Builder(
                          builder: (fabCtx) => Tooltip(
                            message: 'Add entry',
                            waitDuration: const Duration(milliseconds: 700),
                            verticalOffset: 34,
                            child: Semantics(
                              label: 'Add new item',
                              button: true,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTapDown: (_) =>
                                    setState(() => _plusPressed = true),
                                onTapCancel: () =>
                                    setState(() => _plusPressed = false),
                                onTapUp: (_) =>
                                    setState(() => _plusPressed = false),
                                onTap: () {
                                  SoundHaptics.tap();
                                  widget.onTapAdd(fabCtx);
                                },
                                child: AnimatedScale(
                                  scale: _plusPressed ? 0.90 : 1.0,
                                  duration: const Duration(milliseconds: 120),
                                  curve: Curves.easeOutCubic,
                                  child: Container(
                                    width: plusSize,
                                    height: plusSize,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          Color.lerp(
                                            plusBg,
                                            Colors.white,
                                            0.15,
                                          )!,
                                          plusBg,
                                          Color.lerp(
                                            plusBg,
                                            Colors.black,
                                            0.12,
                                          )!,
                                        ],
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: plusBg.withValues(
                                            alpha: p.isDark ? 0.44 : 0.34,
                                          ),
                                          blurRadius: 12,
                                          offset: const Offset(0, 4),
                                          spreadRadius: -2,
                                        ),
                                      ],
                                    ),
                                    child: Icon(
                                      LucideIcons.plus,
                                      size: plusIconSize,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildTabCell({
    required BuildContext context,
    required TempoPalette p,
    required int tabIndex,
    required IconData icon,
    required String label,
  }) {
    final selected = tabIndex == widget.selectedIndex;
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onSelectTab(tabIndex),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 18,
              color: selected ? p.textPrimary : p.textMuted,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.fade,
              softWrap: false,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: 9.5,
                    height: 1.15,
                    color: selected ? p.textPrimary : p.textMuted,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
