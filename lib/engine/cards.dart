/// A card is an int 0..51: suit * 13 + (rank - 2). Rank 2..14 (11=J 12=Q 13=K 14=A).
/// Suits follow the playtest simulator: 0 spades, 1 hearts, 2 diamonds, 3 clubs.
typedef CardId = int;

int rankOf(CardId c) => c % 13 + 2;
int suitOf(CardId c) => c ~/ 13;
CardId cardOf(int rank, int suit) => suit * 13 + rank - 2;

const suitNames = ['Spades', 'Hearts', 'Diamonds', 'Clubs'];
const suitSymbols = ['♠', '♥', '♦', '♣'];

String rankLabel(int rank) => switch (rank) {
      11 => 'J',
      12 => 'Q',
      13 => 'K',
      14 => 'A',
      _ => '$rank',
    };

String cardLabel(CardId c) => '${rankLabel(rankOf(c))}${suitSymbols[suitOf(c)]}';

/// Fresh deck in simulator order (suit-major, rank ascending).
List<CardId> newDeck() => List<CardId>.generate(52, (i) => i);
