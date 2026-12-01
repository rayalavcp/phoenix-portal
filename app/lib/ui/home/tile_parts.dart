import 'package:flutter/material.dart';

/// The pieces every home tile is built from, so they read as one set, in
/// the Today screen cards' language: a white icon and bold title, a short
/// live line in white70 under it, small uppercase labels over each part of
/// the content, and status pills in the Phoenix palette.

/// The tile's title row: icon, title and, on the right, an optional
/// [trailing] (a [TilePill]).
class TileHeader extends StatelessWidget {
  const TileHeader({
    super.key,
    required this.icon,
    required this.title,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: Colors.white, size: 26),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      if (trailing != null) ...[const SizedBox(width: 8), trailing!],
    ],
  );
}

/// The live line under the title ("None running", "Today · 7:45 AM").
const tileLineStyle = TextStyle(
  color: Colors.white70,
  fontSize: 13.5,
  fontWeight: FontWeight.w500,
);

/// A small uppercase label over a part of the tile ("TODAY'S LUNCH").
class TileLabel extends StatelessWidget {
  const TileLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(
      color: Colors.white60,
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.3,
    ),
  );
}

/// A status pill: a tint of [color] with its text in [color].
class TilePill extends StatelessWidget {
  const TilePill(this.text, {super.key, required this.color, this.icon});
  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: 0.55)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
        ],
        Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}
