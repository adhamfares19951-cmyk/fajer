import 'package:flutter/material.dart';

import '../../../core/art/game_art.dart';
import '../../../core/audio/game_audio.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';

/// Four-slide opening story shown once before founding a city for the first time.
///
/// Features `story_1..4.webp`, a single AR/EN caption line, page indicator dots,
/// Next/Begin action, and an always-visible Skip button.
class OpeningStoryScreen extends StatefulWidget {
  const OpeningStoryScreen({
    super.key,
    required this.onFinish,
    this.initialPage = 0,
  });

  final VoidCallback onFinish;
  final int initialPage;

  @override
  State<OpeningStoryScreen> createState() => _OpeningStoryScreenState();
}

class _OpeningStoryScreenState extends State<OpeningStoryScreen> {
  static const int _pageCount = 4;
  late final PageController _controller;
  late int _page;

  @override
  void initState() {
    super.initState();
    _page = widget.initialPage.clamp(0, _pageCount - 1);
    _controller = PageController(initialPage: _page);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_page >= _pageCount - 1) {
      widget.onFinish();
      return;
    }
    final next = _page + 1;
    if (GameAudio.instance.reducedMotion) {
      _controller.jumpToPage(next);
    } else {
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isLast = _page == _pageCount - 1;

    return Scaffold(
      backgroundColor: Kit2Colors.bottom,
      body: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: _pageCount,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, index) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    GameArt.story(index + 1),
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
                        stops: [0.0, 0.22, 0.62, 1.0],
                        colors: [
                          Color(0x99070D14),
                          Color(0x11070D14),
                          Color(0x99070D14),
                          Color(0xFA070D14),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          // Top Skip button — always clearly visible.
          SafeArea(
            child: Align(
              alignment: AlignmentDirectional.topEnd,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 0),
                child: Material(
                  color: const Color(0xBB0E1A28),
                  shape: StadiumBorder(
                    side: BorderSide(
                      color: AppTheme.gold.withValues(alpha: 0.55),
                    ),
                  ),
                  child: InkWell(
                    key: const ValueKey('story_skip_button'),
                    customBorder: const StadiumBorder(),
                    onTap: widget.onFinish,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      child: Text(
                        s.storySkip,
                        style: const TextStyle(
                          color: AppTheme.ivory,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Bottom caption + dots + action button.
          SafeArea(
            top: false,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 22),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Container(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                        16, 14, 16, 14),
                    decoration: BoxDecoration(
                      color: const Color(0xE60E1A28),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0x77D9A441),
                        width: 1.1,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          s.storyCaption(_page + 1),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppTheme.ivory,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (var i = 0; i < _pageCount; i++)
                              AnimatedContainer(
                                duration: GameAudio.instance.reducedMotion
                                    ? Duration.zero
                                    : const Duration(milliseconds: 200),
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                width: i == _page ? 20 : 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: i == _page
                                      ? AppTheme.gold
                                      : const Color(0x55FFFFFF),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        GameButton(
                          label: isLast ? s.storyStart : s.storyNext,
                          variant: isLast
                              ? GameButtonVariant.green
                              : GameButtonVariant.gold,
                          height: 44,
                          onTap: _next,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
