import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';

/// One of several things to search for.
class MapChoice extends StatelessWidget {
  const MapChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 34),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
            decoration: BoxDecoration(
              color:
                  selected ? const Color(0xFF7A5517) : const Color(0xFF152538),
              borderRadius: BorderRadius.circular(17),
              border: Border.all(
                color: selected ? Kit2Colors.title : const Color(0x88D9A441),
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: selected ? Kit2Colors.title : AppTheme.ivory,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      );
}

/// Window that takes the map to typed coordinates.
class CoordJumpDialog extends StatefulWidget {
  const CoordJumpDialog({
    super.key,
    required this.initialX,
    required this.initialY,
    required this.maxCoord,
    required this.onJump,
  });

  final int initialX;
  final int initialY;
  final int maxCoord;
  final void Function(int x, int y) onJump;

  @override
  State<CoordJumpDialog> createState() => _CoordJumpDialogState();
}

class _CoordJumpDialogState extends State<CoordJumpDialog> {
  late final TextEditingController _xCtrl =
      TextEditingController(text: '${widget.initialX}');
  late final TextEditingController _yCtrl =
      TextEditingController(text: '${widget.initialY}');
  String? _error;

  @override
  void dispose() {
    _xCtrl.dispose();
    _yCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Kit2Dialog(
      title: s.mapJumpTitle,
      actions: [
        GameButton(
          label: s.mapJumpGo,
          icon: Icons.my_location,
          variant: GameButtonVariant.green,
          onTap: () {
            final x = int.tryParse(_xCtrl.text.trim());
            final y = int.tryParse(_yCtrl.text.trim());
            if (x == null ||
                y == null ||
                x < 0 ||
                x > widget.maxCoord ||
                y < 0 ||
                y > widget.maxCoord) {
              setState(() => _error = s.mapJumpInvalid(widget.maxCoord));
              return;
            }
            Navigator.of(context).pop();
            widget.onJump(x, y);
          },
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('map_coord_x'),
                  controller: _xCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'X'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  key: const Key('map_coord_y'),
                  controller: _yCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'Y'),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(
                color: Color(0xFFFF9A90),
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Saved places of the map.
class MapFavoritesSheet extends StatefulWidget {
  const MapFavoritesSheet({
    super.key,
    required this.currentX,
    required this.currentY,
    required this.onJump,
  });

  final int currentX;
  final int currentY;
  final void Function(int x, int y) onJump;

  @override
  State<MapFavoritesSheet> createState() => _MapFavoritesSheetState();
}

class _MapFavoritesSheetState extends State<MapFavoritesSheet> {
  final _labelCtrl = TextEditingController();
  List<MapFavoriteItem> _items = const [];
  bool _loading = true;
  bool _saving = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await context.read<CityCubit>().fetchFavorites();
      if (!mounted) return;
      setState(() {
        _items = items;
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

  /// Why the saved places could not be loaded.
  ApiException? _error;

  Future<void> _saveCurrent(AppStrings s) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _notice = null;
    });
    final res = await context.read<CityCubit>().addFavorite(
          x: widget.currentX,
          y: widget.currentY,
          label: _labelCtrl.text,
        );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (res.items != null) {
        _items = res.items!;
        _labelCtrl.clear();
        _notice = s.mapFavoriteSaved;
      } else {
        _notice = res.errorCode == 'favorites_full'
            ? s.mapFavoriteFull
            : s.error(res.errorCode ?? 'error');
      }
    });
  }

  Future<void> _remove(int id) async {
    final items = await context.read<CityCubit>().deleteFavorite(id);
    if (!mounted || items == null) return;
    setState(() {
      _items = items;
      _notice = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Kit2Sheet(
      title: s.mapFavorites,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _labelCtrl,
            maxLength: 40,
            decoration: InputDecoration(
              hintText: s.mapFavoriteLabelHint,
              counterText: '',
            ),
          ),
          const SizedBox(height: 8),
          GameButton(
            label:
                '${s.mapFavoriteSaveHere} ${AppStrings.coords(widget.currentX, widget.currentY)}',
            icon: Icons.star,
            busy: _saving,
            onTap: _saving ? null : () => _saveCurrent(s),
          ),
          if (_notice != null) ...[
            const SizedBox(height: 8),
            Text(
              _notice!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFF3CF7A),
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (_loading)
            const Center(child: CircularProgressIndicator(color: AppTheme.gold))
          else if (_error != null)
            Kit2LoadError(
              message: s.error(_error!.code, network: _error!.isNetwork),
              onRetry: _load,
            )
          else if (_items.isEmpty)
            Text(
              s.mapFavoriteEmpty,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.sand),
            )
          else
            for (final fav in _items)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => widget.onJump(fav.x, fav.y),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0x66122130),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0x44D9A441)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.location_on,
                                  size: 16, color: AppTheme.gold),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  fav.label ?? AppStrings.coords(fav.x, fav.y),
                                  style: const TextStyle(
                                    color: AppTheme.ivory,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                AppStrings.coords(fav.x, fav.y),
                                style: const TextStyle(
                                  color: AppTheme.sand,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline,
                          color: Color(0xFFFF9A90), size: 20),
                      onPressed: () => _remove(fav.id),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
