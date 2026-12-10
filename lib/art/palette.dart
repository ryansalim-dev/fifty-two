import 'dart:ui';

/// The suit colour sets. Lantern is the house four-colour deck; Bold is the
/// card-room black, red, blue and green; Two is plain red and black.
enum SuitColors {
  lantern('Lantern'),
  bold('Bold'),
  two('Two-color');

  const SuitColors(this.title);
  final String title;
}

/// Fifty-Two's own palette. Four suit colours by default (a four-colour
/// deck) so flush draws read at a glance on a small phone screen.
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

  /// Which suit colours are in use. Set from the save at launch and from
  /// the pause menu.
  static SuitColors suitColors = SuitColors.lantern;

  /// Suit colours on card paper.
  static List<Color> get suits => suitsFor(suitColors);

  /// Suit colours on the dark table (spades ink is too dark there).
  static List<Color> get suitsOnDark => suitsOnDarkFor(suitColors);

  static List<Color> suitsFor(SuitColors s) => switch (s) {
        SuitColors.lantern => _lantern,
        SuitColors.bold => _bold,
        SuitColors.two => _two,
      };

  static List<Color> suitsOnDarkFor(SuitColors s) => switch (s) {
        SuitColors.lantern => _lanternOnDark,
        SuitColors.bold => _boldOnDark,
        SuitColors.two => _twoOnDark,
      };

  // Lantern: spades ink, hearts vermilion, diamonds saffron, clubs jade.
  static const _lantern = <Color>[
    Color(0xFF26304A),
    Color(0xFFD2473A),
    Color(0xFFD88B17),
    Color(0xFF1E8A6E),
  ];
  static const _lanternOnDark = <Color>[
    Color(0xFFAEB9DC),
    Color(0xFFE0675A),
    Color(0xFFE8A23A),
    Color(0xFF39B08E),
  ];

  // Bold: the card-room four-colour deck. Black, red, blue, green: hearts
  // and diamonds no longer share a warm hue, which also helps colour-blind
  // players tell them apart.
  static const _bold = <Color>[
    Color(0xFF1C1F26),
    Color(0xFFD12F2A),
    Color(0xFF1F5FD0),
    Color(0xFF178A3A),
  ];
  static const _boldOnDark = <Color>[
    Color(0xFFD3D6DE),
    Color(0xFFF2675C),
    Color(0xFF6EA4FF),
    Color(0xFF4CC46E),
  ];

  // Two-colour: the traditional red and black.
  static const _two = <Color>[
    Color(0xFF1C1F26),
    Color(0xFFD12F2A),
    Color(0xFFD12F2A),
    Color(0xFF1C1F26),
  ];
  static const _twoOnDark = <Color>[
    Color(0xFFD3D6DE),
    Color(0xFFF2675C),
    Color(0xFFF2675C),
    Color(0xFFD3D6DE),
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
