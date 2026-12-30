import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';

/// Exact soldier count with separators, e.g. 11,000 (never shortened).
String formatCount(int value) =>
    NumberFormat.decimalPattern('en').format(value);

/// Per-soldier number with at most two decimals, e.g. 3.5 or 81.55.
String formatFraction(double value) =>
    NumberFormat('#,##0.##', 'en').format(value);

/// "selected / max" that opens a number pad on tap. With armies in the
/// thousands a slider alone cannot pick an exact count.
class TroopCountField extends StatelessWidget {
  const TroopCountField({
    super.key,
    required this.value,
    required this.max,
    required this.onChanged,
    this.total,
    this.min = 0,
    this.label,
    this.color = AppTheme.gold,
    this.fontSize = 13,
  });

  final int value;
  final int min;

  /// The most that can be typed.
  final int max;

  /// The number shown after the slash when it differs from [max].
  final int? total;
  final String? label;
  final Color color;
  final double fontSize;

  /// Null makes the field read-only.
  final ValueChanged<int>? onChanged;

  Future<void> _edit(BuildContext context) async {
    final typed = await showDialog<int>(
      context: context,
      builder: (_) => _TroopCountDialog(value: value, min: min, max: max),
    );
    if (typed != null && context.mounted) onChanged?.call(typed);
  }

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: color,
      fontWeight: FontWeight.w800,
      fontSize: fontSize,
    );
    final enabled = onChanged != null && max > 0;

    return Semantics(
      button: enabled,
      label: AppStrings.of(context).enterCount,
      child: InkWell(
        onTap: enabled ? () => _edit(context) : null,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (label != null) Text('$label: ', style: style),
              Text(
                AppStrings.ltr(
                  '${formatCount(value)} / ${formatCount(total ?? max)}',
                ),
                style: style,
              ),
              if (enabled) ...[
                const SizedBox(width: 5),
                Icon(Icons.edit, size: fontSize + 1, color: color),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TroopCountDialog extends StatefulWidget {
  const _TroopCountDialog({
    required this.value,
    required this.min,
    required this.max,
  });

  final int value;
  final int min;
  final int max;

  @override
  State<_TroopCountDialog> createState() => _TroopCountDialogState();
}

class _TroopCountDialogState extends State<_TroopCountDialog> {
  late final TextEditingController _ctrl =
      TextEditingController(text: '${widget.value}')
        ..selection =
            TextSelection(baseOffset: 0, extentOffset: '${widget.value}'.length);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final typed = int.tryParse(_ctrl.text);
    if (typed == null) return;
    Navigator.of(context).pop(typed.clamp(widget.min, widget.max));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Kit2Dialog(
      title: s.enterCount,
      actions: [
        GameButton(
          key: const Key('troop_count_ok'),
          label: s.get('ok'),
          variant: GameButtonVariant.green,
          onTap: _submit,
        ),
      ],
      child: TextField(
        key: const Key('troop_count_input'),
        controller: _ctrl,
        autofocus: true,
        keyboardType: TextInputType.number,
        // Nine digits always fit in an int and cover any army.
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(9),
        ],
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        decoration: InputDecoration(
          helperText: '${s.max}: ${AppStrings.ltr(formatCount(widget.max))}',
        ),
        onSubmitted: (_) => _submit(),
      ),
    );
  }
}
