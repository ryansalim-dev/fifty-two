/// Deterministic 32-bit PRNG that gives identical sequences on the Dart VM,
/// AOT (iOS/Android) and the web, where ints are JS doubles. Only shifts,
/// xors and a split 32-bit multiply are used, all masked to 32 bits.
class Rng {
  int _s;

  Rng(int seed) : _s = _mix(seed) == 0 ? 0x9E3779B9 : _mix(seed);

  static const int _mask = 0xFFFFFFFF;

  /// 32-bit multiply that stays exact on the web (no product above 2^53).
  static int imul(int a, int b) {
    a &= _mask;
    b &= _mask;
    final ah = (a >> 16) & 0xFFFF, al = a & 0xFFFF;
    final bh = (b >> 16) & 0xFFFF, bl = b & 0xFFFF;
    final mid = ((ah * bl + al * bh) & 0xFFFF) * 65536;
    return (mid + al * bl) % 4294967296;
  }

  /// Murmur3 finalizer: spreads nearby seeds (20261128, 20261129) apart.
  static int _mix(int x) {
    x = x % 4294967296;
    x = (x ^ (x >> 16)) & _mask;
    x = imul(x, 0x85EBCA6B);
    x = (x ^ (x >> 13)) & _mask;
    x = imul(x, 0xC2B2AE35);
    x = (x ^ (x >> 16)) & _mask;
    return x;
  }

  /// xorshift32.
  int nextU32() {
    var x = _s;
    x = (x ^ ((x << 13) & _mask)) & _mask;
    x = (x ^ (x >> 17)) & _mask;
    x = (x ^ ((x << 5) & _mask)) & _mask;
    _s = x;
    return x;
  }

  int nextInt(int n) => nextU32() % n;

  void shuffle<T>(List<T> list) {
    for (var i = list.length - 1; i > 0; i--) {
      final j = nextInt(i + 1);
      final t = list[i];
      list[i] = list[j];
      list[j] = t;
    }
  }

  /// k distinct elements of [pool], without changing [pool].
  List<T> sample<T>(List<T> pool, int k) {
    final copy = List<T>.of(pool);
    final out = <T>[];
    for (var i = 0; i < k && copy.isNotEmpty; i++) {
      final j = nextInt(copy.length);
      out.add(copy[j]);
      copy[j] = copy.last;
      copy.removeLast();
    }
    return out;
  }
}
