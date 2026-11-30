import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/widgets.dart';

/// Sound effects and the ambient loop. Every file in assets/audio/ is
/// synthesized by tool/make_sounds.py.
///
/// iOS: the session is "ambient", so the game mixes with the player's own
/// music and goes quiet with the silent switch. Calls before [init] (and in
/// widget tests, where there is no audio plugin) do nothing.
abstract final class Sound {
  static bool effects = true;
  static bool _music = true;
  static bool _ready = false;
  static final Map<String, AudioPool> _pools = {};
  static final Map<String, DateTime> _last = {};
  static AudioPlayer? _loop;
  static bool _paused = false;
  static int _dealN = 0;
  static int _chipsN = 0;

  static const double musicVolume = 0.32;

  // iOS "ambient" mixes with other audio and follows the silent switch;
  // Android plays as a game without taking audio focus.
  static final AudioContext _ctx = AudioContext(
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
    android: const AudioContextAndroid(
      usageType: AndroidUsageType.game,
      contentType: AndroidContentType.sonification,
      audioFocus: AndroidAudioFocus.none,
    ),
  );

  static const _files = {
    'deal_1': 4, 'deal_2': 4, 'deal_3': 4, 'tap': 3, 'play': 2, 'button': 2, //
    'chips_1': 2, 'chips_2': 2, 'bounty': 3, 'big': 1, 'win': 1, 'lose': 1, 'perk': 1, 'burn': 2,
  };

  /// [startMusic] false loads everything but leaves the loop off (scripted
  /// screenshot scenes) while keeping the player's setting.
  static Future<void> init({required bool effects, required bool music, bool startMusic = true}) async {
    Sound.effects = effects;
    _music = music;
    try {
      FlameAudio.updatePrefix('assets/audio/');
      await AudioPlayer.global.setAudioContext(_ctx);
      for (final e in _files.entries) {
        _pools[e.key] = await FlameAudio.createPool('${e.key}.wav', maxPlayers: e.value, audioContext: _ctx);
      }
      _ready = true;
      WidgetsBinding.instance.addObserver(_Lifecycle());
      if (_music && startMusic) await _startMusic();
    } catch (e) {
      debugPrint('Sound off: $e');
      _ready = false;
    }
  }

  static bool get music => _music;

  static Future<void> setMusic(bool on) async {
    _music = on;
    if (!_ready) return;
    if (on) {
      await _startMusic();
    } else {
      await _loop?.pause();
    }
  }

  static Future<void> _startMusic() async {
    if (_loop == null) {
      _loop = await FlameAudio.loop('ambient.wav', volume: musicVolume, audioContext: _ctx);
    } else {
      await _loop!.resume();
    }
  }

  static void _play(String name, {double volume = 1, int minGapMs = 30}) {
    if (!_ready || !effects) return;
    final now = DateTime.now();
    final last = _last[name];
    if (last != null && now.difference(last).inMilliseconds < minGapMs) return;
    _last[name] = now;
    _pools[name]?.start(volume: volume).ignore();
  }

  static void deal() => _play('deal_${(_dealN++ % 3) + 1}', volume: 0.55, minGapMs: 25);
  static void tap() => _play('tap', volume: 0.5);
  static void button() => _play('button', volume: 0.6, minGapMs: 60);
  static void cardsDown() => _play('play', volume: 0.8);

  /// Chips for points scored: louder for bigger hands.
  static void chips(int points) =>
      _play('chips_${(_chipsN++ % 2) + 1}', volume: (0.35 + points / 80).clamp(0.35, 1.0));
  static void bounty() => _play('bounty', volume: 0.8, minGapMs: 120);
  static void bigHand() => _play('big', volume: 0.7);
  static void win() => _play('win', volume: 0.8);
  static void lose() => _play('lose', volume: 0.6);
  static void perk() => _play('perk', volume: 0.75);
  static void burn() => _play('burn', volume: 0.8);

  static void _pause() {
    if (_ready && _music && !_paused) {
      _paused = true;
      _loop?.pause();
    }
  }

  static void _resume() {
    if (_ready && _music && _paused) {
      _paused = false;
      _loop?.resume();
    }
  }
}

class _Lifecycle with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      Sound._resume();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      Sound._pause();
    }
  }
}
