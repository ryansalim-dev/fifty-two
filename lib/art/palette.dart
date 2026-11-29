import 'dart:ui';

/// Fifty-Two's own palette. Four suit colours (a four-colour deck) so flush
/// draws read at a glance on a small phone screen.
abstract final class Palette {
  // Table
  static const tableTop = Color(0xFF14323A);
  static const tableBottom = Color(0xFF0B1B22);
  static const tableLine = Color(0x1AFFFFFF);

  // The card room
  static const felt = Color(0xFF15434A);
  static const feltLight = Color(0xFF1F5A5F);
  static const feltDeep = Color(0xFF071A20);
  static const lantern = Color(0xFFFFC772);
  static const walnut = Color(0xFF2B1A10);
  static const walnutLight = Color(0xFF5A3A22);

  // Burn
  static const ember = Color(0xFFF2762E);
  static const emberHot = Color(0xFFFFD66B);
  static const emberDeep = Color(0xFFB8321C);

  // Bounty
  static const bounty = Color(0xFFF0C24B);
  static const bountyDead = Color(0x40F3ECDD);

  // Card stock
  static const paper = Color(0xFFF6EFE2);
  static const paperShade = Color(0xFFE9DFCC);
  static const paperEdge = Color(0xFFCDBFA6);

  // Suits: spades ink, hearts vermilion, diamonds saffron, clubs jade.
  static const suits = <Color>[
    Color(0xFF26304A),
    Color(0xFFD2473A),
    Color(0xFFD88B17),
    Color(0xFF1E8A6E),
  ];

  /// Suit colours on the dark table (spades ink is too dark there).
  static const suitsOnDark = <Color>[
    Color(0xFFAEB9DC),
    Color(0xFFE0675A),
    Color(0xFFE8A23A),
    Color(0xFF39B08E),
  ];

  // Card back
  static const backDeep = Color(0xFF2A1F4D);
  static const backMid = Color(0xFF3C2F6E);
  static const brass = Color(0xFFE2B862);
  static const brassDim = Color(0x80E2B862);

  // UI
  static const ink = Color(0xFFF3ECDD);
  static const inkDim = Color(0xB3F3ECDD);
  static const inkFaint = Color(0x59F3ECDD);
  static const accent = Color(0xFFE2B862);
  static const good = Color(0xFF6FD3A8);
  static const bad = Color(0xFFF08A7E);
  static const panel = Color(0x2E000000);
  static const panelLine = Color(0x26F3ECDD);
}
