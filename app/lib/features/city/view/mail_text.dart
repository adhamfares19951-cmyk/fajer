import '../../../core/l10n/app_strings.dart';
import '../data/battle_report_view.dart';
import '../data/mail.dart';

/// Words of the letters and reports, the same in the log and inside each report.
extension MailText on MailItem {
  /// Name of the other side: a city, or a camp and its level.
  String opponentName(AppStrings s) {
    final raw = data['mode'] == 'pve'
        ? (data['target_label'] as String?) ?? title
        : (data['opponent'] as String?) ??
            (data[data['side'] == 'defender'
                ? 'attacker_name'
                : 'defender_name'] as String?) ??
            title;
    return data['mode'] == 'pve' ? s.battleTarget(raw) : raw;
  }

  /// "Attack on X" or "Defending the city against X".
  String battleHeadline(AppStrings s) => s.fill(
      data['side'] == 'defender' ? 'report_defend_from' : 'report_attack_on',
      opponentName(s));

  /// The one word of a battle: won, held, lost or drawn.
  String outcomeWord(AppStrings s) {
    final view = BattleReportView(data);
    if (view.draw) return s.draw;
    if (!view.won) return s.defeat;
    if (view.isDefender) return s.get('report_held');
    return s.get(data['rally_id'] != null ? 'report_rally_won' : 'report_won');
  }

  /// What the battle brought or cost, in one line.
  String battleResultLine(AppStrings s) {
    final view = BattleReportView(data);
    final share = data['rally_participant'] as Map?;
    final loot = (share == null
            ? view.loot
            : BattleReportView.lootOf(share['loot']))
        .values
        .fold(0, (a, b) => a + b);
    if (loot > 0) {
      return s.fillAll(view.isDefender ? 'report_lost_res' : 'report_won_res',
          {'n': s.compactAmount(loot)});
    }
    if (view.won && view.isDefender) {
      return s.fillAll(
          'report_killed_n', {'n': s.compactAmount(view.theirDead)});
    }
    return '${s.woundedLabel}: ${s.compactAmount(view.myWounded)} · '
        '${s.deadLabel}: ${s.compactAmount(view.myDead)}';
  }

  String letterTitle(AppStrings s) => titleKey != null && titleKey!.isNotEmpty
      ? s.get(titleKey!)
      : title;

  String letterBody(AppStrings s) =>
      bodyKey != null && bodyKey!.isNotEmpty ? s.get(bodyKey!) : (body ?? '');

  String expiryText(AppStrings s, DateTime now) {
    if (isExpired(now)) return s.mailExpired;
    final days = expiresAt.difference(now).inDays;
    return days <= 0 ? s.mailExpiresToday : s.mailExpiresInDays(days);
  }
}

/// `X 212 · Y 148`, or null when the report does not say where.
String? coordsText(Object? coords) {
  if (coords is! Map || coords['x'] is! num || coords['y'] is! num) return null;
  return AppStrings.ltr('X ${coords['x']} · Y ${coords['y']}');
}
