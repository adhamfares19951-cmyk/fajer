import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:fajr_andalus/core/audio/game_audio.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAudioPlayerHandle implements AudioPlayerHandle {
  _FakeAudioPlayerHandle(this.playerId);

  final String playerId;
  final List<String> ops = [];
  AudioContext? lastAudioContext;
  PlayerMode? lastPlayerMode;
  ReleaseMode? lastReleaseMode;
  int playCount = 0;
  bool disposed = false;
  final _completeCtrl = StreamController<void>.broadcast();

  @override
  Future<void> setReleaseMode(ReleaseMode mode) async {
    lastReleaseMode = mode;
    ops.add('setReleaseMode:$mode');
  }

  @override
  Future<void> setPlayerMode(PlayerMode mode) async {
    lastPlayerMode = mode;
    ops.add('setPlayerMode:$mode');
  }

  @override
  Future<void> setAudioContext(AudioContext context) async {
    lastAudioContext = context;
    ops.add('setAudioContext:${context.android.audioFocus}');
  }

  @override
  Future<void> setVolume(double volume) async {
    ops.add('setVolume:${volume.toStringAsFixed(2)}');
  }

  @override
  Future<void> play(Source source) async {
    playCount++;
    ops.add('play:$source');
  }

  @override
  Future<void> pause() async => ops.add('pause');

  @override
  Future<void> resume() async => ops.add('resume');

  @override
  Future<void> stop() async => ops.add('stop');

  @override
  Stream<void> get onPlayerComplete => _completeCtrl.stream;

  @override
  Future<void> dispose() async {
    disposed = true;
    ops.add('dispose');
    await _completeCtrl.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AudioplayersBackend configures SFX with focus none and BGM with gain before first play',
      () async {
    final created = <String, _FakeAudioPlayerHandle>{};
    final backend = AudioplayersBackend(
      playerFactory: (id) =>
          created.putIfAbsent(id, () => _FakeAudioPlayerHandle(id)),
    );

    await backend.playBgm(gameBgmTracks.first, 0.5);
    await backend.playSfx(GameSfx.buttonClick.assetPath, 0.8);

    final bgm = created['fajr_bgm']!;
    final sfxKey = created.keys.firstWhere((k) => k.startsWith('fajr_sfx_'));
    final sfx = created[sfxKey]!;

    expect(bgm.lastAudioContext?.android.audioFocus, AndroidAudioFocus.gain);
    expect(sfx.lastAudioContext?.android.audioFocus, AndroidAudioFocus.none);

    // Context must be set BEFORE first play on both BGM and SFX.
    final bgmCtxIdx = bgm.ops.indexWhere((o) => o.startsWith('setAudioContext:'));
    final bgmPlayIdx = bgm.ops.indexWhere((o) => o.startsWith('play:'));
    expect(bgmCtxIdx, greaterThanOrEqualTo(0));
    expect(bgmCtxIdx, lessThan(bgmPlayIdx));

    final sfxCtxIdx = sfx.ops.indexWhere((o) => o.startsWith('setAudioContext:'));
    final sfxPlayIdx = sfx.ops.indexWhere((o) => o.startsWith('play:'));
    expect(sfxCtxIdx, greaterThanOrEqualTo(0));
    expect(sfxCtxIdx, lessThan(sfxPlayIdx));

    await backend.dispose();
    expect(bgm.disposed, isTrue);
    expect(sfx.disposed, isTrue);
  });

  test('playing the same SFX 10 times executes 10 stop+play pairs in order',
      () async {
    final created = <String, _FakeAudioPlayerHandle>{};
    final backend = AudioplayersBackend(
      playerFactory: (id) =>
          created.putIfAbsent(id, () => _FakeAudioPlayerHandle(id)),
    );

    final futures = List.generate(
      10,
      (_) => backend.playSfx(GameSfx.buttonClick.assetPath, 0.85),
    );
    await Future.wait(futures);

    final sfx = created.values.firstWhere((p) => p.playerId.startsWith('fajr_sfx_'));
    expect(sfx.playCount, 10);

    // Every play is preceded by a stop.
    var stopCount = 0;
    for (var i = 0; i < sfx.ops.length; i++) {
      if (sfx.ops[i] == 'stop') stopCount++;
      if (sfx.ops[i].startsWith('play:')) {
        expect(sfx.ops[i - 2], 'stop');
      }
    }
    expect(stopCount, 10);

    await backend.dispose();
  });

  test('two different SFX played back-to-back use separate players and both play',
      () async {
    final created = <String, _FakeAudioPlayerHandle>{};
    final backend = AudioplayersBackend(
      playerFactory: (id) =>
          created.putIfAbsent(id, () => _FakeAudioPlayerHandle(id)),
    );

    await Future.wait([
      backend.playSfx(GameSfx.buttonClick.assetPath, 0.8),
      backend.playSfx(GameSfx.error.assetPath, 0.8),
    ]);

    final sfxPlayers = created.values
        .where((p) => p.playerId.startsWith('fajr_sfx_'))
        .toList();
    expect(sfxPlayers.length, 2);
    expect(sfxPlayers[0].playCount, 1);
    expect(sfxPlayers[1].playCount, 1);

    await backend.dispose();
  });

  test('disabling SFX persists across a new GameAudio instance with same storage and suppresses playback',
      () async {
    final storage = MemoryGameFeelStorage();
    final backend1 = SilentAudioBackend();
    final audio1 = GameAudio(storage: storage, backend: backend1);
    await audio1.init(autoStartMusic: false);
    await audio1.setSfxEnabled(false);
    audio1.dispose();

    final backend2 = SilentAudioBackend();
    final audio2 = GameAudio(storage: storage, backend: backend2);
    await audio2.init(autoStartMusic: false);

    expect(audio2.sfxEnabled, isFalse);
    audio2.playSfx(GameSfx.buttonClick);
    expect(backend2.playedSfx, isEmpty);

    audio2.dispose();
  });

  test('failed init resets future so next playSfx and playBgm succeed', () async {
    final created = <String, _FakeAudioPlayerHandle>{};
    var failSfxCtx = true;
    var failBgmCtx = true;

    final backend = AudioplayersBackend(
      playerFactory: (id) {
        final handle = _FlakyContextPlayerHandle(
          id,
          shouldFailContext: () {
            if (id == 'fajr_bgm' && failBgmCtx) {
              failBgmCtx = false;
              return true;
            }
            if (id.startsWith('fajr_sfx_') && failSfxCtx) {
              failSfxCtx = false;
              return true;
            }
            return false;
          },
        );
        created[id] = handle;
        return handle;
      },
    );

    // First attempt fails during setAudioContext -> must NOT throw or permanently silence.
    await backend.playBgm(gameBgmTracks.first, 0.5);
    await backend.playSfx(GameSfx.buttonClick.assetPath, 0.8);

    final bgm = created['fajr_bgm']!;
    final sfx = created.values.firstWhere((p) => p.playerId.startsWith('fajr_sfx_'));
    expect(bgm.playCount, 0);
    expect(sfx.playCount, 0);

    // Second attempt retries init and succeeds!
    await backend.playBgm(gameBgmTracks.first, 0.5);
    await backend.playSfx(GameSfx.buttonClick.assetPath, 0.8);
    expect(bgm.playCount, 1);
    expect(sfx.playCount, 1);

    await backend.dispose();
  });
}

class _FlakyContextPlayerHandle extends _FakeAudioPlayerHandle {
  _FlakyContextPlayerHandle(
    super.playerId, {
    required this.shouldFailContext,
  });

  final bool Function() shouldFailContext;

  @override
  Future<void> setAudioContext(AudioContext context) async {
    if (shouldFailContext()) {
      throw Exception('temporary audio context error');
    }
    return super.setAudioContext(context);
  }
}
