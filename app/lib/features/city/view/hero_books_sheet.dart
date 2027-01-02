import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';

/// Open the training-book sheet for one hero.
Future<void> showHeroBooksSheet(
  BuildContext context, {
  required String heroKey,
}) {
  // The city lives inside the city route; a sheet opens above it.
  final cubit = context.read<CityCubit>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xF50A1220),
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: HeroBooksSheet(heroKey: heroKey),
    ),
  );
}

/// Spend hero training books on a hero. The server keeps every rule (hall cap,
/// leftover xp, biggest book first); this sheet only asks what the player wants
/// and shows the preview before anything is spent.
class HeroBooksSheet extends StatefulWidget {
  const HeroBooksSheet({super.key, required this.heroKey});

  final String heroKey;

  @override
  State<HeroBooksSheet> createState() => _HeroBooksSheetState();
}

class _HeroBooksSheetState extends State<HeroBooksSheet> {
  bool _loading = true;
  List<BagItem> _books = const [];
  final Map<String, int> _picked = {};
  Map<String, dynamic>? _preview;
  Map<String, int>? _previewFor;
  bool _sending = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final items = await context.read<CityCubit>().fetchInventory();
      if (!mounted) return;
      setState(() {
        _books = items
            .where((i) => i.category == 'hero_book' && i.quantity > 0)
            .toList()
          ..sort((a, b) => a.itemKey.compareTo(b.itemKey));
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  int _pickedOf(String key) => _picked[key] ?? 0;

  Map<String, int> _snapshot() => {
        for (final e in _picked.entries)
          if (e.value > 0) e.key: e.value,
      };

  void _set(String key, int value, int owned) {
    final next = value.clamp(0, owned);
    setState(() {
      if (next == 0) {
        _picked.remove(key);
      } else {
        _picked[key] = next;
      }
      _preview = null;
      _previewFor = null;
    });
    _debounce?.cancel();
    if (_snapshot().isNotEmpty) {
      _debounce = Timer(const Duration(milliseconds: 300), _askPreview);
    }
  }

  Future<void> _askPreview() async {
    final asked = _snapshot();
    if (asked.isEmpty) return;
    try {
      final preview =
          await context.read<CityCubit>().previewHeroBooks(widget.heroKey, asked);
      if (!mounted) return;
      final still = _snapshot();
      if (still.length != asked.length ||
          still.entries.any((e) => asked[e.key] != e.value)) {
        return;
      }
      setState(() {
        _preview = preview;
        _previewFor = asked;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _preview = null;
        _previewFor = null;
      });
    }
  }

  Future<void> _confirm() async {
    if (_preview == null || _previewFor == null || _sending) return;
    setState(() => _sending = true);
    try {
      await context.read<CityCubit>().useHeroBooks(widget.heroKey, _previewFor!);
      if (!mounted) return;
      await Navigator.of(context).maybePop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final preview = _preview;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  s.heroBooks,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFF2E2B8),
                  ),
                ),
                const Spacer(),
                IconButton(
                  key: const ValueKey('hero_books_close'),
                  icon: const Icon(Icons.close, color: Color(0xFFB9C4D2)),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_books.isEmpty)
              Padding(
                key: const ValueKey('hero_books_empty'),
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  s.heroBooksHint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: Color(0xFFB9C4D2)),
                ),
              )
            else ...[
              for (final book in _books)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.locale.languageCode == 'ar'
                              ? book.nameAr
                              : book.nameEn,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFFE8EEF6),
                          ),
                        ),
                      ),
                      Text(
                        '${book.quantity}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFFB9C4D2),
                        ),
                      ),
                      IconButton(
                        key: ValueKey('hero_book_minus_${book.itemKey}'),
                        icon: const Icon(Icons.remove_circle_outline, size: 20),
                        color: const Color(0xFFB9C4D2),
                        onPressed: _pickedOf(book.itemKey) == 0
                            ? null
                            : () => _set(
                                  book.itemKey,
                                  _pickedOf(book.itemKey) - 1,
                                  book.quantity,
                                ),
                      ),
                      Text(
                        '${_pickedOf(book.itemKey)}',
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFFF2E2B8),
                        ),
                      ),
                      IconButton(
                        key: ValueKey('hero_book_plus_${book.itemKey}'),
                        icon: const Icon(Icons.add_circle_outline, size: 20),
                        color: const Color(0xFF3FA45B),
                        onPressed: _pickedOf(book.itemKey) >= book.quantity
                            ? null
                            : () => _set(
                                  book.itemKey,
                                  _pickedOf(book.itemKey) + 1,
                                  book.quantity,
                                ),
                      ),
                      TextButton(
                        key: ValueKey('hero_book_max_${book.itemKey}'),
                        onPressed: _pickedOf(book.itemKey) >= book.quantity
                            ? null
                            : () => _set(book.itemKey, book.quantity, book.quantity),
                        child: Text(s.heroBooksMax),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              if (preview != null)
                Text(
                  key: const ValueKey('hero_books_preview'),
                  '${s.heroBooksResult(
                    (preview['level_before'] as num?)?.toInt() ?? 0,
                    (preview['level_after'] as num?)?.toInt() ?? 0,
                  )} · ${s.heroBooksPower(
                    (preview['power_before'] as num?)?.toInt() ?? 0,
                    (preview['power_after'] as num?)?.toInt() ?? 0,
                  )}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: Color(0xFFE8EEF6)),
                ),
              const SizedBox(height: 8),
              SizedBox(
                height: 46,
                child: FilledButton(
                  key: const ValueKey('hero_books_confirm'),
                  onPressed:
                      preview == null || _sending ? null : () => _confirm(),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2E7D46),
                  ),
                  child: Text(s.heroBooksUse),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
