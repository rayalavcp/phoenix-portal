import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app_container.dart';
import '../../core/command_registry.dart';
import '../../managers/alarms/alarm_model.dart';
import '../../managers/home/panchang.dart';
import '../../managers/home/phoenix_home_manager.dart';
import '../../managers/settings/definitions.dart' as defs;
import '../kids/kids_logic.dart';
import '../kids/kids_more_logic.dart';
import '../toast.dart';
import '../timers_overlay.dart' show TimerQuickStart;
import 'school_tile.dart';
import 'tile_parts.dart';
import '../theme.dart';
import 'custom_tiles.dart';
import 'home_apps.dart';
import 'home_glass.dart';
import 'home_themes.dart';
import 'photo_frame.dart';
import 'school_page.dart';
import 'telugu_calendar_page.dart';

/// Phoenix Home's tiles: live, resizable, reorderable, themed.
///
/// Each tile shows current data and more of it as it grows: a 1×1 tile its
/// headline, a wide one a line more, a 2×2 one the details. In edit mode
/// (hold any tile) they work like widgets on an Android home screen: drag a
/// tile to move it, drag its corner handle to resize it, tap × to hide it.
class HomeTileGrid extends StatefulWidget {
  const HomeTileGrid({
    super.key,
    required this.container,
    required this.onOpenSettings,
  });

  final AppContainer container;
  final VoidCallback onOpenSettings;

  @override
  State<HomeTileGrid> createState() => _HomeTileGridState();
}

class _HomeTileGridState extends State<HomeTileGrid> {
  AppContainer get c => widget.container;
  late final Timer _tick;

  /// The tile being resized and the size it shows while the corner is
  /// dragged (the grid reflows live; saved when the finger lifts).
  ({String id, int w, int h})? _resizing;

  /// The tile being moved and how far the finger has dragged it.
  ({String id, Offset by})? _moving;

  /// The home screens, when there is more than one.
  final _pager = PageController();
  int _page = 0;

  /// One right-swipe past the first page opens Smart Home (as on the Today
  /// screen without pages); this keeps it to once per swipe.
  bool _overscrolled = false;

