import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/app_database.dart';
import 'domain/life_os_models.dart';
import 'domain/models.dart';
import 'domain/repeat_engine.dart';
import 'screens/add_edit_sheet.dart';
import 'screens/focus_world_screen.dart';
import 'screens/item_detail_screen.dart';
import 'screens/life_world_screen.dart';
import 'screens/mind_world_screen.dart';
import 'screens/plan_world_screen.dart';
import 'screens/today_world_screen.dart';
import 'screens/vault_world_screen.dart';
import 'services/clay_shader_loader.dart';
import 'services/focus_audio_service.dart';
import 'services/notification_service.dart';
import 'services/run_route_service.dart';
import 'services/sound_haptics.dart';
import 'services/widget_sync_service.dart';
import 'state/life_os_controller.dart';
import 'state/tempo_controller.dart';
import 'theme/tempo_theme.dart';
import 'widgets/clay_glass.dart';
import 'widgets/dotaro_opening_morph.dart';
import 'widgets/liquid_bend_navbar.dart';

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
  final lifeOs = LifeOsController();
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

    await lifeOs.initialize();
    final items = await db.getAllItems();
    final updatedComps = await db.getAllCompletions();
    await WidgetSyncService().syncToHomeWidgets(
      items: items,
      completions: updatedComps,
      settings: settings,
      lifeOsExtras: lifeOs.buildWidgetExtras(),
    );
    // Also resync pending local notifications so checking off a routine from
    // the Android Home Screen cancels any later-today reminder for it!
    try {
      final notif = NotificationService();
      await notif.initialize();
      await notif.syncReminders(
        items: items,
        settings: settings,
        completions: updatedComps,
        extraReminders: lifeOs.buildLifeOsReminders(now: now),
      );
    } catch (_) {}
  } catch (e) {
    debugPrint('HomeWidget interactivity error: $e');
  } finally {
    lifeOs.dispose();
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
  await controller.initialize(seedIfEmpty: false);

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
/// Native edge-to-edge full screen on mobile devices & Android/iOS builds.
/// Preserves ONE stable Navigator subtree across Mobile Preview Frame toggles
/// so pushed routes (like Settings) never crash when switching bezel mode!
class _ResponsivePreviewHost extends StatefulWidget {
  const _ResponsivePreviewHost({
    required this.controller,
    required this.child,
  });

  final TempoController controller;
  final Widget child;

  @override
  State<_ResponsivePreviewHost> createState() => _ResponsivePreviewHostState();
}

class _ResponsivePreviewHostState extends State<_ResponsivePreviewHost> {
  final GlobalKey<NavigatorState> _innerNavKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _innerMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  @override
  Widget build(BuildContext context) {
    // On native iOS & Android, NEVER wrap in a nested Navigator so hardware/gesture
    // Back buttons pop pushed routes, dialogs, and TempoHomeShell PopScope cleanly!
    if (!kIsWeb) return widget.child;

    final size = MediaQuery.sizeOf(context);
    final showFrame =
        size.width > 580 && widget.controller.settings.phoneFrameOnWeb;

    // Single persistent Navigator tree kept alive across desktop Web bezel toggles
    final appCanvas = PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _innerNavKey.currentState?.maybePop();
      },
      child: ScaffoldMessenger(
        key: _innerMessengerKey,
        child: Navigator(
          key: _innerNavKey,
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => widget.child,
          ),
        ),
      ),
    );

    if (!showFrame) return appCanvas;

    final p = TempoPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final preset = TempoThemePreset.fromKey(widget.controller.settings.themePreset);

    return Scaffold(
      body: AmbientMeshBackground(
        livingSky: widget.controller.lifeOs.prefs.livingSkyEnabled,
        child: Column(
          children: [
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
                            cacheWidth: 96,
                            cacheHeight: 96,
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
                      'Dotaro v3.1',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '· ${preset.label}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(width: 12),
                    IconButton(
                      tooltip: isDark
                          ? 'Switch to Porcelain Light'
                          : 'Switch to Velvet Obsidian',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        SoundHaptics.tap();
                        widget.controller.updateSettings(
                          widget.controller.settings.copyWith(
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
                        widget.controller.updateSettings(
                          widget.controller.settings.copyWith(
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
                        widget.controller.updateSettings(
                          widget.controller.settings
                              .copyWith(phoneFrameOnWeb: false),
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
                      child: appCanvas,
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

/// Dotaro v3.0 Calm Life OS Shell:
/// - 6 Worlds (`Today · Plan · Focus · Life · Mind · Vault`)
/// - Signature Liquid-Bend Zen Pill -> Concentric Frosted Liquid-Glass Crescent
/// - Unified Live Session Floating Mini-Pill (GPS Run / Gym Rest / Ritual / Focus)
class TempoHomeShell extends StatefulWidget {
  const TempoHomeShell({super.key, required this.controller});

  final TempoController controller;

  @override
  State<TempoHomeShell> createState() => _TempoHomeShellState();
}

class _TempoHomeShellState extends State<TempoHomeShell>
    with WidgetsBindingObserver {
  bool _dockMinimized = false;
  bool _crescentOpen = false;
  bool _userDragging = false;
  Timer? _restoreDockTimer;
  StreamSubscription<String>? _openItemSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _openItemSub = widget.controller.openItemStream.listen(_openItemFromNotif);
    widget.controller.addListener(_checkFocusNotice);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pending = widget.controller.consumePendingLaunchItemId();
      if (pending != null) _openItemFromNotif(pending);
    });
  }

  void _checkFocusNotice() {
    final notice = widget.controller.consumeFocusNotice();
    if (notice != null && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(notice)),
          );
        }
      });
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_checkFocusNotice);
    WidgetsBinding.instance.removeObserver(this);
    _openItemSub?.cancel();
    _restoreDockTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.controller.onAppResumed();
    } else if (state == AppLifecycleState.paused) {
      widget.controller.onAppPaused();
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

  void _selectWorld(DotaroWorld world) {
    _expandDock();
    widget.controller.lifeOs.navigateTo(world);
    if (_crescentOpen && mounted) {
      setState(() => _crescentOpen = false);
    }
  }

  void _expandDock() {
    _restoreDockTimer?.cancel();
    if (_dockMinimized && mounted) {
      setState(() => _dockMinimized = false);
    }
  }

  void _minimizeDockOnScroll() {
    if (_crescentOpen) return;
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
      if (delta < -2.2 || notification.metrics.pixels <= 8) {
        _expandDock();
      } else if (delta > 1.4 && notification.metrics.pixels > 16) {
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
    final los = widget.controller.lifeOs;

    // Scoped shell rebuild: ONLY rebuilds on world switches or Living Sky toggle,
    // NEVER on 1-second timer ticks!
    return ValueListenableBuilder<DotaroWorld>(
      valueListenable: los.activeWorldNotifier,
      builder: (context, activeWorld, _) {
        return ValueListenableBuilder<bool>(
          valueListenable: los.livingSkyNotifier,
          builder: (context, livingSky, _) => PopScope(
            canPop: !_crescentOpen && activeWorld == DotaroWorld.today,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              if (_crescentOpen) {
                setState(() => _crescentOpen = false);
              } else if (activeWorld != DotaroWorld.today) {
                _selectWorld(DotaroWorld.today);
              }
            },
            child: Scaffold(
              body: AmbientMeshBackground(
                livingSky: livingSky,
                child: Stack(
              children: [
                // 1. Active World Content
                SafeArea(
                  bottom: false,
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onScrollNotification,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: child,
                      ),
                      child: KeyedSubtree(
                        key: ValueKey<DotaroWorld>(activeWorld),
                        child: switch (activeWorld) {
                          DotaroWorld.today =>
                            TodayWorldScreen(controller: widget.controller),
                          DotaroWorld.plan =>
                            PlanWorldScreen(controller: widget.controller),
                          DotaroWorld.focus =>
                            FocusWorldScreen(controller: widget.controller),
                          DotaroWorld.life =>
                            LifeWorldScreen(controller: widget.controller),
                          DotaroWorld.mind =>
                            MindWorldScreen(controller: widget.controller),
                          DotaroWorld.vault =>
                            VaultWorldScreen(controller: widget.controller),
                        },
                      ),
                    ),
                  ),
                ),

                // 2. Subtle bottom fade scrim (never covers app content!)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      height: _crescentOpen
                          ? 110
                          : (_dockMinimized ? 40 : 72),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            p.canvasBgBottom.withValues(alpha: 0.0),
                            p.canvasBgBottom.withValues(alpha: 0.84),
                          ],
                          stops: const [0.0, 0.78],
                        ),
                      ),
                    ),
                  ),
                ),

                // 3. Transparent tap-outside dismiss barrier (zero full-screen blur!)
                if (_crescentOpen)
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () => setState(() => _crescentOpen = false),
                    ),
                  ),

                // 4. Independently-listening Live Session Mini-Pill (ticks 1s with 0 shell rebuilds!)
                // Context-aware: hides a session's mini-pill when you are already viewing its live screen!
                if (!_crescentOpen)
                  ListenableBuilder(
                    listenable: Listenable.merge([
                      widget.controller,
                      widget.controller.focusTickNotifier,
                      los,
                      los.liveTickNotifier,
                      FocusAudioService.instance,
                    ]),
                    builder: (context, _) {
                      final activeSub = los.activeSubtabFor(activeWorld);
                      final showIdle = los.activeIdleSession != null &&
                          !(activeWorld == DotaroWorld.life && activeSub == 'Rest');
                      final showRun = los.runActive &&
                          !(activeWorld == DotaroWorld.life &&
                              activeSub == 'Fitness' &&
                              los.fitnessSegment == 1);
                      final showGymRest = los.hasActiveGymRest &&
                          !(activeWorld == DotaroWorld.life &&
                              activeSub == 'Fitness' &&
                              los.fitnessSegment == 0);
                      final showHiit = los.hiitActive &&
                          !(activeWorld == DotaroWorld.life &&
                              activeSub == 'Fitness' &&
                              los.fitnessSegment == 2);
                      final showRitual = los.activeRitual != null &&
                          !(activeWorld == DotaroWorld.focus && activeSub == 'Rituals');
                      final showFocus = widget.controller.focusHasActiveSession &&
                          !(activeWorld == DotaroWorld.focus && activeSub == 'Timer');
                      final showMusic = FocusAudioService.instance.hasActiveSession &&
                          !(activeWorld == DotaroWorld.focus && activeSub == 'Audio');
                      if (!showIdle &&
                          !showRun &&
                          !showGymRest &&
                          !showHiit &&
                          !showRitual &&
                          !showFocus &&
                          !showMusic) {
                        return const SizedBox.shrink();
                      }
                      return Positioned(
                        left: 0,
                        right: 0,
                        bottom: 84,
                        child: SafeArea(
                          top: false,
                          child: Center(
                            child: _UnifiedLiveSessionPill(
                              controller: widget.controller,
                              showIdle: showIdle,
                              showRun: showRun,
                              showGymRest: showGymRest,
                              showHiit: showHiit,
                              showRitual: showRitual,
                              showFocus: showFocus,
                              showMusic: showMusic,
                            ),
                          ),
                        ),
                      );
                    },
                  ),

                // 5. Signature Liquid-Bend Zen Pill -> Frosted Liquid-Glass Crescent
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: LiquidBendCrescentNavbar(
                      activeWorld: activeWorld,
                      minimized: _dockMinimized,
                      isOpen: _crescentOpen,
                      onToggleOpen: (open) {
                        _restoreDockTimer?.cancel();
                        setState(() {
                          _crescentOpen = open;
                          if (open) _dockMinimized = false;
                        });
                      },
                      onSelectWorld: _selectWorld,
                      onTapQuickAdd: (fabCtx) {
                        setState(() => _crescentOpen = false);
                        final palette = TempoPalette.of(fabCtx);
                        AddEditItemSheet.show(
                          fabCtx,
                          controller: widget.controller,
                          sourceColor: palette.claySurface,
                          sourceRadius: 27,
                        );
                      },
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
  }
}

/// Persistent compact floating clay pill displaying whichever live session is
/// currently ticking: GPS Morning Run, Gym Auto-Rest, Chained Ritual, or Focus.
class _UnifiedLiveSessionPill extends StatelessWidget {
  const _UnifiedLiveSessionPill({
    required this.controller,
    this.showIdle = true,
    this.showRun = true,
    this.showGymRest = true,
    this.showHiit = true,
    this.showRitual = true,
    this.showFocus = true,
    this.showMusic = true,
  });

  final TempoController controller;
  final bool showIdle;
  final bool showRun;
  final bool showGymRest;
  final bool showHiit;
  final bool showRitual;
  final bool showFocus;
  final bool showMusic;

  String _fmt(int secs) {
    final m = (secs ~/ 60).toString().padLeft(2, '0');
    final s = (secs % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final p = TempoPalette.of(context);
    final los = controller.lifeOs;

    // Priority 0: Live Sleep / Custom Dynamic Island Check-In or Active Tracking
    if (showIdle && los.activeIdleSession != null) {
      final s = los.activeIdleSession!;
      final now = DateTime.now();
      final col = Color(s.accentHex);
      final label = s.confirmed
          ? '${s.trackerName} · ${RunRouteService.formatDuration(now.difference(s.startedAt).inSeconds)}'
          : '${s.promptQuestion} · ${_fmt(s.checkExpiresAt == null ? 0 : s.checkExpiresAt!.difference(now).inSeconds.clamp(0, 3600))}';
      return ClayCard(
        borderRadius: 24,
        surfaceColor: p.scheduleCard,
        accentColor: col,
        elevation: 0.9,
        padding: const EdgeInsets.fromLTRB(14, 7, 8, 7),
        onTap: () => los.navigateTo(DotaroWorld.life, subtab: 'Rest'),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.moon, size: 15, color: col),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 185),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: col,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: s.confirmed ? 'Wake Up & Log' : 'I\'m Awake (Cancel)',
              onPressed: () {
                if (s.confirmed) {
                  los.finishActiveIdleSession();
                } else {
                  los.cancelActiveIdleSession();
                }
              },
              icon: Icon(
                s.confirmed ? LucideIcons.check : LucideIcons.x,
                size: 15,
                color: s.confirmed ? p.routine : p.deadline,
              ),
            ),
          ],
        ),
      );
    }

    // Priority 1: Live GPS Morning Run
    if (showRun && los.runActive) {
      return ClayCard(
        borderRadius: 24,
        surfaceColor: p.routineCard,
        accentColor: p.routine,
        elevation: 0.9,
        padding: const EdgeInsets.fromLTRB(14, 7, 10, 7),
        onTap: () {
          los.setFitnessSegment(1);
          los.navigateTo(DotaroWorld.life, subtab: 'Fitness');
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.footprints, size: 15, color: p.routine),
            const SizedBox(width: 8),
            Text(
              '${los.runDistanceKm.toStringAsFixed(2)} km · ${RunRouteService.formatDuration(los.runElapsedSec)}',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: p.routine,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
            const SizedBox(width: 6),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: los.runPaused ? 'Resume run' : 'Pause run',
              onPressed: () {
                SoundHaptics.tap();
                los.toggleRunPause();
              },
              icon: Icon(
                los.runPaused ? LucideIcons.play : LucideIcons.pause,
                size: 15,
                color: p.routine,
              ),
            ),
          ],
        ),
      );
    }

    // Priority 2: Gym Auto-Rest Timer
    if (showGymRest && los.hasActiveGymRest) {
      return ClayCard(
        borderRadius: 24,
        surfaceColor: p.scheduleCard,
        accentColor: p.schedule,
        elevation: 0.9,
        padding: const EdgeInsets.fromLTRB(14, 7, 10, 7),
        onTap: () {
          los.setFitnessSegment(0);
          los.navigateTo(DotaroWorld.life, subtab: 'Fitness');
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.dumbbell, size: 15, color: p.schedule),
            const SizedBox(width: 8),
            Text(
              'Rest ${_fmt(los.gymRestRemainingSec)}',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: p.schedule,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
            const SizedBox(width: 6),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Skip rest',
              onPressed: () => los.stopGymRestTimer(),
              icon: Icon(LucideIcons.x, size: 15, color: p.textMuted),
            ),
          ],
        ),
      );
    }

    // Priority 2B: Active HIIT Interval Timer
    if (showHiit && los.hiitActive) {
      final accent = los.hiitInWork ? p.deadline : p.routine;
      return ClayCard(
        borderRadius: 24,
        surfaceColor: los.hiitInWork ? p.deadlineCard : p.routineCard,
        accentColor: accent,
        elevation: 0.9,
        padding: const EdgeInsets.fromLTRB(14, 7, 8, 7),
        onTap: () {
          los.setFitnessSegment(2);
          los.navigateTo(DotaroWorld.life, subtab: 'Fitness');
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.timer, size: 15, color: accent),
            const SizedBox(width: 8),
            Text(
              '${los.hiitInWork ? 'WORK' : 'REST'} ${_fmt(los.hiitRemainingSec)} · R${los.hiitCurrentRound}/${los.hiitRounds}',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: accent,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
            const SizedBox(width: 4),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: los.hiitRunning ? 'Pause HIIT' : 'Resume HIIT',
              onPressed: () {
                SoundHaptics.tap();
                los.toggleHiit();
              },
              icon: Icon(
                los.hiitRunning ? LucideIcons.pause : LucideIcons.play,
                size: 15,
                color: accent,
              ),
            ),
            if (!los.hiitRunning)
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Reset HIIT',
                onPressed: los.resetHiit,
                icon: Icon(LucideIcons.x, size: 14, color: p.textMuted),
              ),
          ],
        ),
      );
    }

    // Priority 3: Chained Ritual Player
    if (showRitual && los.activeRitual != null) {
      final r = los.activeRitual!;
      return ClayCard(
        borderRadius: 24,
        surfaceColor: p.routineCard,
        accentColor: p.routine,
        elevation: 0.9,
        padding: const EdgeInsets.fromLTRB(14, 7, 10, 7),
        onTap: () => los.navigateTo(DotaroWorld.focus, subtab: 'Rituals'),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.listChecks, size: 15, color: p.routine),
            const SizedBox(width: 8),
            Text(
              '${_fmt(los.ritualStepRemainingSec)} · ${los.ritualStepIndex + 1}/${r.steps.length}',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: p.routine,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
            const SizedBox(width: 6),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: los.ritualRunning ? 'Pause ritual' : 'Resume ritual',
              onPressed: () {
                SoundHaptics.tap();
                los.toggleRitualPause();
              },
              icon: Icon(
                los.ritualRunning ? LucideIcons.pause : LucideIcons.play,
                size: 15,
                color: p.routine,
              ),
            ),
          ],
        ),
      );
    }

    // Priority 4: Focus Pomodoro Sprint
    if (showFocus && controller.focusHasActiveSession) {
      final accent = controller.focusIsBreak ? p.routine : p.deadline;
      final linked = controller.focusLinkedItem;
      final rem = controller.focusRemainingSeconds;
      final running = controller.focusRunning;

      return ClayCard(
        borderRadius: 24,
        surfaceColor: controller.focusIsBreak ? p.routineCard : p.deadlineCard,
        accentColor: accent,
        elevation: 0.9,
        padding: const EdgeInsets.fromLTRB(14, 7, 8, 7),
        onTap: () => los.navigateTo(DotaroWorld.focus, subtab: 'Timer'),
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
                constraints: const BoxConstraints(maxWidth: 115),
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
                icon: Icon(LucideIcons.x, size: 15, color: p.textMuted),
              ),
          ],
        ),
      );
    }

    // Priority 5: In-App Spotify-Style Persistent Now Playing Mini-Pill
    // Only floats while actively playing or buffering (plus 1-tap stop/dismiss!)
    final audio = FocusAudioService.instance;
    if (showMusic && (audio.isPlaying || audio.isBuffering)) {
      final art = audio.activeArtworkUrl;
      return ClayCard(
        borderRadius: 24,
        surfaceColor: p.claySurface,
        accentColor: p.schedule,
        elevation: 0.95,
        padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
        onTap: () => los.navigateTo(DotaroWorld.focus, subtab: 'Audio'),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: 28,
                height: 28,
                color: p.schedule.withValues(alpha: p.isDark ? 0.25 : 0.14),
                child: (art != null && art.isNotEmpty)
                    ? Image.network(
                        art,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Icon(
                          LucideIcons.music,
                          size: 14,
                          color: p.schedule,
                        ),
                      )
                    : Icon(LucideIcons.music, size: 14, color: p.schedule),
              ),
            ),
            const SizedBox(width: 9),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 136),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    audio.activeTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  Text(
                    audio.activeArtist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(fontSize: 10),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 2),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: audio.isPlaying ? 'Pause music' : 'Resume music',
              onPressed: () {
                SoundHaptics.tap();
                audio.togglePlayPause();
              },
              icon: Icon(
                audio.isPlaying ? LucideIcons.pause : LucideIcons.play,
                size: 15,
                color: p.schedule,
              ),
            ),
            if (audio.hasQueue)
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Next track',
                onPressed: () {
                  SoundHaptics.tap();
                  audio.skipNext();
                },
                icon: Icon(
                  LucideIcons.skipForward,
                  size: 14,
                  color: p.textSecondary,
                ),
              ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Stop audio',
              onPressed: () {
                SoundHaptics.tap();
                audio.stop();
              },
              icon: Icon(
                LucideIcons.x,
                size: 14,
                color: p.textMuted,
              ),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }
}
