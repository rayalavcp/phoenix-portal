import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../managers/home/school_service.dart';

/// A picture for a menu item, from words in its name; a plate when none
/// fits.
String foodEmoji(String item) {
  final t = item.toLowerCase();
  const table = [
    (['pizza'], '🍕'),
    (['burger', 'slider'], '🍔'),
    (['hot dog', 'corn dog'], '🌭'),
    (['taco', 'nacho', 'burrito', 'quesadilla', 'enchilada'], '🌮'),
    (
      ['chicken', 'nugget', 'tender', 'wing', 'drumstick', 'popcorn chick'],
      '🍗',
    ),
    (['mac ', 'mac&', 'macaroni', 'cheese'], '🧀'),
    (['spaghetti', 'pasta', 'lasagna', 'noodle', 'ravioli'], '🍝'),
    (
      ['sandwich', 'sub ', 'wrap', 'grilled cheese', 'pb&j', 'uncrustable'],
      '🥪',
    ),
    (['salad', 'lettuce'], '🥗'),
    (
      [
        'broccoli',
        'green bean',
        'peas',
        'vegetable',
        'veggie',
        'cucumber',
        'celery',
      ],
      '🥦',
    ),
    (['carrot'], '🥕'),
    (['corn'], '🌽'),
    (['potato', 'fries', 'tots', 'wedges'], '🍟'),
    (['rice'], '🍚'),
    (['bean'], '🫘'),
    (['apple'], '🍎'),
    (['banana'], '🍌'),
    (['orange', 'mandarin', 'clementine'], '🍊'),
    (['grape'], '🍇'),
    (['strawberr', 'berry'], '🍓'),
    (['pear'], '🍐'),
    (['peach'], '🍑'),
    (['melon'], '🍉'),
    (['pineapple'], '🍍'),
    (['fruit', 'juice'], '🧃'),
    (['milk'], '🥛'),
    (['yogurt', 'parfait'], '🥣'),
    (['cereal', 'oat'], '🥣'),
    (['pancake', 'waffle', 'french toast'], '🥞'),
    (['egg'], '🍳'),
    (['muffin', 'cookie', 'cake', 'brownie'], '🧁'),
    (['bread', 'roll', 'biscuit', 'toast', 'bagel', 'croissant'], '🍞'),
    (['soup', 'chili'], '🍲'),
    (['fish', 'shrimp'], '🐟'),
    (['beef', 'meatball', 'steak', 'pork', 'sausage', 'ham', 'turkey'], '🍖'),
  ];
  for (final (words, emoji) in table) {
    if (words.any(t.contains)) return emoji;
  }
  return '🍽️';
}

/// "13h 46m", "45m", "2 days" for a wait of [d].
String schoolWait(Duration d) {
  if (d.inHours >= 48) return '${(d.inHours / 24).round()} days';
  if (d.inMinutes >= 60) return '${d.inHours}h ${d.inMinutes % 60}m';
  return '${d.inMinutes < 1 ? 1 : d.inMinutes}m';
}

/// Today, Tomorrow, or the weekday name, for [day] seen from [now].
String schoolDayWord(DateTime day, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final d = DateTime(day.year, day.month, day.day);
  final gap = d.difference(today).inDays;
  if (gap == 0) return 'Today';
  if (gap == 1) return 'Tomorrow';
  if (gap < 7) return DateFormat('EEEE').format(d);
  return DateFormat('EEE MMM d').format(d);
}

const _accent = Color(0xFF7FB2FF);
const _warm = Color(0xFFFFC56E);
const _green = Color(0xFF5EE0A0);
const _emoji = ['NotoColorEmoji'];

/// The School tile (the owner's pick, option C): a ring counting down to
/// the bell, or through the school day, the day's bell times, that day's
/// lunch with a picture per item, and the next calendar events with date
/// badges. Fits itself to the space: the ring and lunch on any tile two
/// wide, the events once there is height.
class SchoolTileFace extends StatelessWidget {
  const SchoolTileFace({
    super.key,
    required this.school,
    required this.now,
    this.compact = false,
  });

  final SchoolService school;
  final DateTime now;

