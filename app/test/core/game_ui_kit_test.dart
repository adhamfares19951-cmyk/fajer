import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'All shared UI kit widgets render cleanly and fall back without errors',
      (tester) async {
    var tapped = false;
    var tab = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: GameScreenScaffold(
          bgKey: 'nonexistent_bg_fallback',
          body: SingleChildScrollView(
            child: Column(
              children: [
                GamePanel(
                  child: Column(
                    children: [
                      GameTabs<int>(
                        current: tab,
                        items: const [
                          (0, 'الأول', Icons.shield),
                          (1, 'الثاني', Icons.star),
                        ],
                        onChanged: (v) => tab = v,
                      ),
                      const SizedBox(height: 8),
                      const GameProgressBar(value: 0.65, label: '65%'),
                      const SizedBox(height: 8),
                      GameButton(
                        label: 'تنفيذ',
                        variant: GameButtonVariant.gold,
                        onTap: () => tapped = true,
                      ),
                      const SizedBox(height: 8),
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          RarityFrame.circle(
                            rarity: 'legendary',
                            child: Icon(Icons.person),
                          ),
                          RarityFrame.card(
                            rarity: 'rare',
                            child: Icon(Icons.person),
                          ),
                          GearIcon(
                            slotType: 'weapon',
                            qualityColor: Colors.amber,
                            fallbackIcon: Icons.shield,
                            setKey: 'murabitun',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('65%'), findsOneWidget);
    await tester.tap(find.text('تنفيذ'));
    expect(tapped, isTrue);
  });

  testWidgets('Title ribbon and resource bar keep their text at narrow widths',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              SizedBox(width: 130, child: GameTitleRibbon(title: 'بيت الحكمة')),
              SizedBox(
                width: 76,
                child:
                    GameResourceBar(
                        icon: Icon(Icons.grass, size: 13),
                        text: '999.9K',
                        full: true),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('بيت الحكمة'), findsOneWidget);
    expect(find.text('999.9K'), findsOneWidget);
    // Both images are really painted, not replaced by the fallback.
    expect(
      find.descendant(
          of: find.byType(KitSliceImage), matching: find.byType(CustomPaint)),
      findsNWidgets(2),
    );
  });

  testWidgets('Four tabs on a phone show their whole labels', (tester) async {
    const labels = ['الأمير', 'المهارات', 'دار الصناعة', 'المخزن'];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 332,
            child: GameTabs<int>(
              current: 0,
              items: [
                for (final (i, label) in labels.indexed)
                  (i, label, Icons.shield),
              ],
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    for (final label in labels) {
      expect(
        tester.renderObject<RenderParagraph>(find.text(label)).didExceedMaxLines,
        isFalse,
      );
    }
  });

  testWidgets('Tabs keep their icon when it fits, and drop it for long labels',
      (tester) async {
    Future<void> pump(List<String> labels) => tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 380,
                child: GameTabs<int>(
                  current: 0,
                  items: [
                    for (final (i, label) in labels.indexed)
                      (i, label, Icons.shield),
                  ],
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        ));

    await pump(['جيش', 'صيد', 'خزن']);
    expect(find.byIcon(Icons.shield), findsNWidgets(3));

    const long = ['نظرة عامة', 'تدريب الجنود', 'الحصار', 'علاج الجرحى (54)'];
    await pump(long);
    expect(find.byIcon(Icons.shield), findsNothing);
    expect(tester.takeException(), isNull);
    final sizes = <double?>{};
    for (final label in long) {
      final text = tester.renderObject<RenderParagraph>(find.text(label));
      expect(text.didExceedMaxLines, isFalse);
      sizes.add(tester.widget<Text>(find.text(label)).style?.fontSize);
      // Inside its own quarter of the row, clear of the arch on both sides.
      final tab = tester.getRect(find
          .ancestor(of: find.text(label), matching: find.byType(Stack))
          .first);
      final rect = tester.getRect(find.text(label));
      expect(rect.left, greaterThan(tab.left + tab.width * .15));
      expect(rect.right, lessThan(tab.right - tab.width * .15));
    }
    expect(sizes, hasLength(1), reason: 'one size for the whole row');
  });

  testWidgets('GameButton keeps a long label whole and blocks taps when disabled',
      (tester) async {
    var taps = 0;
    const label = 'ترقية النجمة (120/270) بطاقة';
    Widget host({required bool enabled, bool busy = false}) => MaterialApp(
          home: Center(
            child: SizedBox(
              width: 150,
              child: GameButton(
                label: label,
                icon: Icons.star,
                enabled: enabled,
                busy: busy,
                onTap: () => taps++,
              ),
            ),
          ),
        );

    await tester.pumpWidget(host(enabled: true));
    expect(tester.takeException(), isNull);
    final button = tester.getRect(find.byType(GameButton));
    final text = tester.getRect(find.text(label));
    expect(text.left, greaterThan(button.left));
    expect(text.right, lessThan(button.right));
    await tester.tap(find.byType(GameButton));
    expect(taps, 1);

    await tester.pumpWidget(host(enabled: false, busy: true));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.star), findsNothing);
    await tester.tap(find.byType(GameButton));
    expect(taps, 1);
  });

  testWidgets('GameListCard, GameChip and GameDialog fit a narrow phone',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const long = 'A long name that has to share the row with a button';
    var opened = 0, bought = 0, picked = 0;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          GameListCard(
            leading: const Icon(Icons.star),
            title: const Text(long),
            subtitle: const Text(long),
            onTap: () => opened++,
            trailing: GameButton(label: long, height: 38, onTap: () => bought++),
          ),
          Wrap(children: [
            GameChip(label: long, selected: true, onTap: () {}),
            GameChip(
                label: 'T5',
                selected: false,
                locked: true,
                onTap: () => picked++),
          ]),
          GameDialog(
            title: long,
            actions: [GameButton(label: 'OK', onTap: () {})],
            child: const Text(long),
          ),
        ]),
      ),
    ));
    expect(tester.takeException(), isNull);

    // The button inside a card does not also open the card.
    await tester.tap(find.byType(GameButton).first);
    expect((opened, bought), (0, 1));
    await tester.tap(find.byIcon(Icons.star));
    expect((opened, bought), (1, 1));

    expect(find.byIcon(Icons.lock), findsOneWidget);
    await tester.tap(find.text('T5'));
    expect(picked, 1);
  });

  testWidgets('GameTabBar follows taps and swipes of the tab view',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: _TabsAppBar(),
          body: TabBarView(children: [Text('page one'), Text('page two')]),
        ),
      ),
    ));
    int current() =>
        tester.widget<GameTabs<int>>(find.byType(GameTabs<int>)).current;

    await tester.tap(find.text('B'));
    await tester.pumpAndSettle();
    expect(find.text('page two'), findsOneWidget);
    expect(current(), 1);

    await tester.fling(find.text('page two'), const Offset(400, 0), 1200);
    await tester.pumpAndSettle();
    expect(find.text('page one'), findsOneWidget);
    expect(current(), 0);
  });
}

class _TabsAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _TabsAppBar();

  @override
  Size get preferredSize => const Size.fromHeight(120);

  @override
  Widget build(BuildContext context) => AppBar(
        bottom: const GameTabBar(
          items: [('A', Icons.home), ('B', Icons.star)],
        ),
      );
}
