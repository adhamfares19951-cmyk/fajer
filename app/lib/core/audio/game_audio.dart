import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// All UI and gameplay sound effects bundled in `app/assets/audio/` (CC0).
enum GameSfx {
  buttonClick('audio/sfx_button_click.ogg'),
  dialogOpen('audio/sfx_dialog_open.ogg'),
  dialogClose('audio/sfx_dialog_close.ogg'),
  claimResource('audio/sfx_claim_resource.ogg'),
  claimCoins('audio/sfx_claim_coins.ogg'),
  upgrade('audio/sfx_upgrade.ogg'),
  trainDone('audio/sfx_train_done.ogg'),
  victory('audio/sfx_victory.ogg'),
  defeat('audio/sfx_defeat.ogg'),
  error('audio/sfx_error.ogg');

  const GameSfx(this.assetPath);

  /// Relative path inside `assets/` as expected by `AssetSource`.
  final String assetPath;

  /// Full Flutter asset bundle key.
  String get bundlePath => 'assets/$assetPath';
}

/// Calm Andalusian / desert background music playlist (CC0).
const List<String> gameBgmTracks = [
  'audio/bgm_city_1.ogg',
  'audio/bgm_city_2.ogg',
  'audio/bgm_city_3.ogg',
];

/// Persisted audio & accessibility motion settings.
class GameFeelPrefs {
  const GameFeelPrefs({
    this.musicEnabled = true,
    this.sfxEnabled = true,
    this.musicVolume = 0.45,
    this.sfxVolume = 0.85,
    this.reducedMotion = false,
  });

  final bool musicEnabled;
  final bool sfxEnabled;
  final double musicVolume;
  final double sfxVolume;
  final bool reducedMotion;

  GameFeelPrefs copyWith({
    bool? musicEnabled,
    bool? sfxEnabled,
    double? musicVolume,
    double? sfxVolume,
    bool? reducedMotion,
  }) =>
      GameFeelPrefs(
        musicEnabled: musicEnabled ?? this.musicEnabled,
        sfxEnabled: sfxEnabled ?? this.sfxEnabled,
        musicVolume: (musicVolume ?? this.musicVolume).clamp(0.0, 1.0),
        sfxVolume: (sfxVolume ?? this.sfxVolume).clamp(0.0, 1.0),
        reducedMotion: reducedMotion ?? this.reducedMotion,
      );
}

/// Persistence contract for audio & reduced-motion preferences.
abstract class GameFeelStorage {
  Future<GameFeelPrefs> load();
  Future<void> save(GameFeelPrefs prefs);
}

class MemoryGameFeelStorage implements GameFeelStorage {
  MemoryGameFeelStorage([this._prefs = const GameFeelPrefs()]);

  GameFeelPrefs _prefs;

  @override
  Future<GameFeelPrefs> load() async => _prefs;

  @override
  Future<void> save(GameFeelPrefs prefs) async {
    _prefs = prefs;
  }
}

class SecureGameFeelStorage implements GameFeelStorage {
  const SecureGameFeelStorage([this._storage = const FlutterSecureStorage()]);

  static const _kMusicOn = 'feel_music_on';
  static const _kSfxOn = 'feel_sfx_on';
  static const _kMusicVol = 'feel_music_vol';
  static const _kSfxVol = 'feel_sfx_vol';
  static const _kReducedMotion = 'feel_reduced_motion';

  final FlutterSecureStorage _storage;

  @override
  Future<GameFeelPrefs> load() async {
    try {
      final musicOn = await _storage.read(key: _kMusicOn);
      final sfxOn = await _storage.read(key: _kSfxOn);
      final musicVol = await _storage.read(key: _kMusicVol);
      final sfxVol = await _storage.read(key: _kSfxVol);
      final reduced = await _storage.read(key: _kReducedMotion);
      return GameFeelPrefs(
        musicEnabled: musicOn == null ? true : musicOn == '1',
        sfxEnabled: sfxOn == null ? true : sfxOn == '1',
        musicVolume: double.tryParse(musicVol ?? '') ?? 0.45,
        sfxVolume: double.tryParse(sfxVol ?? '') ?? 0.85,
        reducedMotion: reduced == '1',
      );
    } catch (_) {
      return const GameFeelPrefs();
    }
  }

  @override
  Future<void> save(GameFeelPrefs prefs) async {
    try {
      await Future.wait([
        _storage.write(key: _kMusicOn, value: prefs.musicEnabled ? '1' : '0'),
        _storage.write(key: _kSfxOn, value: prefs.sfxEnabled ? '1' : '0'),
        _storage.write(
            key: _kMusicVol, value: prefs.musicVolume.toStringAsFixed(2)),
        _storage.write(
            key: _kSfxVol, value: prefs.sfxVolume.toStringAsFixed(2)),
        _storage.write(
            key: _kReducedMotion, value: prefs.reducedMotion ? '1' : '0'),
      ]);
    } catch (_) {
      // Non-fatal: keep in-memory state if secure storage is unavailable.
    }
  }
}