  /// One tile across: the ring and the line only.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cfg = school.config.value;
    final m = school.moment(now);
    final word = schoolDayWord(m.day, now);
    final (pill, pillColor) = switch (m.phase) {
      SchoolPhase.during => ('At school', _green),
      SchoolPhase.before when m.target!.difference(now).inMinutes <= 90 => (
        'School soon',
        _warm,
      ),
      SchoolPhase.before => ('Before school', _accent),
      SchoolPhase.after => ('Out for today', _accent),
      SchoolPhase.off => ('No school today', _warm),
      SchoolPhase.noBells => (
        school.isSchoolDay(DateTime(now.year, now.month, now.day))
            ? 'School day'
            : 'No school today',
        _accent,
      ),
    };
    final hours = m.start != null && m.end != null
        ? '$word · ${DateFormat.jm().format(m.start!)} – ${DateFormat.jm().format(m.end!)}'
              '${m.earlyRelease ? ' · early release' : ''}'
        : 'Set the bell times in School settings';
    final lunch = _lunch(m.day);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: LayoutBuilder(
        builder: (context, box) {
          final tallEnough = box.maxHeight >= 250;
          final ringSize = (box.maxHeight * (tallEnough ? 0.36 : 0.62)).clamp(
            70.0,
            124.0,
          );
          final events = tallEnough && !compact
              ? school.upcoming(now, count: box.maxHeight >= 330 ? 2 : 1)
              : const <SchoolEvent>[];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.school_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      cfg.schoolName.isEmpty ? 'School' : cfg.schoolName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (!compact) _Pill(text: pill, color: pillColor),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                m.phase == SchoolPhase.off && m.offReason != null
                    ? '${m.offReason} · next: $hours'
                    : hours,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Ring(moment: m, now: now, size: ringSize),
                    if (!compact) ...[
                      const SizedBox(width: 16),
                      Expanded(
                        child: _Lunch(
                          word: word,
                          items: lunch,
                          hasMenu: cfg.hasMenu,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (events.isNotEmpty) ...[
                const Text(
                  'COMING UP',
                  style: TextStyle(
                    color: Colors.white60,
                    fontSize: 11,
                    letterSpacing: 1.3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                for (final e in events) _Event(event: e, now: now),
              ],
            ],
          );
        },
      ),
    );
  }

  List<String> _lunch(DateTime day) {
    for (final (slug, _) in school.config.value.menuTypes) {
      if (slug.toLowerCase().contains('lunch')) {
        return school.menuOn(slug, day)?.items ?? const [];
      }
    }
    return const [];
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.2),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: 0.6)),
    ),
    child: Text(
      text,
      style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
    ),
  );
}

class _Ring extends StatelessWidget {
  const _Ring({required this.moment, required this.now, required this.size});
  final SchoolMoment moment;
  final DateTime now;
  final double size;

  @override
  Widget build(BuildContext context) {
    final target = moment.target;
    final during = moment.phase == SchoolPhase.during;
    final (big, small) = target == null
        ? (moment.phase == SchoolPhase.noBells
              ? ('🎒', 'school day')
              : ('—', 'no school day soon'))
        : (
            schoolWait(target.difference(now)),
            during ? 'left at school' : 'until school',
          );
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: target == null ? 0 : moment.progress(now),
              strokeWidth: size * 0.075,
              strokeCap: StrokeCap.round,
              backgroundColor: const Color(0x26FFFFFF),
              valueColor: AlwaysStoppedAnimation(during ? _green : _accent),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(size * 0.14),
            child: FittedBox(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    big,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      fontFamilyFallback: _emoji,
                    ),
                  ),
                  Text(
                    small,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Lunch extends StatelessWidget {
  const _Lunch({
    required this.word,
    required this.items,
    required this.hasMenu,
  });
  final String word;
  final List<String> items;
  final bool hasMenu;

  @override
  Widget build(BuildContext context) {
    final title = switch (word) {
      'Today' => "TODAY'S LUNCH",
      'Tomorrow' => "TOMORROW'S LUNCH",
      _ => "${word.toUpperCase()}'S LUNCH",
    };
    return LayoutBuilder(
      builder: (context, box) {
        final rows = ((box.maxHeight - 18) / 34).floor().clamp(1, 5);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _warm,
                fontSize: 11,
                letterSpacing: 1.3,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            if (items.isEmpty)
              Text(
                hasMenu
                    ? 'No menu for that day yet'
                    : 'Add the lunch menu in School settings',
                style: const TextStyle(color: Colors.white60, fontSize: 13),
              )
            else
              for (final item in items.take(rows))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0x22FFFFFF),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Text(
                          foodEmoji(item),
                          style: const TextStyle(
                            fontSize: 16,
                            fontFamilyFallback: _emoji,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          item,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        );
      },
    );
  }
}

class _Event extends StatelessWidget {
  const _Event({required this.event, required this.now});
  final SchoolEvent event;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final s = event.start;
    final last = event.end.subtract(const Duration(days: 1));
    final today = DateTime(now.year, now.month, now.day);
    final days = DateTime(s.year, s.month, s.day).difference(today).inDays;
    final when = days <= 0
        ? 'now'
        : days == 1
        ? 'tomorrow'
        : 'in $days days';
    final multi = event.allDay && last.isAfter(s);
    final sub = multi
        ? '${DateFormat('MMM d').format(s)} – ${DateFormat('MMM d').format(last)} · $when'
        : '${DateFormat('EEEE').format(s)}${event.allDay ? '' : ' · ${DateFormat.jm().format(s)}'} · $when';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Container(
            width: 40,
            padding: const EdgeInsets.symmetric(vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0x26FFFFFF),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Column(
              children: [
                Text(
                  DateFormat('MMM').format(s).toUpperCase(),
                  style: const TextStyle(
                    color: _warm,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${s.day}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
