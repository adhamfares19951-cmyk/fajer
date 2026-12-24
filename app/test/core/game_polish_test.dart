import 'dart:io';

import 'package:fajr_andalus/core/audio/game_audio.dart';
import 'package:fajr_andalus/core/ui/game_polish.dart';
import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('all CC0 SFX, BGM tracks, and LICENSES.md exist in assets/audio/', () {
    for (final sfx in GameSfx.values) {
      final file = File(sfx.bundlePath);
      expect(file.existsSync(), isTrue, reason: 'Missing ${sfx.bundlePath}');
      expect(file.lengthSync(), greaterThan(100));
    }
    for (final bgm in gameBgmTracks) {
      final file = File('assets/$bgm');
      expect(file.existsSync(), isTrue, reason: 'Missing assets/$bgm');
      expect(file.lengthSync(), greaterThan(1000));
    }
    expect(File('assets/audio/LICENSES.md').existsSync(), isTrue);
  });

  test('GameAudio separates music/sfx controls, pauses in background, and persists reducedMotion', () async {
    final storage = MemoryGameFeelStorage();
    final backend = SilentAudioBackend();
    final audio = GameAudio(storage: storage, backend: backend);
    addTearDown(audio.dispose);

    await audio.init(autoStartMusic: true);
    expect(backend.playedBgm, [gameBgmTracks[0]]);

    // Background pauses BGM; foreground resumes it.
    audio.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(backend.bgmPaused, isTrue);
    audio.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(backend.bgmPaused, isFalse);

    // Track completion advances playlist.
    backend.emitBgmComplete();
    await Future<void>.delayed(Duration.zero);
    expect(backend.playedBgm.last, gameBgmTracks[1]);

    // Separate SFX toggle does not stop music.
    audio.playSfx(GameSfx.buttonClick);
    expect(backend.playedSfx, [GameSfx.buttonClick.assetPath]);
    await audio.setSfxEnabled(false);
    audio.playSfx(GameSfx.upgrade);
    expect(backend.playedSfx.length, 1);

    // Separate Music toggle stops music.
    await audio.setMusicEnabled(false);
    expect(backend.bgmStopped, isTrue);

    // Reduced motion persists cleanly.
    await audio.setReducedMotion(true);
    final loaded = await storage.load();
    expect(loaded.reducedMotion, isTrue);
    expect(loaded.musicEnabled, isFalse);
    expect(loaded.sfxEnabled, isFalse);
  });

  testWidgets('GameButton plays buttonClick SFX and AnimatedCounter respects reducedMotion', (tester) async {
    final backend = SilentAudioBackend();
    final audio = GameAudio(
      storage: MemoryGameFeelStorage(const GameFeelPrefs(reducedMotion: false)),
      backend: backend,
    );
    GameAudio.setInstance(audio);
    addTearDown(audio.dispose);

    var tapped = false;
    var count = 100;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Column(
              children: [
                AnimatedCounter(
                  value: count,
                  formatter: (v) => '$v',
                  style: const TextStyle(fontSize: 16),
                ),
                GameButton(
                  label: 'Test',
                  onTap: () => setState(() {
                    tapped = true;
                    count = 250;
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('100'), findsOneWidget);
    await tester.tap(find.text('Test'));
    await tester.pumpAndSettle();

    expect(tapped, isTrue);
    expect(find.text('250'), findsOneWidget);
    expect(backend.playedSfx, contains(GameSfx.buttonClick.assetPath));
  });
}
