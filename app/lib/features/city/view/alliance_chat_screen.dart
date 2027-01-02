import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/art/game_art.dart';
import '../../../core/audio/game_audio.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../../rally/view/war_screen.dart';
import '../bloc/city_cubit.dart';
import '../data/alliance_chat_message.dart';
import 'battle_report_screen.dart';
import 'block_player.dart';
import 'player_profile_dialog.dart';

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
  final _centerKey = UniqueKey();

  List<AllianceChatMessage> _messages = [];
  List<AllianceChatMessage> _incomingMessages = [];
  List<AllianceChatMessage> _pending = [];
  final Map<String, AllianceChatMessage> _deferredPendingUpdates = {};
  bool _loading = true;
  bool _loadingOlder = false;
  ApiException? _loadError;
  bool _hasMoreOlder = false;
  int _lastScannedId = 0;
  int? _oldestScannedId;
  int _pollIntervalSeconds = 5;
  int _maxLength = 300;

  Timer? _pollTimer;
  Timer? _bannerTimer;
  String? _bannerText;
  bool _bannerIsError = false;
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
    _bannerTimer?.cancel();
    _bannerTimer = null;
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
    if (!_isNearBottom() || !mounted) return;
    if (_hasUnreadNew || _deferredPendingUpdates.isNotEmpty) {
      setState(() {
        _hasUnreadNew = false;
        _applyDeferredPendingUpdates();
      });
    }
  }

  /// Applies any pending send/fail/poll replacements that were deferred while
  /// the user was scrolled up reading older messages. Must be called inside setState.
  void _applyDeferredPendingUpdates() {
    if (_deferredPendingUpdates.isEmpty) return;
    final sentToMerge = <AllianceChatMessage>[];
    for (final entry in _deferredPendingUpdates.entries) {
      final cid = entry.key;
      final updated = entry.value;
      if (updated.status == AllianceChatDeliveryStatus.sent) {
        _pending = _pending.where((p) => p.clientMessageId != cid).toList();
        sentToMerge.add(updated);
      } else {
        _pending = _pending
            .map((p) => p.clientMessageId == cid ? updated : p)
            .toList();
      }
    }
    _deferredPendingUpdates.clear();
    if (sentToMerge.isEmpty) return;
    // Keep id order: newer ally messages may still sit in the incoming sliver below.
    if (_incomingMessages.isNotEmpty) {
      _incomingMessages = _mergeMessages(_incomingMessages, sentToMerge);
    } else {
      _messages = _mergeMessages(_messages, sentToMerge);
    }
  }

  /// Marks [pending] as failed, or defers it while the user is reading older messages.
  /// Returns `false` when polling already proved the message was saved on the server.
  bool _markFailed(AllianceChatMessage pending, AllianceChatMessage failed) {
    final cid = pending.clientMessageId;
    final alreadySaved = !_pending.any((p) => p.clientMessageId == cid) ||
        _deferredPendingUpdates[cid]?.status == AllianceChatDeliveryStatus.sent;
    if (alreadySaved) return false;
    if (_isNearBottom()) {
      setState(() {
        _pending = _pending
            .map((p) => p.clientMessageId == cid ? failed : p)
            .toList();
      });
    } else {
      // Defer the height-changing "Failed to send" row until the user returns to bottom.
      _deferredPendingUpdates[cid] = failed;
    }
    return true;
  }

  bool _isNearBottom() {
    if (!_scrollCtrl.hasClients) return true;
    final pos = _scrollCtrl.position;
    return (pos.pixels - pos.minScrollExtent) <= 80;
  }

  void _showBanner(String text, {bool isError = false}) {
    if (!mounted) return;
    _bannerTimer?.cancel();
    setState(() {
      _bannerText = text;
      _bannerIsError = isError;
    });
    _bannerTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) {
        setState(() => _bannerText = null);
      }
    });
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
      _incomingMessages = [];
      _pending = [];
      _deferredPendingUpdates.clear();
      _loading = false;
      _loadError = null;
      _hasUnreadNew = false;
      _bannerText = null;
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
      _applyDeferredPendingUpdates();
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

      final loadedClientIds = collected
          .where((m) => m.isMine)
          .map((m) => m.clientMessageId)
          .toSet();
      setState(() {
        _messages = collected;
        _incomingMessages = [];
        _pending = _pending
            .where((p) => !loadedClientIds.contains(p.clientMessageId))
            .toList();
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

      // With a reversed CustomScrollView, older messages append at the far end of the scroll axis,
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
      var guard = 0;
      var keepGoing = true;
      var addedNewVisible = false;
      final existingIds = {
        ..._messages.map((m) => m.id),
        ..._incomingMessages.map((m) => m.id),
        ..._deferredPendingUpdates.values
            .where((m) => m.status == AllianceChatDeliveryStatus.sent)
            .map((m) => m.id),
      };

      while (keepGoing && guard < 5 && mounted && !_exitedOnKick && _canPoll) {
        guard++;
        final page = await cubit.fetchAllianceChat(afterId: _lastScannedId);
        if (!mounted || _exitedOnKick) return;

        final prevCursor = _lastScannedId;
        final nextCursor = math.max(_lastScannedId, page.lastScannedId);
        _lastScannedId = nextCursor;

        // Re-check scroll position AFTER the await, right before setState.
        final nearBottomNow = _isNearBottom();

        if (page.messages.isNotEmpty) {
          final pendingClientIds =
              _pending.map((p) => p.clientMessageId).toSet();
          final freshNonPending = page.messages
              .where((m) =>
                  !existingIds.contains(m.id) &&
                  !pendingClientIds.contains(m.clientMessageId))
              .toList();
          if (freshNonPending.isNotEmpty) {
            addedNewVisible = true;
          }
          for (final m in page.messages) {
            existingIds.add(m.id);
          }

          setState(() {
            if (nearBottomNow) {
              _applyDeferredPendingUpdates();
              final sentClientIds =
                  page.messages.map((m) => m.clientMessageId).toSet();
              _pending = _pending
                  .where((p) => !sentClientIds.contains(p.clientMessageId))
                  .toList();
              _messages = _mergeMessages(
                _mergeMessages(_messages, _incomingMessages),
                page.messages,
              );
              _incomingMessages = [];
              _hasUnreadNew = false;
            } else {
              // User is scrolled up: NEVER mutate _pending or _messages in the center sliver.
              final anchoredIds = _messages.map((m) => m.id).toSet();
              final onlyIncoming = <AllianceChatMessage>[];
              for (final m in page.messages) {
                if (pendingClientIds.contains(m.clientMessageId)) {
                  _deferredPendingUpdates[m.clientMessageId] = m;
                } else if (!anchoredIds.contains(m.id)) {
                  onlyIncoming.add(m);
                }
              }
              if (onlyIncoming.isNotEmpty) {
                _incomingMessages =
                    _mergeMessages(_incomingMessages, onlyIncoming);
              }
            }
          });
        }

        // Continue immediately if a full page was scanned (even if all rows were blocked).
        keepGoing = page.hasMore && nextCursor > prevCursor;
      }

      if (mounted && !_exitedOnKick) {
        if (_isNearBottom()) {
          if (addedNewVisible ||
              _incomingMessages.isNotEmpty ||
              _deferredPendingUpdates.isNotEmpty ||
              _hasUnreadNew) {
            _flushIncomingAndScrollToBottom();
          }
        } else if (addedNewVisible) {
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

  void _flushIncomingAndScrollToBottom() {
    if (!mounted) return;
    if (_incomingMessages.isNotEmpty ||
        _deferredPendingUpdates.isNotEmpty ||
        _hasUnreadNew) {
      setState(() {
        _applyDeferredPendingUpdates();
        if (_incomingMessages.isNotEmpty) {
          _messages = _mergeMessages(_messages, _incomingMessages);
          _incomingMessages = [];
        }
        _hasUnreadNew = false;
      });
    }
    _scrollToBottom();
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
      _scrollCtrl.jumpTo(_scrollCtrl.position.minScrollExtent);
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
      senderRank: city?.alliance?.rank ?? 1,
      body: body,
      isMine: true,
      createdAt: DateTime.now(),
      status: AllianceChatDeliveryStatus.sending,
    );

    setState(() {
      _applyDeferredPendingUpdates();
      if (_incomingMessages.isNotEmpty) {
        _messages = _mergeMessages(_messages, _incomingMessages);
        _incomingMessages = [];
        _hasUnreadNew = false;
      }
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
      if (_isNearBottom()) {
        setState(() {
          _applyDeferredPendingUpdates();
          _pending = _pending
              .where((p) => p.clientMessageId != pending.clientMessageId)
              .toList();
          if (_incomingMessages.isNotEmpty) {
            _messages = _mergeMessages(_messages, _incomingMessages);
            _incomingMessages = [];
            _hasUnreadNew = false;
          }
          _messages = _mergeMessages(_messages, [saved]);
        });
        _scrollToBottom();
      } else {
        // User scrolled up while send was in-flight: defer swap so center sliver moves 0px.
        _deferredPendingUpdates[saved.clientMessageId] = saved;
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'not_in_alliance') {
        _handleNotInAlliance();
        return;
      }
      final marked = _markFailed(
        pending,
        pending.copyWith(
          status: AllianceChatDeliveryStatus.failed,
          errorCode: e.code,
          isNetworkError: e.isNetwork,
        ),
      );
      if (!marked) return;
      GameAudio.instance.playSfx(GameSfx.error);
      if (_isNearBottom()) _showErrorSnack(e);
    } catch (_) {
      if (!mounted) return;
      final marked = _markFailed(
        pending,
        pending.copyWith(
          status: AllianceChatDeliveryStatus.failed,
          isNetworkError: true,
        ),
      );
      if (marked) GameAudio.instance.playSfx(GameSfx.error);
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
    _showBanner(s.error(e.code, network: e.isNetwork), isError: true);
  }

  /// Opens the report a shared message carries (night 3, stage 2).
  Future<void> _openSharedReport(AllianceChatMessage msg) async {
    final s = AppStrings.of(context);
    final cubit = context.read<CityCubit>();
    try {
      final mail = await cubit.fetchSharedBattleReport(msg.id);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => BattleReportScreen(
          mail: mail,
          now: DateTime.now().toUtc(),
          onDelete: () async {},
        ),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(e is ApiException
              ? s.error(e.code, network: e.isNetwork)
              : s.error(null, network: true)),
          backgroundColor: const Color(0xFFB33A2E),
        ));
    }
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
                leading: const Icon(Icons.person_outline, color: AppTheme.gold),
                title: Text(
                  s.get('player_profile'),
                  style: const TextStyle(color: AppTheme.ivory),
                ),
                onTap: () => Navigator.of(ctx).pop('profile'),
              ),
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
    if (choice == 'profile') {
      await _openProfile(msg);
    } else if (choice == 'report') {
      await _reportMessage(msg);
    } else if (choice == 'block') {
      final blocked = await blockPlayerFlow(
        context,
        cityId: msg.senderCityId,
        cityName: msg.senderName,
        notify: _showBanner,
      );
      if (blocked) _hideSender(msg.senderCityId);
    }
  }

  Future<void> _openProfile(AllianceChatMessage msg) async {
    final blocked = await showPlayerProfile(
      context,
      cityId: msg.senderCityId,
      cityName: msg.senderName,
      notify: _showBanner,
    );
    if (blocked) _hideSender(msg.senderCityId);
  }

  void _hideSender(int cityId) {
    if (!mounted || _exitedOnKick) return;
    setState(() {
      _messages = _messages.where((m) => m.senderCityId != cityId).toList();
      _incomingMessages =
          _incomingMessages.where((m) => m.senderCityId != cityId).toList();
    });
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
      _showBanner(s.get('alliance_chat_reported'));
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
    final anchoredItems = [..._messages, ..._pending];
    final hasAnyItem = anchoredItems.isNotEmpty || _incomingMessages.isNotEmpty;

    return Kit2Screen(
      title: '${s.get('alliance_chat_title')} · [${widget.allianceTag}]',
      trailing: Kit2RoundButton(
        label: s.retry,
        size: 38,
        onTap: _loading ? null : _loadInitial,
        child: const Icon(Icons.refresh, size: 18, color: Kit2Colors.title),
      ),
      body: Column(
        children: [
          if (_bannerText != null) _buildNoticeBanner(),
          Expanded(
            child: Stack(
              children: [
                _buildBody(context, s, anchoredItems, hasAnyItem),
                if (_hasUnreadNew)
                  Positioned(
                    bottom: 10,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: ElevatedButton.icon(
                        key: const ValueKey('alliance_chat_new_messages_btn'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Kit2Colors.line,
                          foregroundColor: const Color(0xFF0E1621),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                        ),
                        onPressed: _flushIncomingAndScrollToBottom,
                        icon: const Icon(Icons.arrow_downward, size: 16),
                        label: Text(
                          s.get('alliance_chat_new_messages'),
                          style: const TextStyle(fontWeight: FontWeight.w800),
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

  Widget _buildNoticeBanner() {
    return Container(
      key: const ValueKey('alliance_chat_notice_banner'),
      width: double.infinity,
      color: _bannerIsError ? const Color(0xFFB33A2E) : AppTheme.panel,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Icon(
            _bannerIsError ? Icons.error_outline : Icons.check_circle_outline,
            color: AppTheme.ivory,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _bannerText!,
              style: const TextStyle(
                color: AppTheme.ivory,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          InkWell(
            onTap: () {
              _bannerTimer?.cancel();
              setState(() => _bannerText = null);
            },
            child: const Icon(Icons.close, color: AppTheme.ivory, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AppStrings s,
    List<AllianceChatMessage> anchoredItems,
    bool hasAnyItem,
  ) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.gold),
      );
    }

    if (_loadError != null && !hasAnyItem) {
      return Kit2LoadError(
        message: s.get('alliance_chat_load_error'),
        onRetry: _loadInitial,
      );
    }

    if (!hasAnyItem) {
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

    return CustomScrollView(
      controller: _scrollCtrl,
      reverse: true,
      center: _centerKey,
      slivers: [
        if (_incomingMessages.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _buildMessageBubble(
                  context,
                  s,
                  _incomingMessages[index],
                ),
                childCount: _incomingMessages.length,
              ),
            ),
          ),
        SliverPadding(
          key: _centerKey,
          padding: const EdgeInsets.only(left: 12, right: 12, top: 10, bottom: 10),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final msg = anchoredItems[anchoredItems.length - 1 - index];
                return _buildMessageBubble(context, s, msg);
              },
              childCount: anchoredItems.length,
            ),
          ),
        ),
        if (_hasMoreOlder)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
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
            ),
          ),
      ],
    );
  }

  Widget _buildMessageBubble(
    BuildContext context,
    AppStrings s,
    AllianceChatMessage msg,
  ) {
    final isMine = msg.isMine;
    final bgColor = isMine
        ? const Color(0xEB1B4D31)
        : const Color(0xEB16263D);
    final borderColor = msg.status == AllianceChatDeliveryStatus.failed
        ? const Color(0xFFE06D6D)
        : (isMine
            ? const Color(0xAA4EBE6B)
            : const Color(0x665B8BC4));

    final timeLabel = msg.createdAt != null
        ? '${msg.createdAt!.toLocal().hour.toString().padLeft(2, '0')}:${msg.createdAt!.toLocal().minute.toString().padLeft(2, '0')}'
        : '';

    final avatar = GestureDetector(
      onTap: isMine ? null : () => _openProfile(msg),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: const Color(0xFF132238),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isMine ? Kit2Colors.line : const Color(0x995B8BC4),
            width: 1.4,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6.5),
          child: GameAssetImage(
            assetPath: GameArt.playerAvatar(msg.senderCityId, isMe: isMine),
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            decodeWidth: 72,
            fallback: const Icon(Icons.person,
                size: 18, color: Kit2Colors.title),
          ),
        ),
      ),
    );

    final bubble = ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.74,
      ),
      child: GestureDetector(
        onLongPress: isMine ? null : () => _openMessageActions(msg),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor, width: 1.1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GameAssetImage(
                    assetPath: GameArt.rank('r${msg.senderRank.clamp(1, 5)}'),
                    width: 16,
                    height: 16,
                    decodeWidth: 32,
                    fallback: const SizedBox.shrink(),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: GestureDetector(
                      key: isMine ? null : ValueKey('chat_sender_${msg.id}'),
                      onTap: isMine ? null : () => _openProfile(msg),
                      child: Text(
                        '${msg.senderName} · R${msg.senderRank}',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isMine ? Kit2Colors.title : const Color(0xFFE5C46D),
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                  if (timeLabel.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Text(
                      timeLabel,
                      style: TextStyle(
                        color: AppTheme.sand.withValues(alpha: 0.75),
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
                        color: AppTheme.sand.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(
                msg.isRallyNotice
                    ? s.rallyChatNoticeText(msg.meta!)
                    : msg.body,
                style: const TextStyle(color: AppTheme.ivory, fontSize: 13.5),
              ),
              if (msg.isBattleShare) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    key: ValueKey('chat_battle_report_${msg.id}'),
                    onPressed: () => _openSharedReport(msg),
                    icon: const Icon(Icons.flag_outlined,
                        size: 15, color: Kit2Colors.title),
                    label: Text(
                      s.mailOpenReport,
                      style: const TextStyle(
                        color: Kit2Colors.title,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      minimumSize: const Size(0, 28),
                    ),
                  ),
                ),
              ],
              if (msg.isRallyNotice) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    key: ValueKey('chat_rally_open_${msg.id}'),
                    onPressed: () => showWarScreen(
                      context,
                      rallyId: (msg.meta?['rally_id'] as num?)?.toInt(),
                    ),
                    icon: const Icon(Icons.campaign,
                        size: 15, color: Kit2Colors.title),
                    label: Text(
                      s.rallyChatOpenWar,
                      style: const TextStyle(
                        color: Kit2Colors.title,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      minimumSize: const Size(0, 28),
                    ),
                  ),
                ),
              ],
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
                            color: Kit2Colors.title,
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
                            color: Kit2Colors.title,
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
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment:
            isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: isMine
            ? [bubble, const SizedBox(width: 8), avatar]
            : [avatar, const SizedBox(width: 8), bubble],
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
      decoration: const BoxDecoration(
        color: Color(0xF50B1524),
        border: Border(top: BorderSide(color: Color(0x88D9A441))),
      ),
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
                    fillColor: const Color(0xFF0A111D),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide(
                        color: overLimit
                            ? const Color(0xFFE06D6D)
                            : const Color(0x66D9A441),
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
                      ? Kit2Colors.title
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
                  AppStrings.ltr('$charLen / $_maxLength'),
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
