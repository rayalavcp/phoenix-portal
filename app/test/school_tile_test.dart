import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:kiosk_satellite/core/logging.dart';
import 'package:kiosk_satellite/managers/home/school_service.dart';
import 'package:kiosk_satellite/ui/home/school_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The School tile's countdown (the owner's pick, option C): bell times
/// 7:45 to 3:10 as an example.
void main() {
  SchoolService service({String start = '7:45', String end = '15:10'}) {
    final s = SchoolService(http.Client(), SharedPreferences.getInstance, Logger());
    s.config.value = SchoolConfig(schoolName: 'Maple Elementary', startTime: start, endTime: end);
    s.events.value = [
      SchoolEvent(DateTime(2026, 12, 4), DateTime(2026, 12, 5), 'Early release'),
      SchoolEvent(DateTime(2026, 12, 21), DateTime(2027, 1, 6), 'Winter break'),
      SchoolEvent(DateTime(2026, 11, 23), DateTime(2026, 11, 28), 'Thanksgiving break'),
    ];
    return s;
  }

  test('after school it counts down to tomorrow morning', () {
    final m = service().moment(DateTime(2026, 11, 30, 18, 4)); // Monday 6:04 PM
    expect(m.phase, SchoolPhase.after);
    expect(m.day, DateTime(2026, 12, 1));
    expect(m.target, DateTime(2026, 12, 1, 7, 45));
    expect(m.from, DateTime(2026, 11, 30, 15, 10));
    expect(schoolWait(m.target!.difference(DateTime(2026, 11, 30, 18, 4))), '13h 41m');
  });

  test('during school it counts down to the end', () {
    final now = DateTime(2026, 12, 1, 11, 27);
    final m = service().moment(now);
    expect(m.phase, SchoolPhase.during);
    expect(m.target, DateTime(2026, 12, 1, 15, 10));
    expect(m.progress(now), closeTo(0.5, 0.01));
  });

  test('before the bell it is today', () {
    final m = service().moment(DateTime(2026, 12, 1, 7, 0));
    expect(m.phase, SchoolPhase.before);
    expect(m.day, DateTime(2026, 12, 1));
    expect(m.target, DateTime(2026, 12, 1, 7, 45));
  });

  test('weekends and breaks skip to the next school day', () {
    final s = service();
    final sat = s.moment(DateTime(2026, 12, 5, 10));
    expect(sat.phase, SchoolPhase.off);
    expect(sat.day, DateTime(2026, 12, 7));
    final brk = s.moment(DateTime(2026, 12, 22, 10));
    expect(brk.phase, SchoolPhase.off);
    expect(brk.offReason, 'Winter break');
    expect(brk.day, DateTime(2027, 1, 6));
    // Friday is an early release day.
    expect(s.moment(DateTime(2026, 12, 3, 18)).earlyRelease, isTrue);
  });

  test('without bell times it still names the day', () {
    final m = service(start: '', end: '').moment(DateTime(2026, 11, 30, 18));
    expect(m.phase, SchoolPhase.noBells);
    expect(m.target, isNull);
  });

  test('coming up lists the next events once each', () {
    final up = service().upcoming(DateTime(2026, 11, 30, 18));
    expect(up.map((e) => e.title), ['Early release', 'Winter break']);
  });

  test('food pictures', () {
    expect(foodEmoji('Chicken Tenders'), '🍗');
    expect(foodEmoji('Pepperoni Pizza'), '🍕');
    expect(foodEmoji('Fresh Apple Slices'), '🍎');
    expect(foodEmoji('1% White Milk'), '🥛');
    expect(foodEmoji('Chef Special'), '🍽️');
  });

  testWidgets('the tile shows the bell times, lunch and what is next', (tester) async {
    final s = service();
    s.menus.value = {
      'Lunch': [
        MenuDay(DateTime(2026, 12, 1), const [
          ('Entrees', ['Chicken Tenders', 'Mac & Cheese']),
          ('Fruit', ['Apple Slices']),
        ]),
      ],
    };
    await tester.binding.setSurfaceSize(const Size(460, 420));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          color: Colors.black,
          child: SchoolTileFace(school: s, now: DateTime(2026, 11, 30, 18, 4)),
        ),
      ),
    );
    expect(find.text('Maple Elementary'), findsOneWidget);
    expect(find.text('Out for today'), findsOneWidget);
    expect(find.textContaining('Tomorrow · 7:45'), findsOneWidget);
    expect(find.textContaining('3:10'), findsOneWidget);
    expect(find.text("TOMORROW'S LUNCH"), findsOneWidget);
    expect(find.text('Chicken Tenders'), findsOneWidget);
    expect(find.text('13h 41m'), findsOneWidget);
    expect(find.text('Early release'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