/// Low-level audio playback abstraction so tests never touch platform channels.
abstract class GameAudioBackend {
  Future<void> playSfx(String assetPath, double volume);
  Future<void> playBgm(String assetPath, double volume);
  Future<void> setBgmVolume(double volume);
  Future<void> pauseBgm();
  Future<void> resumeBgm();
  Future<void> stopBgm();
  Stream<void> get onBgmComplete;
  Future<void> dispose();
}

/// No-op backend for widget/unit tests or headless runs.
class SilentAudioBackend implements GameAudioBackend {
  final List<String> playedSfx = [];
  final List<String> playedBgm = [];
  bool bgmPaused = false;
  bool bgmStopped = false;
  double lastBgmVolume = 0.0;
  final _completeController = StreamController<void>.broadcast();

  @override
  Future<void> playSfx(String assetPath, double volume) async {
    playedSfx.add(assetPath);
  }

  @override
  Future<void> playBgm(String assetPath, double volume) async {
    bgmPaused = false;
    bgmStopped = false;
    lastBgmVolume = volume;
    playedBgm.add(assetPath);
  }

  @override
  Future<void> setBgmVolume(double volume) async {
    lastBgmVolume = volume;
  }

  @override
  Future<void> pauseBgm() async {
    bgmPaused = true;
  }

  @override
  Future<void> resumeBgm() async {
    bgmPaused = false;
  }

  @override
  Future<void> stopBgm() async {
    bgmStopped = true;
  }

  @override
  Stream<void> get onBgmComplete => _completeController.stream;

  void emitBgmComplete() => _completeController.add(null);

  @override
  Future<void> dispose() => _completeController.close();
}

/// Real `audioplayers` implementation for Android / iOS.
class AudioplayersBackend implements GameAudioBackend {
  AudioplayersBackend() {
    _bgmPlayer = AudioPlayer(playerId: 'fajr_bgm');
    _sfxPlayer = AudioPlayer(playerId: 'fajr_sfx');
    _bgmPlayer.setReleaseMode(ReleaseMode.stop);
    _sfxPlayer.setPlayerMode(PlayerMode.lowLatency);
    _sfxPlayer.setReleaseMode(ReleaseMode.stop);
  }

  late final AudioPlayer _bgmPlayer;
  late final AudioPlayer _sfxPlayer;

  @override
  Future<void> playSfx(String assetPath, double volume) async {
    try {
      await _sfxPlayer.setVolume(volume.clamp(0.0, 1.0));
      await _sfxPlayer.play(AssetSource(assetPath));
    } catch (_) {
      // Ignore audio failures on emulators or unsupported test environments.
    }
  }

  @override
  Future<void> playBgm(String assetPath, double volume) async {
    try {
      await _bgmPlayer.setVolume(volume.clamp(0.0, 1.0));
      await _bgmPlayer.play(AssetSource(assetPath));
    } catch (_) {}
  }

  @override
  Future<void> setBgmVolume(double volume) async {
    try {
      await _bgmPlayer.setVolume(volume.clamp(0.0, 1.0));
    } catch (_) {}
  }

  @override
  Future<void> pauseBgm() async {
    try {
      await _bgmPlayer.pause();
    } catch (_) {}
  }

  @override
  Future<void> resumeBgm() async {
    try {
      await _bgmPlayer.resume();
    } catch (_) {}
  }

  @override
  Future<void> stopBgm() async {
    try {
      await _bgmPlayer.stop();
    } catch (_) {}
  }

  @override
  Stream<void> get onBgmComplete => _bgmPlayer.onPlayerComplete;

  @override
  Future<void> dispose() async {
    try {
      await _bgmPlayer.dispose();
      await _sfxPlayer.dispose();
    } catch (_) {}
  }
}

/// Single audio & motion-preference controller for the whole app.
///
/// - Separate Music & SFX toggles and volume sliders.
/// - Automatically pauses BGM when the app enters the background and resumes
///   when it returns to the foreground.
/// - Exposes [reducedMotion] so all animations and city life can be turned off
///   from Settings.
class GameAudio extends ChangeNotifier with WidgetsBindingObserver {
  GameAudio({
    GameFeelStorage? storage,
    GameAudioBackend? backend,
  })  : _storage = storage ?? const SecureGameFeelStorage(),
        _backend = backend ??
            (kIsWeb ? SilentAudioBackend() : AudioplayersBackend()) {
    _completeSub = _backend.onBgmComplete.listen((_) => _advanceBgm());
  }

