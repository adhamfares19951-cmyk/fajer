import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/api/api_exception.dart';
import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../../reinforcement/data/reinforcement_repository.dart';
import '../../reinforcement/view/alliance_profile_dialog.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import 'player_profile_dialog.dart';

Future<void> showRankingsScreen(
  BuildContext context, {
  ReinforcementRepository? reinforcementRepository,
}) {
  final cubit = context.read<CityCubit>();
  return Navigator.of(context).push(
    gamePageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: RankingsScreen(reinforcementRepository: reinforcementRepository),
      ),
    ),
  );
}

/// Read-only kingdom rankings (Screen 24): Emirs and Alliances only.
class RankingsScreen extends StatefulWidget {
  const RankingsScreen({super.key, this.reinforcementRepository});

  final ReinforcementRepository? reinforcementRepository;

  @override
  State<RankingsScreen> createState() => _RankingsScreenState();
}

class _RankingsScreenState extends State<RankingsScreen> {
  int _tabIndex = 0; // 0 = Emirs (cities), 1 = Alliances
  RankingBoard? _cities;
  RankingBoard? _alliances;
  ApiException? _errorCities;
  ApiException? _errorAlliances;
  bool _loadingCities = true;
  bool _loadingAlliances = true;

  @override
  void initState() {
    super.initState();
    _loadBoth();
  }

  Future<void> _loadBoth() async {
    setState(() {
      _loadingCities = true;
      _loadingAlliances = true;
      _errorCities = null;
      _errorAlliances = null;
    });
    final cubit = context.read<CityCubit>();
    RankingBoard? cities;
    RankingBoard? alliances;
    ApiException? errC;
    ApiException? errA;

    await Future.wait([
      () async {
        try {
          cities = await cubit.fetchRankings(type: 'cities');
        } catch (e) {
          errC = ApiException.of(e);
        }
      }(),
      () async {
        try {
          alliances = await cubit.fetchRankings(type: 'alliances');
        } catch (e) {
          errA = ApiException.of(e);
        }
      }(),
    ]);

    if (!mounted) return;
    setState(() {
      _cities = cities;
      _alliances = alliances;
      _errorCities = errC;
      _errorAlliances = errA;
      _loadingCities = false;
      _loadingAlliances = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isAlliance = _tabIndex == 1;

    return Kit2Screen(
      title: s.rankingsTitle,
      tabs: Kit2Tabs<int>(
        current: _tabIndex,
        items: [
          (value: 0, label: s.rankingsCities, count: 0),
          (value: 1, label: s.rankingsAlliances, count: 0),
        ],
        onChanged: (v) => setState(() => _tabIndex = v),
      ),
      body: _BoardTab(
        board: isAlliance ? _alliances : _cities,
        loading: isAlliance ? _loadingAlliances : _loadingCities,
        error: isAlliance ? _errorAlliances : _errorCities,
        isAlliance: isAlliance,
        onRetry: _loadBoth,
        onTapEntry: (entry) => isAlliance
            ? showAllianceProfileDialog(
                context,
                allianceId: entry.id,
                allianceName: entry.name,
                repository: widget.reinforcementRepository,
              )
            : showPlayerProfile(
                context,
                cityId: entry.id,
                cityName: entry.name,
              ),
      ),
    );
  }
}

class _BoardTab extends StatelessWidget {
  const _BoardTab({
    required this.board,
    required this.loading,
    required this.isAlliance,
    required this.onRetry,
    required this.onTapEntry,
    this.error,
  });

  final RankingBoard? board;
  final bool loading;
  final ApiException? error;
  final bool isAlliance;
  final VoidCallback onRetry;
  final void Function(RankingEntry entry) onTapEntry;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (loading) {
      return const Center(
          child: CircularProgressIndicator(color: Kit2Colors.title));
    }

    if (error != null && board == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Kit2Card(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  s.error(error!.code, network: error!.isNetwork),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.ivory, fontSize: 14),
                ),
                const SizedBox(height: 12),
                GameButton(
                  label: s.retry,
                  icon: Icons.refresh,
                  onTap: onRetry,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final data = board;
    if (data == null || data.entries.isEmpty) {
      return Kit2Empty(s.rankingsEmpty);
    }

    final podium = data.entries.take(3).toList();
    final rest = data.entries.skip(3).toList();

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 12),
            children: [
              _TopThreePodium(
                entries: podium,
                isAlliance: isAlliance,
                onTapEntry: onTapEntry,
              ),
              if (rest.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Column(
                    children: [
                      for (final entry in rest)
                        _RankingRow(
                          entry: entry,
                          isAlliance: isAlliance,
                          onTap: () => onTapEntry(entry),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (data.myEntry != null)
          _PinnedMyRankBar(
            entry: data.myEntry!,
            inList: data.myEntryInList,
            isAlliance: isAlliance,
            onTap: () => onTapEntry(data.myEntry!),
          )
        else if (isAlliance)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: Color(0xF2080E18),
              border: Border(top: BorderSide(color: Color(0x88D9A441))),
            ),
            child: Text(
              s.rankingsNotInAlliance,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.sand, fontSize: 12.5),
            ),
          ),
      ],
    );
  }
}

class _TopThreePodium extends StatelessWidget {
  const _TopThreePodium({
    required this.entries,
    required this.isAlliance,
    required this.onTapEntry,
  });

