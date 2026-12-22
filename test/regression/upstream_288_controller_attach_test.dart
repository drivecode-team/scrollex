// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// google/flutter.widgets#288 (also the fixes proposed in #317 and #512): a
// controller could be attached to one list only. A second list that took the
// controller while the first was still mounted (Overlay, AnimatedSwitcher, a
// pushed route, a keyed replacement) failed the '_scrollableListState == null'
// assertion, and the first list detached the controller from the second when it
// left. A replaced ScrollOffsetController was never attached at all. A
// controller drives the list that took it most recently and falls back to the
// previous one when that list leaves.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollex/scrollex.dart';

import '../helpers/pump_list.dart';

final _sharedAcrossTests = ItemScrollController();

void main() {
  Widget app(Widget home) => MaterialApp(home: home);

  group('ItemScrollController used by two lists that overlap in time', () {
    testWidgets(
      'Overlay: B inserted while A is mounted, then A removed: drives B',
      (tester) async {
        setView(tester);
        final controller = ItemScrollController();
        final positionsB = ItemPositionsListener.create();
        final overlayKey = GlobalKey<OverlayState>();
        final entryA = OverlayEntry(
          builder: (_) => list(itemScrollController: controller, label: 'A'),
        );
        await tester.pumpWidget(
          app(Overlay(key: overlayKey, initialEntries: [entryA])),
        );

        overlayKey.currentState!.insert(
          OverlayEntry(
            builder: (_) => list(
              itemScrollController: controller,
              itemPositionsListener: positionsB,
              label: 'B',
            ),
          ),
        );
        await tester.pump();
        final onInsert = tester.takeException();
        entryA.remove();
        await tester.pump();
        final onRemove = tester.takeException();

        expect(onInsert, isNull, reason: '$onInsert');
        expect(onRemove, isNull, reason: '$onRemove');
        expect(controller.isAttached, isTrue);
        controller.jumpTo(index: 10);
        await tester.pump();
        expect(leadingIndex(positionsB), 10);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'keyed list inside an unkeyed Expanded of a Column: drives the new list',
      (tester) async {
        setView(tester);
        final controller = ItemScrollController();
        final positions = ItemPositionsListener.create();
        await tester.pumpWidget(
          app(
            Column(
              children: [
                Expanded(
                  child: list(
                    key: const ValueKey('one'),
                    itemScrollController: controller,
                  ),
                ),
              ],
            ),
          ),
        );
        await tester.pumpWidget(
          app(
            Column(
              children: [
                Expanded(
                  child: list(
                    key: const ValueKey('two'),
                    itemScrollController: controller,
                    itemPositionsListener: positions,
                  ),
                ),
              ],
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(controller.isAttached, isTrue);
        controller.jumpTo(index: 10);
        await tester.pump();
        expect(leadingIndex(positions), 10);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'keyed replacement as a direct Column child: drives the new list',
      (tester) async {
        setView(tester);
        final controller = ItemScrollController();
        final positions = ItemPositionsListener.create();
        Widget page(String key, {ItemPositionsListener? listener}) => app(
              Column(
                children: [
                  SizedBox(
                    key: ValueKey(key),
                    height: screenSize.height,
                    child: list(
                      itemScrollController: controller,
                      itemPositionsListener: listener,
                    ),
                  ),
                ],
              ),
            );
        await tester.pumpWidget(page('one'));

        await tester.pumpWidget(page('two', listener: positions));
        final onReplace = tester.takeException();

        expect(onReplace, isNull, reason: '$onReplace');
        expect(controller.isAttached, isTrue);
        controller.jumpTo(index: 10);
        await tester.pump();
        expect(leadingIndex(positions), 10);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'keyed replacement in a Stack: drives the new list',
      (tester) async {
        setView(tester);
        final controller = ItemScrollController();
        final positions = ItemPositionsListener.create();
        Widget page(String key, {ItemPositionsListener? listener}) => app(
              Stack(
                fit: StackFit.expand,
                children: [
                  list(
                    key: ValueKey(key),
                    itemScrollController: controller,
                    itemPositionsListener: listener,
                  ),
                ],
              ),
            );
        await tester.pumpWidget(page('one'));

        await tester.pumpWidget(page('two', listener: positions));
        final onReplace = tester.takeException();

        expect(onReplace, isNull, reason: '$onReplace');
        expect(controller.isAttached, isTrue);
        controller.jumpTo(index: 10);
        await tester.pump();
        expect(leadingIndex(positions), 10);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'AnimatedSwitcher: drives the incoming list during and after the switch',
      (tester) async {
        setView(tester);
        final controller = ItemScrollController();
        final positions = ItemPositionsListener.create();
        final showSecond = ValueNotifier(false);
        addTearDown(showSecond.dispose);
        await tester.pumpWidget(
          app(
            ValueListenableBuilder<bool>(
              valueListenable: showSecond,
              builder: (context, second, _) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: second
                    ? list(
                        key: const ValueKey('second'),
                        itemScrollController: controller,
                        itemPositionsListener: positions,
                        label: 'S',
                      )
                    : list(
                        key: const ValueKey('first'),
                        itemScrollController: controller,
                        label: 'F',
                      ),
              ),
            ),
          ),
        );

        showSecond.value = true;
        await tester.pump();
        final onSwitch = tester.takeException();
        expect(onSwitch, isNull, reason: '$onSwitch');
        controller.jumpTo(index: 5);
        await tester.pump(const Duration(milliseconds: 100));
        expect(leadingIndex(positions), 5);
        await tester.pumpAndSettle();
        final afterSettle = tester.takeException();

        expect(afterSettle, isNull, reason: '$afterSettle');
        expect(controller.isAttached, isTrue);
        controller.jumpTo(index: 10);
        await tester.pump();
        expect(leadingIndex(positions), 10);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'Navigator: push drives page 2, pop drives page 1 again',
      (tester) async {
        setView(tester);
        final controller = ItemScrollController();
        final positions1 = ItemPositionsListener.create();
        final positions2 = ItemPositionsListener.create();
        final navigatorKey = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navigatorKey,
            home: list(
              itemScrollController: controller,
              itemPositionsListener: positions1,
              label: 'P',
            ),
          ),
        );

        navigatorKey.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => list(
              itemScrollController: controller,
              itemPositionsListener: positions2,
              label: 'Q',
            ),
          ),
        );
        await tester.pump();
        final onPush = tester.takeException();
        await tester.pumpAndSettle();
        expect(onPush, isNull, reason: '$onPush');
        controller.jumpTo(index: 10);
        await tester.pump();
        expect(leadingIndex(positions2), 10);
        expect(leadingIndex(positions1), 0);

        navigatorKey.currentState!.pop();
        await tester.pumpAndSettle();
        final onPop = tester.takeException();

        expect(onPop, isNull, reason: '$onPop');
        expect(controller.isAttached, isTrue);
        controller.jumpTo(index: 20);
        await tester.pump();
        expect(leadingIndex(positions1), 20);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'Navigator: page 2 is still driven while its pop transition runs',
      (tester) async {
        setView(tester);
        final controller = ItemScrollController();
        final positions1 = ItemPositionsListener.create();
        final positions2 = ItemPositionsListener.create();
        final navigatorKey = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navigatorKey,
            home: list(
              itemScrollController: controller,
              itemPositionsListener: positions1,
              label: 'P',
            ),
          ),
        );
        navigatorKey.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => list(
              itemScrollController: controller,
              itemPositionsListener: positions2,
              label: 'Q',
            ),
          ),
        );
        await tester.pumpAndSettle();
        final onPush = tester.takeException();
        expect(onPush, isNull, reason: '$onPush');

        navigatorKey.currentState!.pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        controller.jumpTo(index: 30);
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(leadingIndex(positions2), 30);
        expect(leadingIndex(positions1), 0);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'two lists mounted at once: drives the newer, then falls back to the '
      'older when the newer leaves',
      (tester) async {
        setView(tester);
        final controller = ItemScrollController();
        final positionsA = ItemPositionsListener.create();
        final positionsB = ItemPositionsListener.create();
        Widget page({required bool withB}) => host(
              Column(
                children: [
                  Expanded(
                    child: list(
                      key: const ValueKey('A'),
                      itemScrollController: controller,
                      itemPositionsListener: positionsA,
                    ),
                  ),
                  if (withB)
                    Expanded(
                      child: list(
                        key: const ValueKey('B'),
                        itemScrollController: controller,
                        itemPositionsListener: positionsB,
                      ),
                    ),
                ],
              ),
            );
        await pumpList(tester, page(withB: false));

        await tester.pumpWidget(page(withB: true));
        final onAdd = tester.takeException();
        expect(onAdd, isNull, reason: '$onAdd');
        controller.jumpTo(index: 10);
        await tester.pump();
        expect(leadingIndex(positionsB), 10);
        expect(leadingIndex(positionsA), 0);

        await tester.pumpWidget(page(withB: false));
        expect(tester.takeException(), isNull);
        expect(controller.isAttached, isTrue);
        controller.jumpTo(index: 20);
        await tester.pump();
        expect(leadingIndex(positionsA), 20);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'GlobalKey reparent: the moved list keeps the controller',
      (tester) async {
        setView(tester);
        final controller = ItemScrollController();
        final positions = ItemPositionsListener.create();
        final listKey = GlobalKey();
        Widget page({required bool inFirstSlot}) {
          final positioned = list(
            key: listKey,
            itemScrollController: controller,
            itemPositionsListener: positions,
          );
          return host(
            Column(
              children: [
                Expanded(child: inFirstSlot ? positioned : const SizedBox()),
                Expanded(child: inFirstSlot ? const SizedBox() : positioned),
              ],
            ),
          );
        }

        await pumpList(tester, page(inFirstSlot: false));

        await tester.pumpWidget(page(inFirstSlot: true));

        expect(tester.takeException(), isNull);
        expect(controller.isAttached, isTrue);
        controller.jumpTo(index: 10);
        await tester.pump();
        expect(leadingIndex(positions), 10);
      },
      variant: bothPhysics,
    );
  });

  group('ItemScrollController replaced in didUpdateWidget', () {
    testWidgets(
      'the new controller is attached and the old one detached',
      (tester) async {
        final first = ItemScrollController();
        final second = ItemScrollController();
        await pumpList(tester, list(itemScrollController: first));

        await tester.pumpWidget(host(list(itemScrollController: second)));

        expect(first.isAttached, isFalse);
        expect(second.isAttached, isTrue);
      },
      variant: bothPhysics,
    );
  });

  group('ItemScrollController kept across tests (#288)', () {
    testWidgets('a first test attaches it', (tester) async {
      setView(tester);
      await tester
          .pumpWidget(app(list(itemScrollController: _sharedAcrossTests)));

      expect(_sharedAcrossTests.isAttached, isTrue);
    }, variant: bothPhysics);

    testWidgets('a second test attaches it again', (tester) async {
      setView(tester);
      final positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        app(
          list(
            itemScrollController: _sharedAcrossTests,
            itemPositionsListener: positions,
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(_sharedAcrossTests.isAttached, isTrue);
      _sharedAcrossTests.jumpTo(index: 10);
      await tester.pump();
      expect(leadingIndex(positions), 10);
    }, variant: bothPhysics);
  });

  group('ScrollOffsetController', () {
    testWidgets(
      'AnimatedSwitcher: animateScroll drives the incoming list',
      (tester) async {
        setView(tester);
        final controller = ScrollOffsetController();
        final positions = ItemPositionsListener.create();
        final showSecond = ValueNotifier(false);
        addTearDown(showSecond.dispose);
        await tester.pumpWidget(
          app(
            ValueListenableBuilder<bool>(
              valueListenable: showSecond,
              builder: (context, second, _) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: second
                    ? list(
                        key: const ValueKey('second'),
                        scrollOffsetController: controller,
                        itemPositionsListener: positions,
                        label: 'S',
                      )
                    : list(
                        key: const ValueKey('first'),
                        scrollOffsetController: controller,
                        label: 'F',
                      ),
              ),
            ),
          ),
        );

        showSecond.value = true;
        await tester.pump();
        final onSwitch = tester.takeException();
        await tester.pumpAndSettle();
        final afterSettle = tester.takeException();
        expect(onSwitch, isNull, reason: '$onSwitch');
        expect(afterSettle, isNull, reason: '$afterSettle');

        final outcome = Outcome(
          controller.animateScroll(
            offset: 2 * itemExtent,
            duration: const Duration(milliseconds: 100),
          ),
        );
        await pumpFor(tester, total: const Duration(milliseconds: 500));

        expect(outcome.error, isNull, reason: '${outcome.error}');
        expect(outcome.completed, isTrue);
        expect(leadingIndex(positions), 2);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'a new controller passed in didUpdateWidget is attached (S5-12)',
      (tester) async {
        final first = ScrollOffsetController();
        final second = ScrollOffsetController();
        final positions = ItemPositionsListener.create();
        await pumpList(
          tester,
          list(scrollOffsetController: first, itemPositionsListener: positions),
        );
        await tester.pumpWidget(
          host(
            list(
              scrollOffsetController: second,
              itemPositionsListener: positions,
            ),
          ),
        );

        Outcome? outcome;
        Object? thrown;
        try {
          outcome = Outcome(
            second.animateScroll(
              offset: 2 * itemExtent,
              duration: const Duration(milliseconds: 100),
            ),
          );
        } catch (error) {
          thrown = error;
        }
        await pumpFor(tester, total: const Duration(milliseconds: 500));

        expect(thrown, isNull, reason: '$thrown');
        expect(outcome!.error, isNull, reason: '${outcome.error}');
        expect(outcome.completed, isTrue);
        expect(leadingIndex(positions), 2);
      },
      variant: bothPhysics,
    );

    testWidgets(
      'the replaced controller can be passed to another list',
      (tester) async {
        final first = ScrollOffsetController();
        final positions = ItemPositionsListener.create();
        await pumpList(tester, list(scrollOffsetController: first));
        await tester.pumpWidget(
          host(list(scrollOffsetController: ScrollOffsetController())),
        );

        await tester.pumpWidget(
          host(
            Column(
              children: [
                Expanded(child: list(key: const ValueKey('other'))),
                Expanded(
                  child: list(
                    key: const ValueKey('again'),
                    scrollOffsetController: first,
                    itemPositionsListener: positions,
                  ),
                ),
              ],
            ),
          ),
        );
        final onAttach = tester.takeException();
        expect(onAttach, isNull, reason: '$onAttach');

        final outcome = Outcome(
          first.animateScroll(
            offset: 2 * itemExtent,
            duration: const Duration(milliseconds: 100),
          ),
        );
        await pumpFor(tester, total: const Duration(milliseconds: 500));

        expect(outcome.completed, isTrue, reason: '${outcome.error}');
        expect(leadingIndex(positions), 2);
      },
      variant: bothPhysics,
    );
  });
}
