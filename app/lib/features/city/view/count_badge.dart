import 'package:flutter/material.dart';

/// Red number on the corner of a button: something there is waiting for the player.
class CountBadge extends StatelessWidget {
  const CountBadge({super.key, required this.count, required this.child});

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) => count <= 0
      ? child
      : Stack(
          clipBehavior: Clip.none,
          children: [
            child,
            PositionedDirectional(
              top: -4,
              end: -4,
              child: IgnorePointer(
                child: Container(
                  constraints:
                      const BoxConstraints(minWidth: 20, minHeight: 20),
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD32F2F),
                    borderRadius: BorderRadius.circular(10),
                    border:
                        Border.all(color: const Color(0xFFFFE9C2), width: 1.2),
                    boxShadow: const [
                      BoxShadow(color: Color(0x99000000), blurRadius: 4),
                    ],
                  ),
                  child: Text(
                    count > 99 ? '99+' : '$count',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      height: 1.2,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
}
