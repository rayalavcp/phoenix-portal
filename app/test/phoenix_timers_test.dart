import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiosk_satellite/app_container.dart';
import 'package:kiosk_satellite/core/command_registry.dart';
import 'package:kiosk_satellite/managers/settings/definitions.dart' as defs;
import 'package:shared_preferences/shared_preferences.dart';

/// Timers on a Portal with no Home Assistant Voice Satellite: the kiosk
/// keeps them itself, so the quick timers and Set a timer work.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<AppContainer> build() async {
    SharedPreferences.setMockInitialValues({});
    final c = AppContainer();
    await c.settings.init();
    await c.settings.set(defs.voiceEnabled, false);
    await c.voiceTimers.init();
    c.commands.register(
      Command(
        name: 'voiceChime',
        description: '',
        handler: (_) async => const CommandResult.ok({'id': 's'}),
      ),
    );
    return c;
  }

  test('a timer can be started without Voice Satellite', () async {
    final c = await build();
    expect(c.voiceTimers.canStart, isTrue);
    fakeAsync((async) {
      c.voiceTimers.start(seconds: 60, name: 'Eggs');
      async.flushMicrotasks();
      final t = c.voiceTimers.timers.value.single;
      expect(t.name, 'Eggs');
      expect(t.active, isTrue);
      expect(c.voiceTimers.alerts.value, isEmpty);
    });
  });

  test('it rings when it ends and the dismiss clears it', () async {
    final c = await build();
    fakeAsync((async) {
      c.voiceTimers.start(seconds: 5, name: '');
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 6));
      async.flushMicrotasks();
      expect(c.voiceTimers.timers.value, isEmpty);
      final alert = c.voiceTimers.alerts.value.single;
      expect(alert.finished, isTrue);
      c.voiceTimers.control(alert.id, 'dismiss');
      async.flushMicrotasks();
      expect(c.voiceTimers.alerts.value, isEmpty);
      c.voiceTimers.dispose();
      async.flushTimers();
    });
  });

  test('pause, resume, cancel and set the time left', () async {
    final c = await build();
    fakeAsync((async) {
      c.voiceTimers.start(seconds: 120, name: '');
      async.flushMicrotasks();
      final id = c.voiceTimers.timers.value.single.id;
      c.voiceTimers.control(id, 'pause');
      async.flushMicrotasks();
      expect(c.voiceTimers.timers.value.single.active, isFalse);
      async.elapse(const Duration(minutes: 5));
      expect(c.voiceTimers.alerts.value, isEmpty);
      c.voiceTimers.control(id, 'resume');
      async.flushMicrotasks();
      expect(c.voiceTimers.timers.value.single.active, isTrue);
      c.voiceTimers.setRemaining(id, 300);
      async.flushMicrotasks();
      final now = DateTime.now();
      expect(c.voiceTimers.timers.value.single.remaining(now), closeTo(300, 2));
      c.voiceTimers.control(id, 'cancel');
      async.flushMicrotasks();
      expect(c.voiceTimers.timers.value, isEmpty);
    });
  });
}
