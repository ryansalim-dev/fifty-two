import 'dart:ui';

import '../engine/progress.dart';

/// Felt colours for one table theme: lit centre, body, and the deep edge
/// (also the screen background behind the table).
class TableLook {
  const TableLook(this.light, this.felt, this.deep);
  final Color light;
  final Color felt;
  final Color deep;
}

enum BackPattern { lattice, rays, chevron }

/// One card back: two stock colours, a trim colour and a pattern.
class BackLook {
  const BackLook(this.mid, this.deep, this.trim, this.pattern);
  final Color mid;
  final Color deep;
  final Color trim;
  final BackPattern pattern;
}

/// The table and card back in use. Set from the save at launch and when the
/// player picks a new one in the collection.
abstract final class Looks {
  static TableTheme table = TableTheme.teal;
  static CardBack back = CardBack.violet;

  static TableLook get tableLook => tableLookOf(table);
  static BackLook get backLook => backLookOf(back);

  static TableLook tableLookOf(TableTheme t) => switch (t) {
        TableTheme.teal => const TableLook(Color(0xFF1F5A5F), Color(0xFF15434A), Color(0xFF071A20)),
        TableTheme.claret => const TableLook(Color(0xFF6A2430), Color(0xFF4E1823), Color(0xFF1A070B)),
        TableTheme.midnight => const TableLook(Color(0xFF23396B), Color(0xFF182A52), Color(0xFF070C1C)),
        TableTheme.moss => const TableLook(Color(0xFF4A5A2A), Color(0xFF35421D), Color(0xFF10150A)),
        TableTheme.plum => const TableLook(Color(0xFF55305E), Color(0xFF3E2146), Color(0xFF140A18)),
        TableTheme.ember => const TableLook(Color(0xFF7A4122), Color(0xFF5A2D16), Color(0xFF1C0D06)),
      };

  static BackLook backLookOf(CardBack b) => switch (b) {
        CardBack.violet => const BackLook(Color(0xFF3C2F6E), Color(0xFF2A1F4D), Color(0xFFE2B862), BackPattern.lattice),
        CardBack.oxblood => const BackLook(Color(0xFF7A2630), Color(0xFF4A121A), Color(0xFFE9C27A), BackPattern.rays),
        CardBack.navy => const BackLook(Color(0xFF24406E), Color(0xFF142645), Color(0xFFD9DEE8), BackPattern.chevron),
        CardBack.jade => const BackLook(Color(0xFF1E6B58), Color(0xFF0F3D33), Color(0xFFE2B862), BackPattern.lattice),
        CardBack.ivory => const BackLook(Color(0xFFF3EAD6), Color(0xFFD9CBAE), Color(0xFF5A3A22), BackPattern.chevron),
        CardBack.goldLeaf => const BackLook(Color(0xFF2B2418), Color(0xFF14100A), Color(0xFFF2CF72), BackPattern.rays),
      };
}
