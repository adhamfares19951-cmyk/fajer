import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/art/game_art.dart';
import '../../../core/audio/game_audio.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';

/// Full-bleed Kit2 loading screen using `loading_screen.webp` and a rotating gameplay tip.
///
/// Never adds artificial wait time — displays while auth or city data is loading.
class GameLoadingScreen extends StatefulWidget {
  const GameLoadingScreen({super.key, this.tipIndex, this.error, this.onRetry});

  /// Optional deterministic tip index for tests and previews.
  final int? tipIndex;

  /// Why loading stopped; with [onRetry] it takes the place of the moving bar.
  final String? error;
  final VoidCallback? onRetry;

  @override
  State<GameLoadingScreen> createState() => _GameLoadingScreenState();
}

class _GameLoadingScreenState extends State<GameLoadingScreen> {
  late int _tipIndex;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _tipIndex = widget.tipIndex ?? (DateTime.now().second ~/ 4);
    if (widget.tipIndex == null) {
      _timer = Timer.periodic(const Duration(seconds: 4), (_) {
        if (!mounted || GameAudio.instance.reducedMotion) return;
        setState(() => _tipIndex++);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final tips = s.loadingTips;
    final tip = tips[_tipIndex % tips.length];
    final reduced = GameAudio.instance.reducedMotion;

    return Scaffold(
      backgroundColor: Kit2Colors.bottom,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            GameArt.loadingScreen,
            fit: BoxFit.cover,
            cacheWidth: 960,
            errorBuilder: (_, __, ___) =>
                const ColoredBox(color: Kit2Colors.bottom),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.0, 0.35, 0.72, 1.0],
                colors: [
                  Color(0x99070D14),
                  Color(0x22070D14),
                  Color(0xB8070D14),
                  Color(0xF5070D14),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 28, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.appTitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppTheme.gold,
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                      shadows: [
                        Shadow(color: Color(0xCC000000), blurRadius: 10),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.tagline,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppTheme.sand,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      shadows: [
                        Shadow(color: Color(0xCC000000), blurRadius: 8),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                        14, 12, 14, 12),
                    decoration: BoxDecoration(
                      color: const Color(0xD90E1A28),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0x66D9A441),
                        width: 1,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.lightbulb_outline,
                              size: 16,
                              color: AppTheme.gold,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              s.loadingTipPrefix,
                              style: const TextStyle(
                                color: AppTheme.gold,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tip,
                          style: const TextStyle(
                            color: AppTheme.ivory,
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (widget.error != null) ...[
                          Text(
                            widget.error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppTheme.ivory,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Center(
                            child: GameButton(label: s.retry, onTap: widget.onRetry),
                          ),
                        ] else ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: reduced ? 0.5 : null,
                              minHeight: 5,
                              backgroundColor: const Color(0x44FFFFFF),
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                AppTheme.gold,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            s.loadingLabel,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppTheme.sand,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
