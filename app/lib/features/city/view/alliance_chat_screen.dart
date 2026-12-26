import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/audio/game_audio.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../bloc/city_cubit.dart';
import '../data/alliance_chat_message.dart';
import 'block_player.dart';

/// Opens the alliance chat screen. Returns `true` if the player is no longer in the alliance.
Future<bool?> showAllianceChatScreen(
  BuildContext context, {
  required String allianceName,
  required String allianceTag,
}) {
  final cubit = context.read<CityCubit>();
  return Navigator.of(context).push<bool>(
    gamePageRoute<bool>(
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: AllianceChatScreen(
          allianceName: allianceName,
          allianceTag: allianceTag,
        ),
      ),
    ),
  );
}

String _newClientMessageId() {
  final rng = math.Random.secure();
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int start, int end) => bytes
      .sublist(start, end)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}

class AllianceChatScreen extends StatefulWidget {
  const AllianceChatScreen({
    super.key,
    required this.allianceName,
    required this.allianceTag,
    this.enablePolling = true,
  });

  final String allianceName;
  final String allianceTag;

  /// Allows tests to disable periodic polling timers if desired.
  final bool enablePolling;

  @override
  State<AllianceChatScreen> createState() => _AllianceChatScreenState();
}

class _AllianceChatScreenState extends State<AllianceChatScreen>
    with WidgetsBindingObserver {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  List<AllianceChatMessage> _messages = [];
  List<AllianceChatMessage> _pending = [];
  bool _loading = true;
  bool _loadingOlder = false;
  ApiException? _loadError;
  bool _hasMoreOlder = false;
  int _lastScannedId = 0;
  int? _oldestScannedId;
  int _pollIntervalSeconds = 5;
  int _maxLength = 300;

  Timer? _pollTimer;
  bool _pollInFlight = false;
  bool _appResumed = true;
  bool _exitedOnKick = false;
  bool _hasUnreadNew = false;
  ModalRoute<dynamic>? _ownRoute;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _inputCtrl.addListener(_onInputChanged);
    _scrollCtrl.addListener(_onScrollChanged);
    _loadInitial();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ownRoute = ModalRoute.of(context);
    _syncPollingState();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    _syncPollingState();
  }

  @override
  void dispose() {
    _stopPolling();
    WidgetsBinding.instance.removeObserver(this);
    _inputCtrl.removeListener(_onInputChanged);
    _scrollCtrl.removeListener(_onScrollChanged);
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    if (mounted) setState(() {});
  }

  void _onScrollChanged() {
    if (_hasUnreadNew && _isNearBottom() && mounted) {
      setState(() => _hasUnreadNew = false);
    }
  }

  bool _isNearBottom() {
    if (!_scrollCtrl.hasClients) return true;
    return _scrollCtrl.offset <= 80;
  }

  bool get _canPoll {
    if (!widget.enablePolling || !mounted || !_appResumed || _exitedOnKick) {
      return false;
    }
    if (!TickerMode.valuesOf(context).enabled) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    return !_loading && _loadError == null;
  }

  void _syncPollingState() {
    if (_canPoll) {
      _startPolling();
    } else {
      _stopPolling();
    }
  }

  void _startPolling() {
    if (_pollTimer != null) return;
    _pollTimer = Timer.periodic(
      Duration(seconds: math.max(1, _pollIntervalSeconds)),
      (_) => _pollNewMessages(),
    );
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void _handleNotInAlliance() {
    if (_exitedOnKick || !mounted) return;
    _exitedOnKick = true;
    _stopPolling();
    GameAudio.instance.playSfx(GameSfx.error);
    final s = AppStrings.of(context);
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _messages = [];
      _pending = [];
      _loading = false;
      _loadError = null;
      _hasUnreadNew = false;
    });
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(s.get('alliance_chat_kicked')),
        backgroundColor: const Color(0xFFB33A2E),
      ));
    // Close any modal/dialog routes above this screen first (cancelling them with null),
    // then pop this chat screen with `true` so AllianceScreen reloads.
    final own = _ownRoute;
    if (own != null && own.isActive) {
      nav.popUntil((route) => route == own);
      if (own.isCurrent) {
        nav.pop(true);
      }
    } else if (nav.canPop()) {
      nav.pop(true);
    }
  }

  Future<void> _loadInitial() async {
    _stopPolling();
    setState(() {
      _loading = true;
      _loadError = null;
      _hasUnreadNew = false;
    });
    try {
      final cubit = context.read<CityCubit>();
      var page = await cubit.fetchAllianceChat();
      if (!mounted || _exitedOnKick) return;

      var collected = List<AllianceChatMessage>.from(page.messages);
      var hasMore = page.hasMore;
      final lastScanned = page.lastScannedId;
      var oldestScanned = page.nextBeforeId;
      final pollInterval = page.pollIntervalSeconds;
      final maxLen = page.maxLength;

      // If the initial page was entirely filtered out (blocked senders), auto-walk older pages up to 5 times.
      var autoPages = 0;
      while (collected.isEmpty &&
          hasMore &&
          oldestScanned != null &&
          autoPages < 5) {
        autoPages++;
        final older = await cubit.fetchAllianceChat(beforeId: oldestScanned);
        if (!mounted || _exitedOnKick) return;
        collected = _mergeMessages(older.messages, collected);
        hasMore = older.hasMore;
        oldestScanned = older.nextBeforeId;
      }

      setState(() {
        _messages = collected;
        _hasMoreOlder = hasMore;
        _lastScannedId = lastScanned;
        _oldestScannedId = oldestScanned;
        _pollIntervalSeconds = pollInterval;
        _maxLength = maxLen;
        _loading = false;
        _loadError = null;
      });
      _scrollToBottom();
      _syncPollingState();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'not_in_alliance') {
        _handleNotInAlliance();
        return;
      }
      GameAudio.instance.playSfx(GameSfx.error);
      setState(() {
        _loading = false;
        _loadError = e;
      });
    } catch (_) {
      if (!mounted) return;
      GameAudio.instance.playSfx(GameSfx.error);
      setState(() {
        _loading = false;
        _loadError = const ApiException(message: 'unknown');
      });
    }
  }

  Future<void> _loadOlder() async {
    if (_loadingOlder || !_hasMoreOlder || _oldestScannedId == null) return;
    setState(() => _loadingOlder = true);
    try {
      final cubit = context.read<CityCubit>();
      var collected = <AllianceChatMessage>[];
      var hasMore = _hasMoreOlder;
      var nextBefore = _oldestScannedId;
      var autoPages = 0;

      while (collected.isEmpty &&
          hasMore &&
          nextBefore != null &&
          autoPages < 5) {
        autoPages++;
        final page = await cubit.fetchAllianceChat(beforeId: nextBefore);
        if (!mounted || _exitedOnKick) return;
        collected = _mergeMessages(page.messages, collected);
        hasMore = page.hasMore;
        nextBefore = page.nextBeforeId;
      }

      // With ListView(reverse: true), older messages append at the far end of the scroll axis,
      // so the current reading position stays anchored naturally without estimating maxScrollExtent.
      setState(() {
        _messages = _mergeMessages(collected, _messages);
        _hasMoreOlder = hasMore;
        _oldestScannedId = nextBefore;
        _loadingOlder = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'not_in_alliance') {
        _handleNotInAlliance();
        return;
      }
      setState(() => _loadingOlder = false);
      _showErrorSnack(e);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingOlder = false);
    }
  }

  Future<void> _pollNewMessages() async {
    if (_pollInFlight || !_canPoll) return;
    _pollInFlight = true;
    try {
      final cubit = context.read<CityCubit>();
      final wasNearBottom = _isNearBottom();
      var guard = 0;
      var keepGoing = true;
      var addedAny = false;
      final existingIds = _messages.map((m) => m.id).toSet();

      while (keepGoing && guard < 5 && mounted && !_exitedOnKick && _canPoll) {
        guard++;
        final page = await cubit.fetchAllianceChat(afterId: _lastScannedId);
        if (!mounted || _exitedOnKick) return;

        final prevCursor = _lastScannedId;
        final nextCursor = math.max(_lastScannedId, page.lastScannedId);
        _lastScannedId = nextCursor;

        if (page.messages.isNotEmpty) {
          if (page.messages.any((m) => !existingIds.contains(m.id))) {
            addedAny = true;
          }
          final sentClientIds =
              page.messages.map((m) => m.clientMessageId).toSet();
          setState(() {
            _messages = _mergeMessages(_messages, page.messages);
            _pending = _pending
                .where((p) => !sentClientIds.contains(p.clientMessageId))
                .toList();
          });
        }

        // Continue immediately if a full page was scanned (even if all rows were blocked).
        keepGoing = page.hasMore && nextCursor > prevCursor;
      }

      if (addedAny && mounted) {
        if (wasNearBottom) {
          _scrollToBottom();
        } else {
          setState(() => _hasUnreadNew = true);
        }
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'not_in_alliance') {
        _handleNotInAlliance();
      }
    } catch (_) {
      // Transient polling errors are silently retried on the next tick.
    } finally {
      _pollInFlight = false;
    }
  }

  List<AllianceChatMessage> _mergeMessages(
    List<AllianceChatMessage> first,
    List<AllianceChatMessage> second,
  ) {
    final byId = <int, AllianceChatMessage>{};
    for (final m in first) {
      byId[m.id] = m;
    }
    for (final m in second) {
      byId[m.id] = m;
    }
    final merged = byId.values.toList()..sort((a, b) => a.id.compareTo(b.id));
    return merged;
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      _scrollCtrl.jumpTo(0);
    });
  }

  Future<void> _sendFromInput() async {
    final raw = _inputCtrl.text;
    final charLen = chatCharLength(raw);
    if (charLen < 1) return;
    if (charLen > _maxLength) {
      GameAudio.instance.playSfx(GameSfx.error);
      _showErrorSnack(
        const ApiException(message: 'too_long', code: 'message_too_long'),
      );
      return;
    }

    final body = raw.trim();
    final clientId = _newClientMessageId();
    _inputCtrl.clear();

    final city = context.read<CityCubit>().state.city;
    final optimistic = AllianceChatMessage(
      id: -DateTime.now().microsecondsSinceEpoch,
      allianceId: 0,
      clientMessageId: clientId,
      senderCityId: city?.id ?? 0,
      senderName: city?.name ?? '',
      senderRank: 1,
      body: body,
      isMine: true,
      createdAt: DateTime.now(),
      status: AllianceChatDeliveryStatus.sending,
    );

    setState(() {
      _pending = [..._pending, optimistic];
    });
    _scrollToBottom();
    await _dispatchSend(optimistic);
  }

  Future<void> _retryPending(AllianceChatMessage failed) async {
    final retrying = failed.copyWith(
      status: AllianceChatDeliveryStatus.sending,
      errorCode: null,
      isNetworkError: false,
    );
    setState(() {
      _pending = _pending
          .map((p) => p.clientMessageId == failed.clientMessageId ? retrying : p)
          .toList();
    });
    await _dispatchSend(retrying);
  }

  Future<void> _dispatchSend(AllianceChatMessage pending) async {
    try {
      final saved = await context.read<CityCubit>().sendAllianceChat(
            body: pending.body,
            clientMessageId: pending.clientMessageId,
          );
      if (!mounted || _exitedOnKick) return;
      GameAudio.instance.playSfx(GameSfx.buttonClick);
      // Do NOT advance _lastScannedId here; only read responses advance the cursor
      // so messages from allies with smaller IDs are never skipped.
      setState(() {
        _pending = _pending
            .where((p) => p.clientMessageId != pending.clientMessageId)
            .toList();
        _messages = _mergeMessages(_messages, [saved]);
      });
      _scrollToBottom();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'not_in_alliance') {
        _handleNotInAlliance();
        return;
      }
      GameAudio.instance.playSfx(GameSfx.error);
      setState(() {
        _pending = _pending
            .map((p) => p.clientMessageId == pending.clientMessageId
                ? p.copyWith(
                    status: AllianceChatDeliveryStatus.failed,
                    errorCode: e.code,
                    isNetworkError: e.isNetwork,
                  )
                : p)
            .toList();
      });
      _showErrorSnack(e);
    } catch (_) {
      if (!mounted) return;
      GameAudio.instance.playSfx(GameSfx.error);
      setState(() {
        _pending = _pending
            .map((p) => p.clientMessageId == pending.clientMessageId
                ? p.copyWith(
                    status: AllianceChatDeliveryStatus.failed,
                    isNetworkError: true,
                  )
                : p)
            .toList();
      });
    }
  }

  void _editFailed(AllianceChatMessage failed) {
    setState(() {
      _pending = _pending
          .where((p) => p.clientMessageId != failed.clientMessageId)
          .toList();
    });
    _inputCtrl.text = failed.body;
    _inputCtrl.selection = TextSelection.collapsed(offset: failed.body.length);
  }

  void _deleteFailed(AllianceChatMessage failed) {
    setState(() {
      _pending = _pending
          .where((p) => p.clientMessageId != failed.clientMessageId)
          .toList();
    });
  }

  void _showErrorSnack(ApiException e) {
    if (!mounted) return;
    final s = AppStrings.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(s.error(e.code, network: e.isNetwork)),
        backgroundColor: const Color(0xFFB33A2E),
      ));
  }

  Future<void> _openMessageActions(AllianceChatMessage msg) async {
    if (msg.isMine || msg.status != AllianceChatDeliveryStatus.sent) return;
    final s = AppStrings.of(context);

    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppTheme.panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${msg.senderName} · R${msg.senderRank}',
                style: const TextStyle(
                  color: AppTheme.gold,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.flag_outlined, color: AppTheme.gold),
                title: Text(
                  s.get('alliance_chat_report'),
                  style: const TextStyle(color: AppTheme.ivory),
                ),
                onTap: () => Navigator.of(ctx).pop('report'),
              ),
              ListTile(
                leading: const Icon(Icons.block, color: Color(0xFFE06D6D)),
                title: Text(
                  s.blockPlayer,
                  style: const TextStyle(color: Color(0xFFE06D6D)),
                ),
                onTap: () => Navigator.of(ctx).pop('block'),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || _exitedOnKick || choice == null) return;
    if (choice == 'report') {
      await _reportMessage(msg);
    } else if (choice == 'block') {
      final blocked = await blockPlayerFlow(
        context,
        cityId: msg.senderCityId,
        cityName: msg.senderName,
      );
      if (blocked && mounted && !_exitedOnKick) {
        setState(() {
          _messages = _messages
              .where((m) => m.senderCityId != msg.senderCityId)
              .toList();
        });
      }
    }
  }

  Future<void> _reportMessage(AllianceChatMessage msg) async {
    final s = AppStrings.of(context);
    final sure = await confirmAction(
      context,
      title: s.get('alliance_chat_report'),
      message: s.fill('alliance_chat_report_ask', msg.senderName),
      confirmLabel: s.get('alliance_chat_report'),
    );
    if (!sure || !mounted || _exitedOnKick) return;

    try {
      await context.read<CityCubit>().reportAllianceMessage(messageId: msg.id);
      if (!mounted) return;
      GameAudio.instance.playSfx(GameSfx.buttonClick);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(s.get('alliance_chat_reported')),
        ));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'not_in_alliance') {
        _handleNotInAlliance();
        return;
      }
      GameAudio.instance.playSfx(GameSfx.error);
      _showErrorSnack(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final charLen = chatCharLength(_inputCtrl.text);
    final overLimit = charLen > _maxLength;
    final allItems = [..._messages, ..._pending];

    return GameScreenScaffold(
      bgKey: 'alliance',
      scrimOpacity: 0.42,
      useSafeArea: false,
      appBar: AppBar(
        backgroundColor: AppTheme.panel,
        foregroundColor: AppTheme.ivory,
        titleSpacing: 0,
        centerTitle: true,
        title: GameTitleRibbon(
          title: '${s.get('alliance_chat_title')} · [${widget.allianceTag}]',
          height: 44,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _loadInitial,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                _buildBody(context, s, allItems),
                if (_hasUnreadNew)
                  Positioned(
                    bottom: 10,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: ElevatedButton.icon(
                        key: const ValueKey('alliance_chat_new_messages_btn'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.gold,
                          foregroundColor: const Color(0xFF0E1621),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                        ),
                        onPressed: () {
                          setState(() => _hasUnreadNew = false);
                          _scrollToBottom();
                        },
                        icon: const Icon(Icons.arrow_downward, size: 16),
                        label: Text(
                          s.get('alliance_chat_new_messages'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (!_loading && _loadError == null)
            _buildComposer(context, s, charLen, overLimit),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AppStrings s,
    List<AllianceChatMessage> items,
  ) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.gold),
      );
    }

    if (_loadError != null && items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: GamePanel(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.wifi_off, color: AppTheme.gold, size: 36),
                const SizedBox(height: 10),
                Text(
                  s.get('alliance_chat_load_error'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                GameButton(
                  label: s.get('alliance_chat_retry'),
                  onTap: _loadInitial,
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.chat_bubble_outline,
                color: AppTheme.sand,
                size: 44,
              ),
              const SizedBox(height: 10),
              Text(
                s.get('alliance_chat_empty'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.sand, fontSize: 14),
              ),
              if (_hasMoreOlder) ...[
                const SizedBox(height: 12),
                _loadingOlder
                    ? const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.gold,
                        ),
                      )
                    : TextButton.icon(
                        onPressed: _loadOlder,
                        icon: const Icon(Icons.history, color: AppTheme.gold),
                        label: Text(
                          s.get('alliance_chat_load_older'),
                          style: const TextStyle(color: AppTheme.gold),
                        ),
                      ),
              ],
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollCtrl,
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      itemCount: items.length + (_hasMoreOlder ? 1 : 0),
      itemBuilder: (context, index) {
        if (_hasMoreOlder && index == items.length) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Center(
              child: _loadingOlder
                  ? const SizedBox(
                      height: 24,
                      width: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppTheme.gold,
                      ),
                    )
                  : TextButton.icon(
                      onPressed: _loadOlder,
                      icon: const Icon(Icons.history, color: AppTheme.gold),
                      label: Text(
                        s.get('alliance_chat_load_older'),
                        style: const TextStyle(color: AppTheme.gold),
                      ),
                    ),
            ),
          );
        }

        final msg = items[items.length - 1 - index];
        return _buildMessageBubble(context, s, msg);
      },
    );
  }

  Widget _buildMessageBubble(
    BuildContext context,
    AppStrings s,
    AllianceChatMessage msg,
  ) {
    final isMine = msg.isMine;
    final align = isMine ? Alignment.centerRight : Alignment.centerLeft;
    final bgColor = isMine
        ? const Color(0xFF1F3B4D).withValues(alpha: 0.92)
        : AppTheme.panel.withValues(alpha: 0.92);
    final borderColor = msg.status == AllianceChatDeliveryStatus.failed
        ? const Color(0xFFE06D6D)
        : (isMine ? AppTheme.gold.withValues(alpha: 0.5) : AppTheme.sand.withValues(alpha: 0.25));

    final timeLabel = msg.createdAt != null
        ? '${msg.createdAt!.toLocal().hour.toString().padLeft(2, '0')}:${msg.createdAt!.toLocal().minute.toString().padLeft(2, '0')}'
        : '';

    return Align(
      alignment: align,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        child: GestureDetector(
          onLongPress: isMine ? null : () => _openMessageActions(msg),
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor, width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        '${msg.senderName} · R${msg.senderRank}',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isMine ? AppTheme.gold : AppTheme.sand,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    if (timeLabel.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(
                        timeLabel,
                        style: TextStyle(
                          color: AppTheme.sand.withValues(alpha: 0.7),
                          fontSize: 10,
                        ),
                      ),
                    ],
                    if (!isMine &&
                        msg.status == AllianceChatDeliveryStatus.sent) ...[
                      const SizedBox(width: 4),
                      InkWell(
                        key: ValueKey('chat_more_${msg.id}'),
                        onTap: () => _openMessageActions(msg),
                        child: Icon(
                          Icons.more_horiz,
                          size: 16,
                          color: AppTheme.sand.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  msg.body,
                  style: const TextStyle(color: AppTheme.ivory, fontSize: 14),
                ),
                if (msg.status == AllianceChatDeliveryStatus.sending) ...[
                  const SizedBox(height: 4),
                  Text(
                    s.get('alliance_chat_sending'),
                    style: TextStyle(
                      color: AppTheme.sand.withValues(alpha: 0.75),
                      fontSize: 11,
                    ),
                  ),
                ] else if (msg.status == AllianceChatDeliveryStatus.failed) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: Color(0xFFE06D6D),
                        size: 14,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        s.get('alliance_chat_send_failed'),
                        style: const TextStyle(
                          color: Color(0xFFE06D6D),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (msg.isRetryable)
                        InkWell(
                          key: ValueKey('chat_retry_${msg.clientMessageId}'),
                          onTap: () => _retryPending(msg),
                          child: Text(
                            s.get('alliance_chat_retry'),
                            style: const TextStyle(
                              color: AppTheme.gold,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        )
                      else ...[
                        InkWell(
                          key: ValueKey('chat_edit_${msg.clientMessageId}'),
                          onTap: () => _editFailed(msg),
                          child: Text(
                            s.get('alliance_chat_edit'),
                            style: const TextStyle(
                              color: AppTheme.gold,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        InkWell(
                          key: ValueKey('chat_delete_${msg.clientMessageId}'),
                          onTap: () => _deleteFailed(msg),
                          child: Text(
                            s.get('alliance_chat_delete'),
                            style: const TextStyle(
                              color: Color(0xFFE06D6D),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildComposer(
    BuildContext context,
    AppStrings s,
    int charLen,
    bool overLimit,
  ) {
    return Container(
      color: AppTheme.panel,
      padding: EdgeInsets.only(
        left: 10,
        right: 10,
        top: 8,
        bottom: math.max(10, MediaQuery.of(context).padding.bottom + 8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('alliance_chat_input'),
                  controller: _inputCtrl,
                  minLines: 1,
                  maxLines: 3,
                  style: const TextStyle(color: AppTheme.ivory, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: s.get('alliance_chat_hint'),
                    hintStyle: TextStyle(
                      color: AppTheme.sand.withValues(alpha: 0.7),
                    ),
                    filled: true,
                    fillColor: const Color(0xFF0E1621),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: overLimit
                            ? const Color(0xFFE06D6D)
                            : AppTheme.gold.withValues(alpha: 0.35),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                key: const ValueKey('alliance_chat_send_btn'),
                tooltip: s.get('alliance_chat_send'),
                onPressed:
                    charLen > 0 && !overLimit ? _sendFromInput : null,
                icon: Icon(
                  Icons.send,
                  color: charLen > 0 && !overLimit
                      ? AppTheme.gold
                      : AppTheme.sand.withValues(alpha: 0.35),
                ),
              ),
            ],
          ),
          if (charLen > 0)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsets.only(top: 4, left: 4, right: 4),
                child: Text(
                  '$charLen / $_maxLength',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: 11,
                    color: overLimit
                        ? const Color(0xFFE06D6D)
                        : AppTheme.sand.withValues(alpha: 0.75),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
