import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';

Future<void> showRankingsScreen(BuildContext context) {
  final cubit = context.read<CityCubit>();
  return Navigator.of(context).push(
    gamePageRoute<void>(
      builder: (_) =>
          BlocProvider.value(value: cubit, child: const RankingsScreen()),
    ),
  );
}

/// Read-only kingdom rankings (أقوى المدن وأقوى الأحلاف) — Batch 19.
class RankingsScreen extends StatefulWidget {
  const RankingsScreen({super.key});

  @override
  State<RankingsScreen> createState() => _RankingsScreenState();
}

class _RankingsScreenState extends State<RankingsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  RankingBoard? _cities;
  RankingBoard? _alliances;
  bool _loadingCities = true;
  bool _loadingAlliances = true;

  @override
  void initState() {
    super.initState();
    _loadBoth();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _loadBoth() async {
    final cubit = context.read<CityCubit>();
    final citiesFuture = cubit.fetchRankings(type: 'cities');
    final alliancesFuture = cubit.fetchRankings(type: 'alliances');
    final results = await Future.wait([citiesFuture, alliancesFuture]);
    if (!mounted) return;
    setState(() {
      _cities = results[0];
      _alliances = results[1];
      _loadingCities = false;
      _loadingAlliances = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return GameScreenScaffold(
      bgKey: 'emir',
      scrimOpacity: 0.5,
      useSafeArea: false,
      appBar: AppBar(
        backgroundColor: AppTheme.panel,
        foregroundColor: AppTheme.ivory,
        titleSpacing: 0,
        centerTitle: true,
        title: GameTitleRibbon(title: s.rankingsTitle),
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: AppTheme.gold,
          labelColor: AppTheme.gold,
          unselectedLabelColor: AppTheme.sand,
          tabs: [
            Tab(text: s.rankingsCities),
            Tab(text: s.rankingsAlliances),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _BoardTab(
            board: _cities,
            loading: _loadingCities,
            isAlliance: false,
          ),
          _BoardTab(
            board: _alliances,
            loading: _loadingAlliances,
            isAlliance: true,
          ),
        ],
      ),
    );
  }
}

class _BoardTab extends StatelessWidget {
  const _BoardTab({
    required this.board,
    required this.loading,
    required this.isAlliance,
  });

  final RankingBoard? board;
  final bool loading;
  final bool isAlliance;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (loading) {
      return const Center(
          child: CircularProgressIndicator(color: AppTheme.gold));
    }

    final data = board;
    if (data == null || data.entries.isEmpty) {
      return Center(
        child: GamePanel.card(
          margin: const EdgeInsets.all(20),
          child: Text(
            s.rankingsEmpty,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.sand, fontSize: 15),
          ),
        ),
      );
    }

    final showBottomMyEntry = data.myEntry != null && !data.myEntryInList;

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 16),
            itemCount: data.entries.length,
            itemBuilder: (_, index) => _RankingRow(
              entry: data.entries[index],
              isAlliance: isAlliance,
            ),
          ),
        ),
        if (showBottomMyEntry)
          Container(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 14, 14),
            decoration: const BoxDecoration(
              color: Color(0xEE101C28),
              border: Border(top: BorderSide(color: AppTheme.gold, width: 1.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.rankingsYourRank,
                  style: const TextStyle(
                    color: AppTheme.gold,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                _RankingRow(entry: data.myEntry!, isAlliance: isAlliance),
              ],
            ),
          )
        else if (isAlliance && data.myEntry == null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: const Color(0xCC101C28),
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

class _RankingRow extends StatelessWidget {
  const _RankingRow({
    required this.entry,
    required this.isAlliance,
  });

  final RankingEntry entry;
  final bool isAlliance;

  Color _rankColor(int rank) => switch (rank) {
        1 => const Color(0xFFFFD75E),
        2 => const Color(0xFFD5DCE4),
        3 => const Color(0xFFD79A63),
        _ => AppTheme.sand,
      };

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final fmt = NumberFormat.decimalPattern('en');
    final highlight = entry.isMine;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: highlight ? const Color(0xCC21364A) : const Color(0xAA13202D),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: highlight ? AppTheme.gold : const Color(0x44D9A441),
          width: highlight ? 1.5 : 1.0,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 38,
            child: Text(
              AppStrings.ltr('#${entry.rank}'),
              style: TextStyle(
                color: _rankColor(entry.rank),
                fontWeight: FontWeight.w900,
                fontSize: 15,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isAlliance && entry.tag != null
                      ? '[${entry.tag}] ${entry.name}'
                      : entry.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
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
          const Icon(Icons.shield, size: 15, color: Color(0xFF8EC5FF)),
          const SizedBox(width: 4),
          Text(
            fmt.format(entry.power),
            textDirection: TextDirection.ltr,
            style: const TextStyle(
              color: Color(0xFFF3CF7A),
              fontWeight: FontWeight.w900,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}