  /// Moves [id] to home screen [page] (a new one when past the last).
  Future<void> _toPage(String id, int page) async {
    final home = c.phoenixHome;
    final pages = homePages(home.tiles.value);
    final used = {for (final t in home.tiles.value) t.page}.toList()..sort();
    // Back to stored numbers: page n of the run is used[n]; a new page
    // goes after the last one used.
    final stored = page < used.length
        ? used[page]
        : (used.isEmpty ? 0 : used.last + 1);
    await home.setTiles([
      for (final t in home.tiles.value) t.id == id ? t.onPage(stored) : t,
    ]);
    if (pages.count != homePages(home.tiles.value).count || page != _page) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_pager.hasClients) {
          unawaited(
            _pager.animateToPage(
              page,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
            ),
          );
        }
      });
    }
  }

  Future<void> _commitResize() async {
    final r = _resizing;
    if (r == null) return;
    final home = c.phoenixHome;
    await home.setTiles([
      for (final t in home.tiles.value) t.id == r.id ? t.sized(r.w, r.h) : t,
    ]);
    if (mounted) setState(() => _resizing = null);
  }

  /// Drops the moved tile where the finger is: it takes the place of the
  /// tile under it (the others shift along).
  Future<void> _commitMove(List<HomeTileSpec> specs, List<Rect> rects) async {
    final m = _moving;
    if (m == null) return;
    final from = specs.indexWhere((t) => t.id == m.id);
    final at = rects[from].center + m.by;
    var to = -1;
    for (var i = 0; i < rects.length; i++) {
      if (i != from && rects[i].inflate(7).contains(at)) to = i;
    }
    setState(() => _moving = null);
    if (from < 0 || to < 0) return;
    final home = c.phoenixHome;
    final list = [...home.tiles.value];
    final moved = list.removeAt(list.indexWhere((t) => t.id == m.id));
    list.insert(
      list.indexWhere((t) => t.id == specs[to].id) + (to > from ? 1 : 0),
      moved,
    );
    await home.setTiles(list);
  }

  @override
  void initState() {
    super.initState();
    // Clocks in tiles (timers, alarms, school countdown) move on.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
    if (c.phoenixHome.homeAssistantConfigured) {
      unawaited(c.phoenixHome.loadEntities());
      unawaited(c.phoenixHome.todo.load());
    }
  }

  @override
  void dispose() {
    _tick.cancel();
    _pager.dispose();
    super.dispose();
  }

  /// Whether a tile has anything to show on this device.
  bool _available(String id) => switch (id) {
    'kids' => c.settings.get(defs.kidsEnabled),
    'calendar' => c.phoenixHome.homeAssistantConfigured,
    'cameras' => c.camera.config.defaultView != null,
    'shopping' => c.phoenixHome.homeAssistantConfigured,
    'telugu' => c.phoenixHome.telugu.value,
    _ when id.startsWith('c_') => c.phoenixHome.customTile(id) != null,
    _ => true,
  };

  @override
  Widget build(BuildContext context) {
    final home = c.phoenixHome;
    return ListenableBuilder(
      listenable: Listenable.merge([
        home.tiles,
        home.hiddenTiles,
        home.customTiles,
        home.theme,
        autoHomeTheme,
        home.editing,
        home.school.menus,
        home.school.config,
        home.school.events,
        home.entities,
        home.photos.settings,
        c.voiceTimers.timers,
        c.alarms.alarms,
        c.launcher.installedRevision,
        home.usage,
        home.todo.items,
        home.telugu,
        KidsScores.changes,
      ]),
      builder: (context, _) {
        final theme = homeTheme(home.theme.value);
        final editing = home.editing.value;
        final r = editing ? _resizing : null;
        final all = [
          for (final t in home.tiles.value)
            if (_available(t.id) && !home.hiddenTiles.value.contains(t.id))
              r != null && r.id == t.id ? t.sized(r.w, r.h) : t,
        ];
        final paging = homePages(all);
        final count = paging.count;
        Widget grid(int page) => _grid(
          [
            for (var i = 0; i < all.length; i++)
              if (paging.pages[i] == page) all[i],
          ],
          theme,
          editing,
          page,
          count,
          // Tiles keep their colour across pages.
          colorOffset: paging.pages.where((p) => p < page).length,
        );
        if (count == 1) return grid(0);
        if (_page >= count) _page = count - 1;
        return Column(
          children: [
            Expanded(
              child: NotificationListener<OverscrollNotification>(
                onNotification: (n) {
                  if (!editing &&
                      _page == 0 &&
                      n.overscroll < -12 &&
                      !_overscrolled) {
                    _overscrolled = true;
                    home.openSmartHomeButton();
                  }
                  return false;
                },
                child: NotificationListener<ScrollEndNotification>(
                  onNotification: (_) {
                    _overscrolled = false;
                    return false;
                  },
                  child: PageView(
                    controller: _pager,
                    physics: _moving != null || _resizing != null
                        ? const NeverScrollableScrollPhysics()
                        : const ClampingScrollPhysics(),
                    onPageChanged: (p) => setState(() => _page = p),
                    children: [for (var p = 0; p < count; p++) grid(p)],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var p = 0; p < count; p++)
                  GestureDetector(
                    onTap: () => unawaited(
                      _pager.animateToPage(
                        p,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                      ),
                    ),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: p == _page ? 22 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(
                          alpha: p == _page ? 0.9 : 0.4,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  /// One home screen's tiles, packed into the grid.
  Widget _grid(
    List<HomeTileSpec> specs,
    HomeTheme theme,
    bool editing,
    int page,
    int pageCount, {
    int colorOffset = 0,
  }) {
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth > box.maxHeight ? 6 : 4;
        const gap = 14.0;
        final cell = (box.maxWidth - gap * (columns - 1)) / columns;
        final spots = packTiles([for (final t in specs) (t.w, t.h)], columns);
        final rows = spots.isEmpty
            ? 1
            : [
                for (var i = 0; i < specs.length; i++) spots[i].$2 + specs[i].h,
              ].reduce(math.max);
        // Rows share the height when they fit; tall layouts scroll.
        final rowH = math.max(
          104.0,
          math.min(cell, (box.maxHeight - gap * (rows - 1)) / rows),
        );
        final height = rows * rowH + (rows - 1) * gap;
        final rects = [
          for (var i = 0; i < specs.length; i++)
            Rect.fromLTWH(
              spots[i].$1 * (cell + gap),
              spots[i].$2 * (rowH + gap),
              math.min(specs[i].w, columns) * cell +
                  (math.min(specs[i].w, columns) - 1) * gap,
              specs[i].h * rowH + (specs[i].h - 1) * gap,
            ),
        ];
        Widget tile(int i) {
          final spec = specs[i];
          final child = _Tile(
            container: c,
            spec: spec,
            colors: theme.tile(i + colorOffset),
            editing: editing,
            onOpenSettings: widget.onOpenSettings,
          );
          if (!editing) return child;
          return _EditFrame(
            spec: spec,
            resizing: _resizing?.id == spec.id,
            onHide: () => unawaited(c.phoenixHome.setTileHidden(spec.id, true)),
            onEdit: c.phoenixHome.customTile(spec.id) == null
                ? null
                : () => unawaited(
                    showCustomTileEditor(
                      context,
                      c,
                      existing: c.phoenixHome.customTile(spec.id),
                    ),
                  ),
            page: page,
            pageCount: pageCount,
            onToPage: (p) => unawaited(_toPage(spec.id, p)),
            onMove: (by) => setState(() => _moving = (id: spec.id, by: by)),
            onMoveEnd: () => unawaited(_commitMove(specs, rects)),
            onResize: (target) {
              // Snap to whole cells, as an Android widget does.
              final w = ((target.width + gap) / (cell + gap)).round().clamp(
                1,
                columns,
              );
              final h = ((target.height + gap) / (rowH + gap)).round().clamp(
                1,
                4,
              );
              final now = _resizing;
              if (now == null || now.w != w || now.h != h) {
                setState(() => _resizing = (id: spec.id, w: w, h: h));
              }
            },
            onResizeStart: () =>
                setState(() => _resizing = (id: spec.id, w: spec.w, h: spec.h)),
            onResizeEnd: () => unawaited(_commitResize()),
            child: child,
          );
        }

        final movingAt = specs.indexWhere((t) => t.id == _moving?.id);
        return SingleChildScrollView(
          physics: _moving != null || _resizing != null
              ? const NeverScrollableScrollPhysics()
              : const BouncingScrollPhysics(),
          child: SizedBox(
            height: height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (var i = 0; i < specs.length; i++)
                  if (i != movingAt)
                    AnimatedPositioned(
                      key: ValueKey(specs[i].id),
                      duration: Duration(
                        milliseconds: _resizing?.id == specs[i].id ? 90 : 260,
                      ),
                      curve: Curves.easeOutCubic,
                      left: rects[i].left,
                      top: rects[i].top,
                      width: rects[i].width,
                      height: rects[i].height,
                      child: tile(i),
                    ),
                // The tile being moved floats over the others.
                if (movingAt >= 0)
                  AnimatedPositioned(
                    key: ValueKey(specs[movingAt].id),
                    duration: Duration.zero,
                    left: rects[movingAt].left + _moving!.by.dx,
                    top: rects[movingAt].top + _moving!.by.dy,
                    width: rects[movingAt].width,
                    height: rects[movingAt].height,
                    child: tile(movingAt),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.container,
    required this.spec,
    required this.colors,
    required this.editing,
    required this.onOpenSettings,
  });

  final AppContainer container;
  final HomeTileSpec spec;
  final List<Color> colors;
  final bool editing;
  final VoidCallback onOpenSettings;

  AppContainer get c => container;

  Future<void> _command(BuildContext context, String name, String what) async {
    final overlay = Overlay.maybeOf(context);
    final CommandResult result = await c.commands.execute(name, const {});
    if (!result.ok && overlay != null && overlay.mounted) {
      showToastIn(
        overlay,
        title: "Couldn't open $what",
        message: result.error,
        kind: ToastKind.error,
      );
    }
  }

  Future<void> _open(BuildContext context) async {
    final home = c.phoenixHome;
    if (home.customTile(spec.id) case final custom?) {
      await openCustomTile(context, c, custom);
      return;
    }
    switch (spec.id) {
      case 'kids':
        await _command(context, 'openKids', 'the Kids Portal');
      case 'apps':
        home.appsOpen.value = true;
      case 'smart':
        home.openSmartHomeButton();
      case 'school':
        await showTodayAtSchool(context, c);
      case 'telugu':
        home.openTelugu();
      case 'photos':
        if (!home.photos.configured) {
          await showPhotoSetup(context, c);
        } else {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (route) => GestureDetector(
                onTap: () => Navigator.pop(route),
                child: PhoenixPhotoFrame(container: c),
              ),
            ),
          );
        }
      case 'timers':
        await _command(context, 'openTimers', 'timers');
      case 'shopping':
        home.openShopping();
      case 'alarms':
        await _command(context, 'openAlarms', 'alarms');
      case 'store':
        await _command(context, 'openStore', 'the store');
      case 'calendar':
        await _command(context, 'openCalendar', 'the calendar');
      case 'cameras':
        if (c.camera.config.defaultView case final view?) {
          c.camera.showView(view.id);
        }
      case 'settings':
        onOpenSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = spec.w >= 2 && spec.h >= 2
        ? _Size.large
        : spec.w >= 2
        ? _Size.wide
        : spec.h >= 2
        ? _Size.tall
        : _Size.small;
    final content = _content(context, size);
    // Glass, with a thin line of the tile's colour along the top.
    final tile = Glass(
      blur: false,
      padding: EdgeInsets.zero,
      onTap: editing ? null : () => unawaited(_open(context)),
      onLongPress: () => c.phoenixHome.editing.value = true,
      child: Stack(
        fit: StackFit.expand,
        children: [
          content,
          Positioned(
            left: 18,
            right: 18,
            top: 0,
            height: 3,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: colors),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(3),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (!editing) return tile;
    return AnimatedScale(
      scale: 0.96,
      duration: const Duration(milliseconds: 200),
      child: tile,
    );
  }

  Widget _content(BuildContext context, _Size size) {
    final home = c.phoenixHome;
    if (home.customTile(spec.id) case final custom?) {
      return CustomTileFace(
        container: c,
        tile: custom,
        small: size == _Size.small,
      );
    }
    final now = DateTime.now();
    switch (spec.id) {
      case 'kids':
        final left = c.kids.minutesLeft;
        final challenge = dailyChallenge(now);
        return FutureBuilder<(int, bool)>(
          future: _kidsStatus(),
          builder: (context, snap) => _Body(
            icon: Icons.child_care_rounded,
            title: 'Kids Portal',
            line: left == null
                ? 'Games & learning'
                : '$left min of play left today',
            size: size,
            pill: TilePill(
              '${snap.data?.$1 ?? 0}',
              color: Phx.gold,
              icon: Icons.star_rounded,
            ),
            extra: _Fit(
              rowHeight: 22,
              builder: (rows, _) => [
                if (rows >= 2) const TileLabel("Today's challenge"),
                Text(
                  snap.data?.$2 == true ? 'Done! Well played.' : challenge.text,
                  maxLines: rows >= 3 ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );
      case 'apps':
        final count = home.apps.length;
        return _Body(
          icon: Icons.apps_rounded,
          title: 'All apps',
          line: count == 1 ? '1 app' : '$count apps',
          size: size,
          extra: count == 0
              ? null
              : LayoutBuilder(
                  builder: (context, box) {
                    // As many recent apps as whole rows of icons hold.
                    final across = ((box.maxWidth + 8) / 48).floor();
                    final down = ((box.maxHeight + 8) / 48).floor();
                    final recent = home.recent(math.max(0, across * down));
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final a in recent)
                          HomeAppIcon(container: c, app: a, size: 40),
                      ],
                    );
                  },
                ),
        );
      case 'smart':
        if (!home.homeAssistantConfigured) {
          return _Body(
            icon: Icons.home_work_rounded,
            title: 'Smart Home',
            line: 'Optional add-on',
            size: size,
          );
        }
        final all = home.entities.value ?? const <HomeEntity>[];
        final lights = all.where((e) => e.domain == 'light' && e.active).length;
        final pinned = [
          for (final id in home.pinnedEntities.value)
            for (final e in all)
              if (e.id == id) e,
        ];
        return _Body(
          icon: Icons.home_work_rounded,
          title: 'Smart Home',
          line: all.isEmpty
              ? 'Lights, scenes, climate'
              : (lights == 0
                    ? 'All lights off'
                    : '$lights light${lights == 1 ? '' : 's'} on'),
          size: size,
          extra: pinned.isEmpty
              ? null
              : _Fit(
                  builder: (rows, _) => [
                    for (final e in pinned.take(rows))
                      _ListRow(
                        leading: Icon(
                          e.active
                              ? Icons.toggle_on_rounded
                              : Icons.toggle_off_outlined,
                          size: 22,
                          color: e.active ? Phx.gold : Colors.white54,
                        ),
                        text: e.name,
                        trailing: e.active ? 'On' : 'Off',
                        onTap: () => unawaited(home.activate(e)),
                      ),
                  ],
                ),
        );
      case 'school':
        final school = home.school;
        if (size == _Size.small) {
          return _Body(
            icon: Icons.school_rounded,
            title: school.config.value.schoolName.isEmpty
                ? 'School'
                : school.config.value.schoolName,
            line: school.status(now),
            size: size,
          );
        }
        return SchoolTileFace(
          school: school,
          now: now,
          compact: size == _Size.tall,
        );
      case 'telugu':
        final calc = home.panchang;
        final today = calc.day(now);
        final (title, line) = teluguTileLines(calc);
        final (rs, re) = today.rahuKalam;
        final (ys, ye) = today.yamagandam;
        String span(DateTime a, DateTime b) =>
            '${DateFormat.jm().format(a)} – ${DateFormat.jm().format(b)}';
        String short(DateTime a, DateTime b) =>
            '${DateFormat('h:mm').format(a)}–${DateFormat('h:mm').format(b)}';
        final narrow = <(String, String)>[
          (today.varaNameTe, nakshatraTe[today.nakshatra]),
          ('Sunrise', DateFormat.jm().format(today.sunrise)),
          ('Sunset', DateFormat.jm().format(today.sunset)),
          ('Rahu', short(rs, re)),
          ('Yama', short(ys, ye)),
          for (final (d, f) in calc.upcoming(
            DateTime(now.year, now.month, now.day + 1),
            30,
          ))
            (f.split(' (').first, DateFormat('MMM d').format(d)),
        ];
        final rows = <(String, String)>[
          (
            '${today.varaNameTe} · ${nakshatraTe[today.nakshatra]}',
            today.samvatsaraName,
          ),
          (
            'Sunrise ${DateFormat.jm().format(today.sunrise)}',
            'Sunset ${DateFormat.jm().format(today.sunset)}',
          ),
          ('Rahu Kalam', span(rs, re)),
          ('Yamagandam', span(ys, ye)),
          for (final (d, f) in calc.upcoming(
            DateTime(now.year, now.month, now.day + 1),
            30,
          ))
            (f.split(' (').first, DateFormat('MMM d').format(d)),
        ];
        return _Body(
          icon: Icons.brightness_5_rounded,
          title: title,
          line: line,
          size: size,
          extra: _Fit(
            builder: (n, width) => [
              for (final (a, b) in (width < 260 ? narrow : rows).take(n))
                _ListRow(text: a, trailing: b),
            ],
          ),
        );
      case 'photos':
        if (!home.photos.configured) {
          return _Body(
            icon: Icons.photo_library_rounded,
            title: 'Photos',
            line: 'Immich or a network folder: tap to set up',
            size: size,
          );
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            PhoenixPhotoFrame(
              key: ValueKey(home.photos.settings.value),
              container: c,
              showClock: false,
              seconds: 15,
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black54],
                  stops: [0.6, 1],
                ),
              ),
            ),
            Positioned(
              left: 14,
              bottom: 10,
              child: Row(
                children: [
                  const Icon(
                    Icons.photo_library_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    home.photos.settings.value.source == 'immich'
                        ? 'Immich'
                        : 'Photos',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              right: 4,
              top: 4,
              child: IconButton(
                color: Colors.white70,
                tooltip: 'Photo settings',
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => unawaited(showPhotoSetup(context, c)),
              ),
            ),
          ],
        );
      case 'timers':
        final running = [...c.voiceTimers.timers.value]
          ..sort((a, b) => a.endsAt(now).compareTo(b.endsAt(now)));
        final first = running.firstOrNull;
        String fmt(int s) => s >= 3600
            ? '${s ~/ 3600}h ${(s % 3600) ~/ 60}m'
            : '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
        String name(t) => t.name.isEmpty ? 'Timer' : t.name as String;
        return _Body(
          icon: Icons.timer_rounded,
          title: 'Timers',
          line: first == null
              ? 'None running'
              : running.length == 1
              ? '${name(first)} ${fmt(first.remaining(now))}'
              : '${running.length} running',
          size: size,
          // Nothing running: one tap starts a common timer.
          extra: running.isEmpty && c.voiceTimers.canStart
              ? Align(
                  alignment: Alignment.topLeft,
                  child: TimerQuickStart(
                    compact: true,
                    onStart: (seconds) =>
                        unawaited(c.voiceTimers.start(seconds: seconds)),
                  ),
                )
              : running.length < 2 && size != _Size.large
              ? null
              : _Fit(
                  builder: (rows, _) => _more(running.length, rows, [
                    for (final t in running)
                      _ListRow(
                        leading: Icon(
                          t.active ? Icons.timer_outlined : Icons.pause_rounded,
                          size: 18,
                          color: Colors.white60,
                        ),
                        text: name(t),
                        trailing: fmt(t.remaining(now)),
                      ),
                  ]),
                ),
        );
      case 'shopping':
        final todo = home.todo;
        final open = [
          for (final i in todo.items.value ?? const [])
            if (!i.done) i,
        ];
        return _Body(
          icon: Icons.shopping_cart_rounded,
          title: todo.name,
          line: todo.items.value == null
              ? 'Your Home Assistant list'
              : (open.isEmpty ? 'All done' : '${open.length} to get'),
          size: size,
          extra: open.isEmpty
              ? null
              : _Fit(
                  builder: (rows, _) => _more(open.length, rows, [
                    for (final i in open)
                      _ListRow(
                        leading: const Icon(
                          Icons.radio_button_unchecked_rounded,
                          size: 16,
                          color: Colors.white54,
                        ),
                        text: i.summary,
                      ),
                  ]),
                ),
        );
      case 'alarms':
        final upcoming = [
          for (final a in c.alarms.alarms.value)
            if (nextRing(a, now) case final at?) (at, a),
        ]..sort((x, y) => x.$1.compareTo(y.$1));
        final next = upcoming.firstOrNull;
        String when(DateTime at) =>
            '${at.day == now.day ? '' : '${DateFormat('EEE').format(at)} '}${DateFormat.jm().format(at)}';
        return _Body(
          icon: Icons.alarm_rounded,
          title: 'Alarms',
          line: next == null ? 'No alarms set' : 'Next ${when(next.$1)}',
          size: size,
          extra:
              upcoming.isEmpty || (upcoming.length < 2 && size != _Size.large)
              ? null
              : _Fit(
                  builder: (rows, _) => _more(upcoming.length, rows, [
                    for (final (at, a) in upcoming)
                      _ListRow(
                        text: a.label.isEmpty ? 'Alarm' : a.label,
                        trailing: when(at),
                      ),
                  ]),
                ),
        );
      case 'store':
        return _Body(
          icon: Icons.storefront_rounded,
          title: 'App Store',
          line: 'Free apps for Portal',
          size: size,
        );
      case 'calendar':
        return _Body(
          icon: Icons.calendar_month_rounded,
          title: 'Calendar',
          line: DateFormat('EEEE, MMM d').format(now),
          size: size,
          extra: _CalendarRows(container: c, now: now),
        );
      case 'cameras':
        final cameras = c.camera.config.cameras;
        return _Body(
          icon: Icons.videocam_rounded,
          title: 'Cameras',
          line: cameras.isEmpty
              ? 'Tap to set up'
              : c.camera.config.defaultView?.name ??
                    '${cameras.length} camera${cameras.length == 1 ? '' : 's'}',
          size: size,
          extra: cameras.isEmpty
              ? null
              : _Fit(
                  builder: (rows, _) => _more(cameras.length, rows, [
                    for (final cam in cameras)
                      _ListRow(
                        leading: const Icon(
                          Icons.videocam_outlined,
                          size: 18,
                          color: Colors.white60,
                        ),
                        text: cam.name,
                      ),
                  ]),
                ),
        );
      default:
        return _Body(
          icon: Icons.settings_rounded,
          title: 'Settings',
          line: 'Home screen, Wi-Fi, more',
          size: size,
        );
    }
  }
}

Future<(int, bool)> _kidsStatus() async =>
    (await KidsScores.starsToday(), await KidsScores.challengeDone());

enum _Size { small, wide, tall, large }

/// A tile's face: icon, title, a live line, and [extra] when there is room.
class _Body extends StatelessWidget {
  const _Body({
    required this.icon,
    required this.title,
    required this.line,
    required this.size,
    this.extra,
    this.pill,
  });

  final IconData icon;
  final String title;
  final String line;
  final _Size size;
  final Widget? extra;

  /// A status pill beside the title, on tiles wider than one cell.
  final Widget? pill;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: LayoutBuilder(
      builder: (context, box) {
        // One cell, or a tile with nothing more to show: the icon up top,
        // the title and the line at the foot.
        if (size == _Size.small || extra == null && pill == null) {
          final roomy = box.maxHeight >= 84;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Colors.white, size: roomy ? 28 : 24),
              const Spacer(),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (roomy && line.isNotEmpty)
                Text(
                  line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tileLineStyle,
                ),
            ],
          );
        }
        // Bigger: the title row, the line under it, then the content.
        final showExtra = extra != null && box.maxHeight >= 80;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TileHeader(icon: icon, title: title, trailing: pill),
            if (line.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                line,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tileLineStyle,
              ),
            ],
            if (showExtra) ...[
              const SizedBox(height: 10),
              Expanded(child: ClipRect(child: extra)),
            ],
          ],
        );
      },
    ),
  );
}

/// A list that fills the room it is given: [builder] gets how many rows of
/// [rowHeight] fit and answers the rows.
class _Fit extends StatelessWidget {
  const _Fit({required this.builder, this.rowHeight = _ListRow.height});
  final List<Widget> Function(int rows, double width) builder;
  final double rowHeight;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final rows = (box.maxHeight / rowHeight).floor();
      if (rows <= 0) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: builder(rows, box.maxWidth),
      );
    },
  );
}

/// The first rows of [all] that fit in [rows], the last one giving way to
/// "+N more" when they do not all fit.
List<Widget> _more(int total, int rows, List<Widget> all) {
  if (total <= rows) return all;
  if (rows <= 1) return all.take(rows).toList();
  return [
    ...all.take(rows - 1),
    SizedBox(
      height: _ListRow.height,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text('+${total - rows + 1} more', style: tileLineStyle),
      ),
    ),
  ];
}

/// One row of a tile's list: an optional [leading] mark, the text, and a
/// value on the right.
class _ListRow extends StatelessWidget {
  const _ListRow({required this.text, this.leading, this.trailing, this.onTap});
  static const height = 30.0;
  final Widget? leading;
  final String text;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = SizedBox(
      height: height,
      child: Row(
        children: [
          if (leading != null) ...[
            SizedBox(width: 22, child: Center(child: leading)),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 14.5),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 10),
            Text(
              trailing!,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13.5,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
    return onTap == null
        ? row
        : GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: row,
          );
  }
}

/// The Calendar tile's list: the family calendars' next events (from Home
/// Assistant, read every ten minutes), the school's days and the Telugu
/// festivals when that calendar is on, soonest first.
class _CalendarRows extends StatefulWidget {
  const _CalendarRows({required this.container, required this.now});
  final AppContainer container;
  final DateTime now;

  @override
  State<_CalendarRows> createState() => _CalendarRowsState();
}

class _CalendarRowsState extends State<_CalendarRows> {
  static List<(DateTime, String, bool)> _family = const [];
  static DateTime? _loaded;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final c = widget.container;
    final last = _loaded;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(minutes: 10)) {
      return;
    }
    _loaded = DateTime.now();
    if (!c.phoenixHome.homeAssistantConfigured || c.calendar.enabled.isEmpty) {
      return;
    }
    try {
      final from = DateTime.now();
      final all = await c.calendar.readEvents(
        from,
        from.add(const Duration(days: 14)),
      );
      _family = [
        for (final list in all.values)
          for (final e in list)
            if (e.end.isAfter(from)) (e.start, e.summary, e.allDay),
      ];
      if (mounted) setState(() {});
    } catch (_) {
      // Home Assistant unreachable: the school and festivals still show.
    }
  }

  @override
  Widget build(BuildContext context) {
    final home = widget.container.phoenixHome;
    final now = widget.now;
    final midnight = DateTime(now.year, now.month, now.day);
    final items = <(DateTime, String, bool)>[
      ..._family,
      for (final e in home.school.events.value)
        if (!e.end.isBefore(midnight) &&
            e.start.isBefore(midnight.add(const Duration(days: 30))))
          (e.start.isBefore(midnight) ? midnight : e.start, e.title, e.allDay),
      if (home.telugu.value)
        for (final (d, f) in home.panchang.upcoming(midnight, 30))
          (d, f.split(' (').first, true),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    String when((DateTime, String, bool) e) {
      final day = DateTime(e.$1.year, e.$1.month, e.$1.day);
      final gap = day.difference(midnight).inDays;
      final d = gap == 0
          ? 'Today'
          : gap == 1
          ? 'Tomorrow'
          : DateFormat(gap < 7 ? 'EEE' : 'MMM d').format(day);
      return e.$3 ? d : '$d ${DateFormat.jm().format(e.$1)}';
    }

    if (items.isEmpty) {
      return const Text('Nothing coming up', style: tileLineStyle);
    }
    return _Fit(
      builder: (rows, _) => _more(items.length, rows, [
        for (final e in items) _ListRow(text: e.$2, trailing: when(e)),
      ]),
    );
  }
}

// ── Edit mode ─────────────────────────────────────────────────────────────

/// A tile in edit mode, like a widget on an Android home screen: a white
/// frame; drag the tile to move it, drag the round handle at its corner to
/// resize it (it snaps to whole cells), tap × to hide it.
class _EditFrame extends StatefulWidget {
  const _EditFrame({
    required this.spec,
    required this.resizing,
    required this.onHide,
    this.onEdit,
    required this.page,
    required this.pageCount,
    required this.onToPage,
    required this.onMove,
    required this.onMoveEnd,
    required this.onResizeStart,
    required this.onResize,
    required this.onResizeEnd,
    required this.child,
  });

  final HomeTileSpec spec;
  final bool resizing;
  final VoidCallback onHide;

  /// Change or delete the tile (the family's own tiles only).
  final VoidCallback? onEdit;

  /// The home screen the tile is on, how many there are, and the move to
  /// another (a new one at [pageCount]).
  final int page;
  final int pageCount;
  final ValueChanged<int> onToPage;
  final ValueChanged<Offset> onMove;
  final VoidCallback onMoveEnd;
  final VoidCallback onResizeStart;

  /// The size the finger asks for (the tile's size when the drag began
  /// plus how far the handle moved).
  final ValueChanged<Size> onResize;
  final VoidCallback onResizeEnd;
  final Widget child;

  @override
  State<_EditFrame> createState() => _EditFrameState();
}

class _EditFrameState extends State<_EditFrame> {
  Offset _moved = Offset.zero, _pulled = Offset.zero;
  Size _start = Size.zero;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (_) => _moved = Offset.zero,
          onPanUpdate: (d) => w.onMove(_moved += d.delta),
          onPanEnd: (_) => w.onMoveEnd(),
          onPanCancel: w.onMoveEnd,
          child: w.child,
        ),
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: Colors.white.withValues(alpha: w.resizing ? 1 : 0.8),
                width: w.resizing ? 3 : 2,
              ),
            ),
          ),
        ),
        if (w.resizing)
          Center(
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '${w.spec.w} × ${w.spec.h}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        // Hide (top left).
        Positioned(
          left: -10,
          top: -10,
          child: _Handle(
            icon: Icons.close_rounded,
            tooltip: 'Hide tile',
            onTap: w.onHide,
          ),
        ),
        // Change or delete (bottom left), on the family's own tiles.
        if (w.onEdit != null)
          Positioned(
            left: -10,
            bottom: -10,
            child: _Handle(
              icon: Icons.edit_rounded,
              tooltip: 'Change tile',
              onTap: w.onEdit,
            ),
          ),
        // Another home screen (top right).
        Positioned(
          right: -10,
          top: -10,
          child: PopupMenuButton<int>(
            tooltip: 'Move to another home screen',
            onSelected: w.onToPage,
            itemBuilder: (_) => [
              for (var p = 0; p < w.pageCount; p++)
                if (p != w.page)
                  PopupMenuItem(
                    value: p,
                    child: Text(
                      p == 0 ? 'Move to Home' : 'Move to Home ${p + 1}',
                    ),
                  ),
              if (w.pageCount < maxHomePages)
                PopupMenuItem(
                  value: w.pageCount,
                  child: const Text('Move to a new home screen'),
                ),
            ],
            child: const _Handle(
              icon: Icons.drive_file_move_outline,
              tooltip: 'Move to another home screen',
            ),
          ),
        ),
        // Resize (bottom right): hold and drag.
        Positioned(
          right: -12,
          bottom: -12,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) {
              _pulled = Offset.zero;
              _start = context.size ?? Size.zero;
              w.onResizeStart();
            },
            onPanUpdate: (d) {
              _pulled += d.delta;
              w.onResize(
                Size(_start.width + _pulled.dx, _start.height + _pulled.dy),
              );
            },
            onPanEnd: (_) => w.onResizeEnd(),
            onPanCancel: w.onResizeEnd,
            child: const _Handle(
              icon: Icons.open_in_full_rounded,
              tooltip: 'Drag to resize',
              big: true,
            ),
          ),
        ),
      ],
    );
  }
}

