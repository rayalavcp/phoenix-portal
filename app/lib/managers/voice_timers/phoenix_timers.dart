import 'dart:async';
import 'dart:math';

import '../../core/command_registry.dart';
import '../../core/event_bus.dart';
import '../../core/events.dart';

/// Timers kept by the kiosk itself, for a Portal without Home Assistant's
/// Voice Satellite (Phoenix Home works without Home Assistant). They feed
/// the timers view the way native Voice Satellite does, through
/// setVoiceTimers and setVoiceTimerAlert under the entity [entity], and
/// take the view's pause, resume, cancel, add, remove and dismiss back as
/// [VoiceTimerAction]s for that entity. Kept in memory: an app restart
/// drops them.
class PhoenixTimers {
  PhoenixTimers(this.bus, this.commands, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final EventBus bus;
  final CommandRegistry commands;
  final DateTime Function() _clock;

  static const entity = 'phoenix.timers';

  final _timers = <String, _Run>{};
  final _ringing = <String, String>{};
  int _next = 1;
  Timer? _tick;
  StreamSubscription<VoiceTimerAction>? _sub;

  bool get isEmpty => _timers.isEmpty && _ringing.isEmpty;

  void init() {
    _sub = bus.on<VoiceTimerAction>().listen((a) {
      if (a.entityId == entity) _act(a);
    });
  }

  /// Starts a timer of [seconds]; answers its id.
  String start(int seconds, String name) {
    final id = 'phx${_next++}';
    final now = _clock().millisecondsSinceEpoch;
    _timers[id] = _Run(name, seconds, now, true, seconds);
    _push();
    return id;
  }

  void _act(VoiceTimerAction a) {
    if (a.action == 'dismiss') {
      _ringing.clear();
      _pushAlert();
      return;
    }
    final t = _timers[a.id];
    if (t == null) return;
    final now = _clock().millisecondsSinceEpoch;
    switch (a.action) {
      case 'pause':
        if (t.active) {
          _timers[a.id] = _Run(t.name, t.left(now), now, false, t.whole);
        }
      case 'resume':
        if (!t.active) {
          _timers[a.id] = _Run(t.name, t.total, now, true, t.whole);
        }
      case 'cancel':
        _timers.remove(a.id);
      case 'add' || 'remove':
        final left = max(
          1,
          t.left(now) + (a.action == 'add' ? a.seconds : -a.seconds),
        );
        _timers[a.id] = _Run(t.name, left, now, t.active, max(t.whole, left));
      default:
        return;
    }
    _push();
  }

  /// Hands the running and paused timers to the view and sets the wake up
  /// for the next one to end.
  /// [due] is the end the wake up was set for: the wake up itself says
  /// that end has come, whatever the wall clock reads.
  void _push([int? due]) {
    _tick?.cancel();
    final now = max(_clock().millisecondsSinceEpoch, due ?? 0);
    final done = [
      for (final e in _timers.entries)
        if (e.value.active && e.value.endsAt <= now) e.key,
    ];
    for (final id in done) {
      _ringing[id] = _timers.remove(id)!.name;
    }
    unawaited(
      commands.execute('setVoiceTimers', {
        'entityId': entity,
        'timers': [
          for (final e in _timers.entries)
            {
              'id': e.key,
              'name': e.value.name,
              'totalSeconds': e.value.total,
              'startedAt': e.value.startedAt,
              'isActive': e.value.active,
              'duration': e.value.whole,
            },
        ],
      }),
    );
    if (done.isNotEmpty) _pushAlert();
    final ends = [
      for (final t in _timers.values)
        if (t.active) t.startedAt + t.total * 1000,
    ];
    if (ends.isEmpty) return;
    final next = ends.reduce(min);
    _tick = Timer(
      Duration(milliseconds: max(0, next - now) + 20),
      () => _push(next),
    );
  }

  void _pushAlert() {
    unawaited(
      commands.execute('setVoiceTimerAlert', {
        'entityId': entity,
        'timers': [
          for (final e in _ringing.entries)
            {'id': e.key, 'name': e.value, 'totalSeconds': 0, 'startedAt': 0},
        ],
      }),
    );
  }

  void dispose() {
    _tick?.cancel();
    unawaited(_sub?.cancel());
  }
}

class _Run {
  const _Run(this.name, this.total, this.startedAt, this.active, this.whole);
  final String name;

  /// Seconds left at [startedAt].
  final int total;
  final int startedAt;
  final bool active;

  /// The whole length, for the progress bar.
  final int whole;

  int get endsAt => startedAt + total * 1000;

  int left(int now) =>
      active ? total - max(0, (now - startedAt) ~/ 1000) : total;
}