  final List<RankingEntry> entries;
  final bool isAlliance;
  final void Function(RankingEntry entry) onTapEntry;

  @override
  Widget build(BuildContext context) {
    final ordered = entries.length == 3
        ? [entries[1], entries[0], entries[2]] // #2 | #1 (center) | #3
        : entries;

    return Stack(
      children: [
        Positioned.fill(
          child: GameAssetImage(
            assetPath: GameArt.buildingInterior('palace')!,
            fit: BoxFit.cover,
            decodeWidth: MediaQuery.sizeOf(context).width,
            fallback: const ColoredBox(color: Color(0xFF152338)),
          ),
        ),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x880B1526),
                  Color(0xD90B1526),
                  Color(0xFF0A1220),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final (i, entry) in ordered.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _PodiumCard(
                    entry: entry,
                    isAlliance: isAlliance,
                    isFirst: entry.rank == 1,
                    onTap: () => onTapEntry(entry),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _PodiumCard extends StatelessWidget {
  const _PodiumCard({
    required this.entry,
    required this.isAlliance,
    required this.isFirst,
    required this.onTap,
  });

  final RankingEntry entry;
  final bool isAlliance;
  final bool isFirst;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.decimalPattern('en');
    final displayName = isAlliance && entry.tag != null
        ? '[${entry.tag}] ${entry.name}'
        : entry.name;
    final medalKey = 'medal_${entry.rank.clamp(1, 3)}';
    final borderColor = switch (entry.rank) {
      1 => const Color(0xFFFFD75E), // 1st: Gold
      2 => const Color(0xFFB57CFF), // 2nd: Purple
      _ => const Color(0xFF56B4FF), // 3rd: Blue
    };
    final glowColor = switch (entry.rank) {
      1 => const Color(0x66FFD75E),
      2 => const Color(0x55B57CFF),
      _ => const Color(0x5556B4FF),
    };
    final avatarSize = isFirst ? 76.0 : 62.0;

    return Semantics(
      button: true,
      label: '#${entry.rank} $displayName',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.only(top: isFirst ? 0 : 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.topCenter,
                children: [
                  Container(
                    key: ValueKey('podium_rank_${entry.rank}'),
                    width: avatarSize,
                    height: avatarSize + 6,
                    margin: const EdgeInsets.only(top: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF15253A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: borderColor, width: 2.2),
                      boxShadow: [
                        BoxShadow(
                          color: glowColor,
                          blurRadius: isFirst ? 12 : 8,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: GameAssetImage(
                        assetPath: isAlliance
                            ? GameArt.menu('alliance')
                            : GameArt.playerAvatar(
                                entry.id,
                                isMe: entry.isMine,
                              ),
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                        decodeWidth: 160,
                        fallback: Icon(
                          isAlliance ? Icons.shield : Icons.person,
                          color: Kit2Colors.title,
                        ),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    top: -2,
                    end: -8,
                    child: GameAssetImage(
                      assetPath: GameArt.rank(medalKey),
                      width: 28,
                      height: 28,
                      decodeWidth: 56,
                      fallback: Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: borderColor,
                        ),
                        child: Text(
                          '${entry.rank}',
                          style: const TextStyle(
                            color: Color(0xFF1A1206),
                            fontWeight: FontWeight.w900,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TwoLineName(
                displayName,
                fontSize: isFirst ? 13 : 12,
                color: isFirst ? Kit2Colors.title : AppTheme.ivory,
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  fmt.format(entry.power),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    color: borderColor,
                    fontWeight: FontWeight.w900,
                    fontSize: isFirst ? 13 : 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PinnedMyRankBar extends StatelessWidget {
  const _PinnedMyRankBar({
    required this.entry,
    required this.inList,
    required this.isAlliance,
    required this.onTap,
  });

  final RankingEntry entry;
  final bool inList;
  final bool isAlliance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final fmt = NumberFormat.decimalPattern('en');
    final displayName = isAlliance && entry.tag != null
        ? (inList
            ? '[${entry.tag}] ${entry.name} (${s.youLabel})'
            : '[${entry.tag}] ${entry.name}')
        : (inList ? '${entry.name} (${s.youLabel})' : entry.name);
    final powerText = inList
        ? '${s.power}: ${fmt.format(entry.power)}'
        : fmt.format(entry.power);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF1A4B30), Color(0xFF123622)],
          ),
          border: Border(
            top: BorderSide(color: Color(0xCC4EBE6B), width: 1.5),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                s.rankingsYourRank,
                style: const TextStyle(
                  color: Color(0xFFB7F5C2),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  SizedBox(
                    width: 40,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        AppStrings.ltr('#${entry.rank}'),
                        style: const TextStyle(
                          color: Kit2Colors.title,
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(7),
                    child: SizedBox(
                      width: 34,
                      height: 34,
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          color: Color(0xFF132238),
                        ),
                        child: GameAssetImage(
                          assetPath: isAlliance
                              ? GameArt.menu('alliance')
                              : GameArt.playerAvatar(entry.id, isMe: true),
                          fit: BoxFit.cover,
                          alignment: Alignment.topCenter,
                          decodeWidth: 68,
                          fallback: const Icon(Icons.person,
                              size: 18, color: Kit2Colors.title),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        displayName,
                        maxLines: 1,
                        style: const TextStyle(
                          color: AppTheme.ivory,
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      powerText,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        color: Kit2Colors.title,
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RankingRow extends StatelessWidget {
  const _RankingRow({
    required this.entry,
    required this.isAlliance,
    this.onTap,
  });

  final RankingEntry entry;
  final bool isAlliance;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final fmt = NumberFormat.decimalPattern('en');
    final displayName = isAlliance && entry.tag != null
        ? '[${entry.tag}] ${entry.name}'
        : entry.name;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Kit2Card(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 36,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  AppStrings.ltr('#${entry.rank}'),
                  style: TextStyle(
                    color: entry.isMine ? Kit2Colors.title : AppTheme.sand,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: SizedBox(
                width: 36,
                height: 36,
                child: DecoratedBox(
                  decoration: const BoxDecoration(color: Color(0xFF132238)),
                  child: GameAssetImage(
                    assetPath: isAlliance
                        ? GameArt.menu('alliance')
                        : GameArt.playerAvatar(entry.id, isMe: entry.isMine),
                    fit: BoxFit.cover,
                    alignment: Alignment.topCenter,
                    decodeWidth: 72,
                    fallback: Icon(
                      isAlliance ? Icons.shield : Icons.person,
                      size: 18,
                      color: Kit2Colors.title,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: entry.isMine ? Kit2Colors.title : AppTheme.ivory,
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                  if (isAlliance && entry.membersCount != null)
                    Text(
                      '${AppStrings.ltr('${entry.membersCount}')} ${s.rankingsMembers}',
                      style:
                          const TextStyle(color: AppTheme.sand, fontSize: 11.5),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.shield, size: 15, color: Kit2Colors.info),
            const SizedBox(width: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                fmt.format(entry.power),
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  color: Kit2Colors.title,
                  fontWeight: FontWeight.w900,
                  fontSize: 13.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
