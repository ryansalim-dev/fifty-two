import 'dart:ui';

/// Fifty-Two's own palette. Four suit colours (a four-colour deck) so flush
/// draws read at a glance on a small phone screen.
abstract final class Palette {
  // Table
  static const tableTop = Color(0xFF14323A);
  static const tableBottom = Color(0xFF0B1B22);
  static const tableLine = Color(0x1AFFFFFF);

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