/// A round white handle on a tile's frame.
class _Handle extends StatelessWidget {
  const _Handle({
    required this.icon,
    required this.tooltip,
    this.onTap,
    this.big = false,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final size = big ? 40.0 : 32.0;
    final dot = Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Icon(icon, size: size * 0.55, color: const Color(0xFF1F2937)),
    );
    return Tooltip(
      message: tooltip,
      // A finger-sized touch area round the dot.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(6), child: dot),
      ),
    );
  }
}

/// The edit bar under the grid: hidden tiles back, themes, reset, done.
class HomeEditBar extends StatelessWidget {
  const HomeEditBar({super.key, required this.container});
  final AppContainer container;

  static const _names = {
    'telugu': 'Telugu calendar',
    'kids': 'Kids Portal',
    'photos': 'Photos',
    'school': 'School',
    'apps': 'All apps',
    'smart': 'Smart Home',
    'timers': 'Timers',
    'shopping': 'Shopping list',
    'alarms': 'Alarms',
    'store': 'App Store',
    'settings': 'Settings',
    'calendar': 'Calendar',
    'cameras': 'Cameras',
  };

  @override
  Widget build(BuildContext context) {
    final home = container.phoenixHome;
    return ListenableBuilder(
      listenable: Listenable.merge([
        home.hiddenTiles,
        home.customTiles,
        home.theme,
        home.weatherEffects,
      ]),
      builder: (context, _) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF181B21),
          borderRadius: BorderRadius.circular(24),
        ),
        child: _EditBarLayout(
          children: [
            const Icon(Icons.dashboard_customize_rounded, color: Colors.white),
            const SizedBox(width: 10),
            const Text(
              'Edit home',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final t in homeThemes)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Tooltip(
                          message: t.name,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => unawaited(home.setTheme(t.id)),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: homeTheme(t.id).tiles.first,
                                ),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: home.theme.value == t.id
                                      ? Colors.white
                                      : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                              child: Text(
                                t.name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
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
            TextButton.icon(
              onPressed: () =>
                  unawaited(showCustomTileEditor(context, container)),
              icon: const Icon(Icons.add_box_outlined, color: Colors.white),
              label: const Text(
                'New tile',
                style: TextStyle(color: Colors.white),
              ),
            ),
            if (home.hiddenTiles.value.isNotEmpty)
              PopupMenuButton<String>(
                tooltip: 'Add a tile',
                onSelected: (id) => unawaited(home.setTileHidden(id, false)),
                itemBuilder: (_) => [
                  for (final id in home.hiddenTiles.value)
                    if (_names[id] ?? home.customTile(id)?.title
                        case final name?)
                      PopupMenuItem(value: id, child: Text(name)),
                ],
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Icon(Icons.add_circle_outline, color: Colors.white),
                      SizedBox(width: 6),
                      Text('Add tile', style: TextStyle(color: Colors.white)),
                    ],
                  ),
                ),
              ),
            Tooltip(
              message: 'Weather in the background',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.thunderstorm_rounded,
                    color: Colors.white70,
                    size: 20,
                  ),
                  Switch(
                    value: home.weatherEffects.value,
                    onChanged: (v) => unawaited(home.setWeatherEffects(v)),
                  ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: () {
                home.editing.value = false;
                unawaited(home.setLayout('today'));
              },
              icon: const Icon(Icons.wb_sunny_rounded),
              label: const Text('Today layout'),
            ),
            TextButton(
              onPressed: () => unawaited(home.resetTiles()),
              child: const Text('Reset'),
            ),
            const SizedBox(width: 6),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: homeTheme(home.theme.value).accent,
                foregroundColor: Colors.black,
              ),
              onPressed: () => home.editing.value = false,
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}

/// The edit bar's row on a wide screen; on a narrower one the themes get
/// the first line and the buttons a second (scrolling sideways if need be).
class _EditBarLayout extends StatelessWidget {
  const _EditBarLayout({required this.children});

  /// The bar's parts in order; the [Expanded] one holds the themes.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth >= 1150) return Row(children: children);
      final at = children.indexWhere((w) => w is Expanded);
      final lead = children.sublist(0, at + 1);
      final actions = children.sublist(at + 1);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: lead),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(mainAxisSize: MainAxisSize.min, children: actions),
            ),
          ),
        ],
      );
    },
  );
}

/// One home tile, for tests and previews: [spec]'s face at whatever size
/// it is given.
@visibleForTesting
Widget homeTileForTest(AppContainer c, HomeTileSpec spec) => _Tile(
  container: c,
  spec: spec,
  colors: const [Phx.iris, Phx.gold],
  editing: false,
  onOpenSettings: () {},
);
