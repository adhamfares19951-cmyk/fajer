import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../bloc/city_cubit.dart';
import '../data/alliance_chat_message.dart';
import '../data/city.dart';
import 'alliance_chat_screen.dart';

/// One line with the newest alliance message, over the city and the map. Opens the chat.
///
/// Takes no room without an alliance or before the first answer. It asks the server only
/// while it is on screen and the app is in front.
class LastChatStrip extends StatefulWidget {
  const LastChatStrip({super.key, required this.alliance});

  final AllianceSummary? alliance;

  @override
  State<LastChatStrip> createState() => _LastChatStripState();
}

class _LastChatStripState extends State<LastChatStrip>
    with WidgetsBindingObserver {
  AllianceChatMessage? _message;
  bool _loaded = false;
  bool _inFlight = false;
  bool _visible = false;
  bool _appResumed = true;
  int _intervalSeconds = 20;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Off while another full screen, such as the chat itself, covers this one.
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    _sync();
  }

  @override
  void didUpdateWidget(LastChatStrip old) {
    super.didUpdateWidget(old);
    if (old.alliance?.id == widget.alliance?.id) return;
    _message = null;
    _loaded = false;
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (resumed == _appResumed) return;
    _appResumed = resumed;
    _sync();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool get _active => _visible && _appResumed && widget.alliance != null;

  void _sync() {
    _timer?.cancel();
    if (_active) _refresh();
  }

  Future<void> _refresh() async {
    // The running request schedules the next one, for whatever is on screen by then.
    if (_inFlight) return;
    _inFlight = true;
    final cubit = context.read<CityCubit>();
    final allianceId = widget.alliance?.id;
    var removed = false;
    try {
      final latest = await cubit.fetchLatestAllianceMessage();
      if (!mounted) return;
      if (allianceId == widget.alliance?.id) {
        _intervalSeconds = math.max(5, latest.pollIntervalSeconds);
        if (!_loaded || latest.message != _message) {
          setState(() {
            _loaded = true;
            _message = latest.message;
          });
        }
      }
    } on ApiException catch (e) {
      // Keep the last line through a bad connection, but not after leaving the alliance.
      removed = e.code == 'not_in_alliance';
    } catch (_) {
      // An unreadable answer is not worth a message over the city.
    } finally {
      _inFlight = false;
    }
    if (!mounted) return;
    if (allianceId != widget.alliance?.id) {
      _sync();
      return;
    }
    if (removed) {
      setState(() {
        _message = null;
        _loaded = false;
      });
      unawaited(cubit.load());
      return;
    }
    _timer?.cancel();
    if (_active) {
      _timer = Timer(Duration(seconds: _intervalSeconds), _refresh);
    }
  }

  Future<void> _openChat(AllianceSummary alliance) async {
    final cubit = context.read<CityCubit>();
    final removed = await showAllianceChatScreen(
      context,
      allianceName: alliance.name,
      allianceTag: alliance.tag,
    );
    if (removed == true) await cubit.load();
  }

  @override
  Widget build(BuildContext context) {
    final alliance = widget.alliance;
    if (alliance == null || !_loaded) return const SizedBox.shrink();

    final s = AppStrings.of(context);
    final message = _message;
    const style = TextStyle(color: AppTheme.ivory, fontSize: 13);

    return Semantics(
      button: true,
      label: s.get('alliance_chat_title'),
      child: GestureDetector(
        key: const ValueKey('last_chat_strip'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _openChat(alliance),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: const BoxDecoration(
            color: Color(0xD9101923),
            border: Border.symmetric(
              horizontal: BorderSide(color: Color(0x55D9A441)),
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.chat_bubble_outline,
                  size: 16, color: AppTheme.gold),
              const SizedBox(width: 8),
              Expanded(
                child: message == null
                    ? Text(s.get('alliance_chat_empty'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style.copyWith(color: AppTheme.sand))
                    : Text.rich(
                        TextSpan(
                          children: [
                            // Isolated, so a Latin name can't reorder an Arabic line.
                            TextSpan(
                              text: '\u2068${message.senderName}\u2069: ',
                              style: const TextStyle(
                                color: AppTheme.gold,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            TextSpan(
                              text:
                                  '\u2068${(message.isRallyNotice ? s.rallyChatNoticeText(message.meta!) : message.body).replaceAll(RegExp(r'\s+'), ' ')}\u2069',
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
