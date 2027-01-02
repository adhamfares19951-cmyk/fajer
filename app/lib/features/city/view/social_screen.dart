import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../bloc/city_cubit.dart';
import '../data/social.dart';
import 'block_player.dart';
import 'player_profile_dialog.dart';

/// Opens friends and private messages, and refreshes the city's unread badge afterwards.
Future<void> showSocialScreen(BuildContext context) async {
  final cubit = context.read<CityCubit>();
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          BlocProvider.value(value: cubit, child: const SocialScreen()),
    ),
  );
  await cubit.refreshOnReturn();
}

/// Friends and private messages (night 3, stage 3).
class SocialScreen extends StatefulWidget {
  const SocialScreen({super.key});

  @override
  State<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends State<SocialScreen> {
  final _search = TextEditingController();
  FriendsData _friends = const FriendsData();
  List<SocialPlayer> _results = const [];
  List<Conversation> _conversations = const [];
  bool _loading = true;
  bool _busy = false;
  ApiException? _error;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cubit = context.read<CityCubit>();
      final friends = await cubit.fetchFriends();
      final conversations = await cubit.fetchConversations();
      if (!mounted) return;
      setState(() {
        _friends = friends;
        _conversations = conversations;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiException.of(e);
        _loading = false;
      });
    }
  }

  Future<void> _run(Future<void> Function(CityCubit cubit) action) async {
    final s = AppStrings.of(context);
    setState(() => _busy = true);
    try {
      await action(context.read<CityCubit>());
      await _load();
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
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// One conversation; the list is read again on the way back, since reading clears its badge.
  Future<void> _openChat(SocialPlayer player) async {
    final cubit = context.read<CityCubit>();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BlocProvider.value(
          value: cubit,
          child: PrivateChatScreen(player: player),
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _doSearch() async {
    final query = _search.text.trim();
    if (query.length < 2) {
      setState(() => _results = const []);
      return;
    }
    final s = AppStrings.of(context);
    try {
      final found = await context.read<CityCubit>().searchPlayers(query);
      if (!mounted) return;
      setState(() => _results = found);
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

  String _seen(AppStrings s, String key) => switch (key) {
        'today' => s.socialSeenToday,
        'days_1_3' => s.socialSeenDays,
        'days_3_7' => s.socialSeenWeek,
        _ => s.socialSeenLong,
      };

  Widget _playerRow(SocialPlayer player, {List<Widget> actions = const []}) {
    final s = AppStrings.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        key: ValueKey('social_player_${player.id}'),
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  player.name,
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  [
                    s.compactAmount(player.power),
                    if (player.allianceTag != null) '[${player.allianceTag}]',
                    _seen(s, player.lastSeen),
                  ].join(' · '),
                  style: const TextStyle(color: AppTheme.sand, fontSize: 11),
                ),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Kit2Screen(
      title: s.socialTitle,
      tabs: Kit2Tabs<int>(
        current: _tab,
        onChanged: (t) => setState(() => _tab = t),
        items: [
          (value: 0, label: s.socialFriends, count: _friends.incoming.length),
          (
            value: 1,
            label: s.socialMessages,
            count: _conversations.fold(0, (sum, c) => sum + c.unread),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.gold))
          : _error != null
              ? Kit2LoadError(
                  message: s.error(_error!.code, network: _error!.isNetwork),
                  onRetry: _load,
                )
              : _tab == 0
                  ? _friendsBody(s)
                  : _messagesBody(s),
    );
  }

  Widget _friendsBody(AppStrings s) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('social_search_field'),
                controller: _search,
                style: const TextStyle(color: AppTheme.ivory, fontSize: 13),
                decoration: InputDecoration(
                  hintText: s.socialSearchHint,
                  hintStyle: const TextStyle(color: AppTheme.sand, fontSize: 12),
                  isDense: true,
                ),
                onSubmitted: (_) => _doSearch(),
              ),
            ),
            IconButton(
              key: const ValueKey('social_search_button'),
              icon: const Icon(Icons.search, color: Kit2Colors.title),
              onPressed: _doSearch,
            ),
          ],
        ),
        if (_results.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(s.socialSearchResults,
              style: const TextStyle(color: Kit2Colors.title, fontSize: 12)),
          for (final player in _results)
            _playerRow(player, actions: [
              TextButton(
                key: ValueKey('social_add_${player.id}'),
                onPressed: _busy || player.isFriend
                    ? null
                    : () => _run((c) => c.requestFriend(player.id)),
                child: Text(s.socialAdd),
              ),
            ]),
        ],
        if (_friends.incoming.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(s.socialRequests,
              style: const TextStyle(color: Kit2Colors.title, fontSize: 12)),
          for (final player in _friends.incoming)
            _playerRow(player, actions: [
              TextButton(
                key: ValueKey('social_accept_${player.id}'),
                onPressed: _busy
                    ? null
                    : () => _run((c) => c.acceptFriend(player.id)),
                child: Text(s.socialAccept),
              ),
              TextButton(
                key: ValueKey('social_decline_${player.id}'),
                onPressed: _busy
                    ? null
                    : () => _run((c) => c.declineFriend(player.id)),
                child: Text(s.socialDecline),
              ),
            ]),
        ],
        const SizedBox(height: 10),
        Text(s.socialMyFriends,
            style: const TextStyle(color: Kit2Colors.title, fontSize: 12)),
        if (_friends.accepted.isEmpty)
          Padding(
            key: const ValueKey('social_no_friends'),
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              s.socialNoFriends,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.sand, fontSize: 12),
            ),
          )
        else
          for (final player in _friends.accepted)
            _playerRow(player, actions: [
              TextButton(
                key: ValueKey('social_message_${player.id}'),
                onPressed: _busy ? null : () => _openChat(player),
                child: Text(s.socialMessage),
              ),
              TextButton(
                key: ValueKey('social_remove_${player.id}'),
                onPressed: _busy
                    ? null
                    : () => _run((c) => c.removeFriend(player.id)),
                child: Text(s.socialRemove),
              ),
            ]),
      ],
    );
  }

  Widget _messagesBody(AppStrings s) {
    if (_conversations.isEmpty) {
      return Center(
        key: const ValueKey('social_no_messages'),
        child: Text(
          s.socialNoMessages,
          style: const TextStyle(color: AppTheme.sand, fontSize: 13),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
      itemCount: _conversations.length,
      separatorBuilder: (_, __) => const Divider(color: Color(0x226B7C93)),
      itemBuilder: (context, i) {
        final c = _conversations[i];
        return ListTile(
          key: ValueKey('social_conversation_${c.player.id}'),
          contentPadding: EdgeInsets.zero,
          title: Text(
            c.player.name,
            style: const TextStyle(
              color: AppTheme.ivory,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
          subtitle: Text(
            c.lastMessage,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppTheme.sand, fontSize: 11),
          ),
          trailing: c.unread == 0
              ? null
              : Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE05246),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    '${c.unread}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
          onTap: () => _openChat(c.player),
        );
      },
    );
  }
}

/// One conversation with one player.
class PrivateChatScreen extends StatefulWidget {
  const PrivateChatScreen({super.key, required this.player});

  final SocialPlayer player;

  @override
  State<PrivateChatScreen> createState() => _PrivateChatScreenState();
}

class _PrivateChatScreenState extends State<PrivateChatScreen> {
  final _input = TextEditingController();
  ChatThread _thread = const ChatThread();
  bool _loading = true;
  bool _sending = false;
  ApiException? _error;
  int _clientSeq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cubit = context.read<CityCubit>();
      final thread = await cubit.fetchThread(widget.player.id);
      await cubit.markThreadRead(widget.player.id);
      if (!mounted) return;
      setState(() {
        _thread = thread;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiException.of(e);
        _loading = false;
      });
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    final s = AppStrings.of(context);
    setState(() => _sending = true);
    try {
      _clientSeq++;
      await context
          .read<CityCubit>()
          .sendMessage(widget.player.id, text, 'app-${DateTime.now().microsecondsSinceEpoch}-$_clientSeq');
      _input.clear();
      await _load();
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
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _block() async {
    final blocked = await blockPlayerFlow(
      context,
      cityId: widget.player.id,
      cityName: widget.player.name,
    );
    // Their conversation leaves the list, so there is nothing to stay for.
    if (blocked && mounted) Navigator.of(context).pop();
  }

  Future<void> _report() => reportPlayerFlow(
        context,
        cityId: widget.player.id,
        cityName: widget.player.name,
      );

  Widget _headerAction(
          IconData icon, String key, String label, VoidCallback onTap) =>
      IconButton(
        key: ValueKey(key),
        tooltip: label,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 44, height: 44),
        icon: Icon(icon, color: Kit2Colors.title, size: 22),
        onPressed: onTap,
      );

  Widget _bubble(ChatMessage message) => Align(
        alignment: message.mine
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: message.mine
                ? const Color(0xFF1B3A2C)
                : const Color(0xFF14223A),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            message.body,
            style: const TextStyle(color: AppTheme.ivory, fontSize: 13),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Kit2Screen(
      title: widget.player.name,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _headerAction(Icons.flag_outlined, 'private_chat_report',
              s.get('report_player'), _report),
          _headerAction(
              Icons.block, 'private_chat_block', s.blockPlayer, _block),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.gold))
          : _error != null
              ? Kit2LoadError(
                  message: s.error(_error!.code, network: _error!.isNetwork),
                  onRetry: _load,
                )
              : Column(
                  children: [
                    Expanded(
                      child: _thread.messages.isEmpty
                          ? Center(
                              key: const ValueKey('private_chat_empty'),
                              child: Text(
                                s.socialNoMessages,
                                style: const TextStyle(
                                    color: AppTheme.sand, fontSize: 12),
                              ),
                            )
                          // Built from the bottom up, so it opens on the newest message.
                          : ListView.builder(
                              key: const ValueKey('private_chat_list'),
                              reverse: true,
                              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                              itemCount: _thread.messages.length,
                              itemBuilder: (_, i) => _bubble(_thread
                                  .messages[_thread.messages.length - 1 - i]),
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const ValueKey('private_chat_input'),
                              controller: _input,
                              style: const TextStyle(
                                  color: AppTheme.ivory, fontSize: 13),
                              decoration: InputDecoration(
                                hintText: s.socialMessageHint,
                                hintStyle: const TextStyle(
                                    color: AppTheme.sand, fontSize: 12),
                                isDense: true,
                              ),
                            ),
                          ),
                          IconButton(
                            key: const ValueKey('private_chat_send'),
                            icon: const Icon(Icons.send, color: Kit2Colors.title),
                            onPressed: _sending ? null : _send,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }
}