  static GameAudio _instance = GameAudio(
    storage: MemoryGameFeelStorage(),
    backend: SilentAudioBackend(),
  );

  /// Global shared instance. Initialized with real audio in `FajrApp.initState`.
  static GameAudio get instance => _instance;

  /// Replace global instance (used by `FajrApp` on startup and in tests).
  static void setInstance(GameAudio controller) {
    _instance = controller;
  }

  final GameFeelStorage _storage;
  final GameAudioBackend _backend;
  StreamSubscription<void>? _completeSub;

  GameFeelPrefs _prefs = const GameFeelPrefs();
  int _bgmIndex = 0;
  bool _bgmStarted = false;
  bool _inBackground = false;
  bool _observerAttached = false;

  GameFeelPrefs get prefs => _prefs;
  bool get musicEnabled => _prefs.musicEnabled;
  bool get sfxEnabled => _prefs.sfxEnabled;
  double get musicVolume => _prefs.musicVolume;
  double get sfxVolume => _prefs.sfxVolume;
  bool get reducedMotion => _prefs.reducedMotion;
  bool get isInBackground => _inBackground;
  int get currentBgmIndex => _bgmIndex;

  /// Attach lifecycle observer and load saved preferences.
  Future<void> init({bool autoStartMusic = true}) async {
    if (!_observerAttached) {
      WidgetsBinding.instance.addObserver(this);
      _observerAttached = true;
    }
    _prefs = await _storage.load();
    notifyListeners();
    if (autoStartMusic && _prefs.musicEnabled && !_inBackground) {
      await startMusic();
    }
  }

  /// Starts the calm Andalusian background music playlist.
  Future<void> startMusic() async {
    if (!_prefs.musicEnabled || _inBackground) return;
    _bgmStarted = true;
    await _backend.playBgm(gameBgmTracks[_bgmIndex], _prefs.musicVolume);
  }

  Future<void> _advanceBgm() async {
    if (!_bgmStarted || !_prefs.musicEnabled || _inBackground) return;
    _bgmIndex = (_bgmIndex + 1) % gameBgmTracks.length;
    await _backend.playBgm(gameBgmTracks[_bgmIndex], _prefs.musicVolume);
  }

  /// Play a UI or gameplay sound effect if SFX are enabled.
  void playSfx(GameSfx sfx) {
    if (!_prefs.sfxEnabled || _prefs.sfxVolume <= 0) return;
    unawaited(_backend.playSfx(sfx.assetPath, _prefs.sfxVolume));
  }

  Future<void> setMusicEnabled(bool enabled) async {
    if (_prefs.musicEnabled == enabled) return;
    _prefs = _prefs.copyWith(musicEnabled: enabled);
    notifyListeners();
    await _storage.save(_prefs);
    if (enabled && !_inBackground) {
      await startMusic();
    } else {
      await _backend.stopBgm();
      _bgmStarted = false;
    }
  }

  Future<void> setSfxEnabled(bool enabled) async {
    if (_prefs.sfxEnabled == enabled) return;
    _prefs = _prefs.copyWith(sfxEnabled: enabled);
    notifyListeners();
    await _storage.save(_prefs);
  }

  Future<void> setMusicVolume(double volume) async {
    _prefs = _prefs.copyWith(musicVolume: volume);
    notifyListeners();
    await _backend.setBgmVolume(_prefs.musicVolume);
    await _storage.save(_prefs);
  }

  Future<void> setSfxVolume(double volume) async {
    _prefs = _prefs.copyWith(sfxVolume: volume);
    notifyListeners();
    await _storage.save(_prefs);
  }

  Future<void> setReducedMotion(bool enabled) async {
    if (_prefs.reducedMotion == enabled) return;
    _prefs = _prefs.copyWith(reducedMotion: enabled);
    notifyListeners();
    await _storage.save(_prefs);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final background = state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached;

    if (background && !_inBackground) {
      _inBackground = true;
      if (_bgmStarted) {
        unawaited(_backend.pauseBgm());
      }
    } else if (state == AppLifecycleState.resumed && _inBackground) {
      _inBackground = false;
      if (_prefs.musicEnabled) {
        if (_bgmStarted) {
          unawaited(_backend.resumeBgm());
        } else {
          unawaited(startMusic());
        }
      }
    }
  }

  @override
  void dispose() {
    if (_observerAttached) {
      WidgetsBinding.instance.removeObserver(this);
      _observerAttached = false;
    }
    _completeSub?.cancel();
    unawaited(_backend.dispose());
    super.dispose();
  }
}
