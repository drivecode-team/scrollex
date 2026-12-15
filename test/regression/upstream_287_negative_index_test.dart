// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// google/flutter.widgets#287 (also #504, #112, #121): itemBuilder was called
// with index -1, and an index past an empty list failed an assertion. Every
// index the list receives is clamped to [0, itemCount - 1], and to 0 for an
// empty list; no call throws.

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollex/scrollex.dart';

const _screenSize = Size(400, 400);
const _itemExtent = 40.0;
const _separatorExtent = 10.0;
const _scrollDuration = Duration(seconds: 1);

const _bothPlatforms =
    TargetPlatformVariant({TargetPlatform.iOS, TargetPlatform.android});

/// Records every index passed to the builders, with the itemCount of the
/// widget that made the call.
class _Calls {
  final items = <(int, int)>[];
  final separators = <(int, int)>[];

  /// Item indexes outside [0, itemCount).
  Iterable<(int, int)> get badItems =>
      items.where((call) => call.$2 < 0 || call.$2 >= call.$1);

  /// Separator indexes outside [0, itemCount - 1).
  Iterable<(int, int)> get badSeparators =>
      separators.where((call) => call.$2 < 0 || call.$2 >= call.$1 - 1);

  void expectInRange() {
    expect(badItems, isEmpty, reason: '(itemCount, index) item calls');
    expect(
      badSeparators,
      isEmpty,
      reason: '(itemCount, index) separator calls',
    );
  }
}

class _Config {
  const _Config({
    this.scrollDirection = Axis.vertical,
    this.reverse = false,
    this.separated = false,
    this.shrinkWrap = false,
  });

  final Axis scrollDirection;
  final bool reverse;
  final bool separated;
  final bool shrinkWrap;

  @override
  String toString() => [
        scrollDirection.name,
        if (reverse) 'reverse',
        if (separated) 'separated',
        if (shrinkWrap) 'shrinkWrap',
      ].join(', ');
}

void main() {
  void setView(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = _screenSize;
    addTearDown(tester.view.reset);
  }

  Widget host(Widget child, {PageStorageBucket? bucket}) => Directionality(
        textDirection: TextDirection.ltr,
        child: PageStorage(bucket: bucket ?? PageStorageBucket(), child: child),
      );

  Widget buildList(
    _Calls calls, {
    required int itemCount,
    _Config config = const _Config(),
    Key? key,
    ItemScrollController? itemScrollController,
    ItemPositionsListener? itemPositionsListener,
    int initialScrollIndex = 0,
  }) {
    final vertical = config.scrollDirection == Axis.vertical;
    Widget item(BuildContext context, int index) {
      calls.items.add((itemCount, index));
      return SizedBox(
        height: vertical ? _itemExtent : null,
        width: vertical ? null : _itemExtent,
        child: Text('Item $index'),
      );
    }

    Widget separator(BuildContext context, int index) {
      calls.separators.add((itemCount, index));
      return SizedBox(
        height: vertical ? _separatorExtent : null,
        width: vertical ? null : _separatorExtent,
      );
    }

    return config.separated
        ? ScrollablePositionedList.separated(
            key: key,
            itemCount: itemCount,
            itemBuilder: item,
            separatorBuilder: separator,
            itemScrollController: itemScrollController,
            itemPositionsListener: itemPositionsListener,
            initialScrollIndex: initialScrollIndex,
            scrollDirection: config.scrollDirection,
            reverse: config.reverse,
            shrinkWrap: config.shrinkWrap,
          )
        : ScrollablePositionedList.builder(
            key: key,
            itemCount: itemCount,
            itemBuilder: item,
            itemScrollController: itemScrollController,
            itemPositionsListener: itemPositionsListener,
            initialScrollIndex: initialScrollIndex,
            scrollDirection: config.scrollDirection,
            reverse: config.reverse,
            shrinkWrap: config.shrinkWrap,
          );
  }

  /// Item 0 is the first visible item and sits at the leading edge.
  void expectItem0AtLeadingEdge(ItemPositionsListener positions) {
    final first = positions.itemPositions.value.reduce(
      (a, b) => a.itemLeadingEdge < b.itemLeadingEdge ? a : b,
    );
    expect(first.index, 0);
    expect(first.itemLeadingEdge, 0);
  }

  /// The reported positions in index order, for comparing two lists.
  List<ItemPosition> sortedPositions(ItemPositionsListener positions) =>
      positions.itemPositions.value.toList()
        ..sort((a, b) => a.index.compareTo(b.index));

  group('index clamp', () {
    for (final separated in [false, true]) {
      final config = _Config(separated: separated);

      testWidgets(
          'jumpTo(0) on an empty list, then items arrive: no negative index '
          '($config)', (tester) async {
        setView(tester);
        final calls = _Calls();
        final controller = ItemScrollController();
        await tester.pumpWidget(
          host(
            buildList(
              calls,
              itemCount: 0,
              config: config,
              itemScrollController: controller,
            ),
          ),
        );

        controller.jumpTo(index: 0);
        await tester.pump();
        await tester.pumpWidget(
          host(
            buildList(
              calls,
              itemCount: 10,
              config: config,
              itemScrollController: controller,
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        calls.expectInRange();
        expect(find.text('Item 0'), findsOneWidget);
      });

      testWidgets(
          'scrollTo(-5) from item 200 ends at item 0 and completes '
          '($config)', (tester) async {
        setView(tester);
        final calls = _Calls();
        final controller = ItemScrollController();
        final positions = ItemPositionsListener.create();
        await tester.pumpWidget(
          host(
            buildList(
              calls,
              itemCount: 500,
              config: config,
              itemScrollController: controller,
              itemPositionsListener: positions,
              initialScrollIndex: 200,
            ),
          ),
        );

        var completed = false;
        unawaited(
          controller
              .scrollTo(index: -5, duration: _scrollDuration)
              .then((_) => completed = true),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        calls.expectInRange();
        expect(completed, isTrue);
        expectItem0AtLeadingEdge(positions);
      }, variant: _bothPlatforms);

      testWidgets('initialScrollIndex: -1 is treated as 0 ($config)',
          (tester) async {
        setView(tester);
        final calls = _Calls();
        final positions = ItemPositionsListener.create();
        await tester.pumpWidget(
          host(
            buildList(
              calls,
              itemCount: 10,
              config: config,
              itemPositionsListener: positions,
              initialScrollIndex: -1,
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        calls.expectInRange();
        expectItem0AtLeadingEdge(positions);
      });

      testWidgets(
          'initialScrollIndex: 5 on an empty list builds nothing, then shows '
          'item 0 when items arrive ($config)', (tester) async {
        setView(tester);
        final calls = _Calls();
        final positions = ItemPositionsListener.create();
        await tester.pumpWidget(
          host(
            buildList(
              calls,
              itemCount: 0,
              config: config,
              itemPositionsListener: positions,
              initialScrollIndex: 5,
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(calls.items, isEmpty);
        expect(calls.separators, isEmpty);

        await tester.pumpWidget(
          host(
            buildList(
              calls,
              itemCount: 10,
              config: config,
              itemPositionsListener: positions,
              initialScrollIndex: 5,
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        calls.expectInRange();
        expectItem0AtLeadingEdge(positions);
      });
    }

    for (final config in const [
      _Config(),
      _Config(scrollDirection: Axis.horizontal),
      _Config(reverse: true),
      _Config(separated: true),
      _Config(scrollDirection: Axis.horizontal, separated: true),
      _Config(reverse: true, separated: true),
    ]) {
      testWidgets('jumpTo(-1) clamps to item 0 ($config)', (tester) async {
        setView(tester);
        final calls = _Calls();
        final controller = ItemScrollController();
        final positions = ItemPositionsListener.create();
        await tester.pumpWidget(
          host(
            buildList(
              calls,
              itemCount: 10,
              config: config,
              itemScrollController: controller,
              itemPositionsListener: positions,
            ),
          ),
        );

        controller.jumpTo(index: -1);
        await tester.pump();

        expect(tester.takeException(), isNull);
        calls.expectInRange();
        expectItem0AtLeadingEdge(positions);
      }, variant: _bothPlatforms);
    }

    for (final separated in [false, true]) {
      final config = _Config(separated: separated);
      testWidgets(
          'itemCount 0 -> 1 -> 0 -> 3 with jumpTo(2) between steps stays in '
          'range ($config)', (tester) async {
        setView(tester);
        final calls = _Calls();
        final controller = ItemScrollController();
        for (final itemCount in [0, 1, 0, 3]) {
          await tester.pumpWidget(
            host(
              buildList(
                calls,
                itemCount: itemCount,
                config: config,
                itemScrollController: controller,
              ),
            ),
          );
          expect(tester.takeException(), isNull, reason: 'build $itemCount');

          controller.jumpTo(index: 2);
          await tester.pump();
          expect(tester.takeException(), isNull, reason: 'jump $itemCount');
          calls.expectInRange();
        }
        expect(find.text('Item 2'), findsOneWidget);
      });
    }

    testWidgets('an index of 7 restored from PageStorage is clamped',
        (tester) async {
      setView(tester);
      final bucket = PageStorageBucket();
      const key = PageStorageKey<String>('list');
      final calls = _Calls();
      final controller = ItemScrollController();
      final stored = ItemPositionsListener.create();

      Future<void> storeIndex7() async {
        await tester.pumpWidget(
          host(
            buildList(
              calls,
              key: key,
              itemCount: 100,
              itemScrollController: controller,
              itemPositionsListener: stored,
            ),
            bucket: bucket,
          ),
        );
        controller.jumpTo(index: 7);
        await tester.pump();
        // The list stores its first visible position.
        expect(
          stored.itemPositions.value
              .reduce((a, b) => a.itemLeadingEdge < b.itemLeadingEdge ? a : b)
              .index,
          7,
        );
        await tester.pumpWidget(host(const SizedBox(), bucket: bucket));
      }

      await storeIndex7();
      final positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        host(
          buildList(
            calls,
            key: key,
            itemCount: 3,
            itemPositionsListener: positions,
          ),
          bucket: bucket,
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      calls.expectInRange();
      expect(find.text('Item 2'), findsOneWidget);
      expect(
        positions.itemPositions.value.map((position) => position.index),
        contains(2),
      );

      await tester.pumpWidget(host(const SizedBox(), bucket: bucket));
      await storeIndex7();
      calls.items.clear();
      await tester.pumpWidget(
        host(
          buildList(calls, key: key, itemCount: 0),
          bucket: bucket,
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(calls.items, isEmpty);
    });

    testWidgets(
        'itemCount shrinks during a far scrollTo: no error, the future '
        'completes', (tester) async {
      setView(tester);
      final calls = _Calls();
      final controller = ItemScrollController();
      await tester.pumpWidget(
        host(
          buildList(
            calls,
            itemCount: 500,
            itemScrollController: controller,
          ),
        ),
      );

      var completed = false;
      unawaited(
        controller
            .scrollTo(index: 400, duration: _scrollDuration)
            .then((_) => completed = true),
      );
      await tester.pump();
      await tester.pump(_scrollDuration ~/ 2);
      await tester.pumpWidget(
        host(
          buildList(
            calls,
            itemCount: 50,
            itemScrollController: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      calls.expectInRange();
      expect(completed, isTrue);
      expect(find.text('Item 49'), findsOneWidget);
    }, variant: _bothPlatforms);

    testWidgets(
        'scrollTo(-1) while a far scrollTo runs ends at item 0 and completes '
        'both futures', (tester) async {
      setView(tester);
      final calls = _Calls();
      final controller = ItemScrollController();
      final positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        host(
          buildList(
            calls,
            itemCount: 500,
            itemScrollController: controller,
            itemPositionsListener: positions,
            initialScrollIndex: 200,
          ),
        ),
      );

      var completed = 0;
      unawaited(
        controller
            .scrollTo(index: 400, duration: _scrollDuration)
            .then((_) => completed++),
      );
      await tester.pump();
      await tester.pump(_scrollDuration ~/ 2);
      unawaited(
        controller
            .scrollTo(index: -1, duration: _scrollDuration)
            .then((_) => completed++),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      calls.expectInRange();
      expect(completed, 2);
      expectItem0AtLeadingEdge(positions);
    }, variant: _bothPlatforms);

    testWidgets(
        'itemCount drops to 0 during a far scrollTo: no error, the future '
        'completes', (tester) async {
      setView(tester);
      final calls = _Calls();
      final controller = ItemScrollController();
      await tester.pumpWidget(
        host(
          buildList(calls, itemCount: 500, itemScrollController: controller),
        ),
      );

      var completed = false;
      unawaited(
        controller
            .scrollTo(index: 400, duration: _scrollDuration)
            .then((_) => completed = true),
      );
      await tester.pump();
      await tester.pump(_scrollDuration ~/ 2);
      await tester.pumpWidget(
        host(
          buildList(calls, itemCount: 0, itemScrollController: controller),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      calls.expectInRange();
      expect(completed, isTrue);
      expect(find.byType(Text), findsNothing);
    });

    testWidgets(
        'a scrollTo queued during a cross-fade survives itemCount shrinking '
        'in the same frame', (tester) async {
      setView(tester);
      final calls = _Calls();
      final controller = ItemScrollController();
      final positions = ItemPositionsListener.create();
      var itemCount = 500;
      late StateSetter setParentState;
      await tester.pumpWidget(
        host(
          StatefulBuilder(
            builder: (context, setState) {
              setParentState = setState;
              return buildList(
                calls,
                itemCount: itemCount,
                itemScrollController: controller,
                itemPositionsListener: positions,
              );
            },
          ),
        ),
      );

      var completed = 0;
      unawaited(
        controller
            .scrollTo(index: 300, duration: _scrollDuration)
            .then((_) => completed++),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // The cross-fade is running, so this call waits for the next post-frame
      // callback; the index it carries was valid for 500 items.
      unawaited(
        controller
            .scrollTo(index: 450, duration: _scrollDuration)
            .then((_) => completed++),
      );
      setParentState(() => itemCount = 50);
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      calls.expectInRange();
      expect(completed, 2);
      expect(find.text('Item 49'), findsOneWidget);
      expect(
        positions.itemPositions.value.map((position) => position.index),
        contains(49),
      );
    }, variant: _bothPlatforms);

    testWidgets('scrollTo(3) and jumpTo(0) on an empty list complete',
        (tester) async {
      setView(tester);
      final calls = _Calls();
      final controller = ItemScrollController();
      await tester.pumpWidget(
        host(
          buildList(calls, itemCount: 0, itemScrollController: controller),
        ),
      );

      var completed = false;
      unawaited(
        controller
            .scrollTo(index: 3, duration: _scrollDuration)
            .then((_) => completed = true),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(completed, isTrue);

      controller.jumpTo(index: 0);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(calls.items, isEmpty);
    });
  });

  group('index clamp with alignment', () {
    // Each case compares the clamped call with the same call on the nearest
    // valid index, and pins where that leaves the items.
    Future<List<ItemPosition>> positionsAfter(
      WidgetTester tester,
      Future<void> Function(ItemScrollController controller) move, {
      int initialScrollIndex = 0,
    }) async {
      final controller = ItemScrollController();
      final positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        host(
          buildList(
            _Calls(),
            key: UniqueKey(),
            itemCount: 500,
            itemScrollController: controller,
            itemPositionsListener: positions,
            initialScrollIndex: initialScrollIndex,
          ),
        ),
      );
      await move(controller);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      return sortedPositions(positions);
    }

    testWidgets('jumpTo(index: -3, alignment: 0.5) lands like index 0',
        (tester) async {
      setView(tester);
      Future<void> jump(ItemScrollController controller, int index) async {
        controller.jumpTo(index: index, alignment: 0.5);
        await tester.pump();
      }

      final clamped = await positionsAfter(tester, (c) => jump(c, -3),
          initialScrollIndex: 50);
      final oracle = await positionsAfter(tester, (c) => jump(c, 0),
          initialScrollIndex: 50);

      expect(clamped, oracle);
      // Item 0 cannot sit below the leading edge, so it stays at 0.
      expect(clamped.first.index, 0);
      expect(clamped.first.itemLeadingEdge, 0);
      expect(clamped.last.index, 9);
    }, variant: _bothPlatforms);

    testWidgets('jumpTo(index: 10000, alignment: 0.3) lands like the last item',
        (tester) async {
      setView(tester);
      Future<void> jump(ItemScrollController controller, int index) async {
        controller.jumpTo(index: index, alignment: 0.3);
        await tester.pump();
      }

      final clamped = await positionsAfter(tester, (c) => jump(c, 10000));
      final oracle = await positionsAfter(tester, (c) => jump(c, 499));

      expect(clamped, oracle);
      // The jump first puts the last item at 0.3; once settled, the list
      // rests with it at the trailing edge.
      expect(clamped.last.index, 499);
      expect(clamped.last.itemLeadingEdge, moreOrLessEquals(0.9));
      expect(clamped.last.itemTrailingEdge, moreOrLessEquals(1));
    }, variant: _bothPlatforms);

    for (final (path, start) in [('far', 0), ('near', 480)]) {
      testWidgets(
          'scrollTo(index: 10000, alignment: 0.3) on the $path path lands '
          'like the last item', (tester) async {
        setView(tester);
        Future<void> scroll(ItemScrollController controller, int index) async {
          var completed = false;
          unawaited(
            controller
                .scrollTo(
                  index: index,
                  alignment: 0.3,
                  duration: _scrollDuration,
                )
                .then((_) => completed = true),
          );
          await tester.pumpAndSettle();
          expect(completed, isTrue);
        }

        final clamped = await positionsAfter(
          tester,
          (c) => scroll(c, 10000),
          initialScrollIndex: start,
        );
        final oracle = await positionsAfter(
          tester,
          (c) => scroll(c, 499),
          initialScrollIndex: start,
        );

        expect(clamped, oracle);
        // The scroll ends with the last item at the trailing edge.
        expect(clamped.last.index, 499);
        expect(clamped.last.itemLeadingEdge, moreOrLessEquals(0.9));
        expect(clamped.last.itemTrailingEdge, moreOrLessEquals(1));
      }, variant: _bothPlatforms);
    }
  });

  group('index clamp with shrinkWrap', () {
    for (final scrollDirection in Axis.values) {
      final config =
          _Config(scrollDirection: scrollDirection, shrinkWrap: true);

      testWidgets('jumpTo(-1) clamps to item 0 ($config)', (tester) async {
        setView(tester);
        final calls = _Calls();
        final controller = ItemScrollController();
        final positions = ItemPositionsListener.create();
        await tester.pumpWidget(
          host(
            buildList(
              calls,
              itemCount: 100,
              config: config,
              itemScrollController: controller,
              itemPositionsListener: positions,
              initialScrollIndex: 20,
            ),
          ),
        );

        controller.jumpTo(index: -1);
        await tester.pump();

        expect(tester.takeException(), isNull);
        calls.expectInRange();
        expectItem0AtLeadingEdge(positions);
      }, variant: _bothPlatforms);

      testWidgets('scrollTo(-5) ends at item 0 and completes ($config)',
          (tester) async {
        setView(tester);
        final calls = _Calls();
        final controller = ItemScrollController();
        final positions = ItemPositionsListener.create();
        await tester.pumpWidget(
          host(
            buildList(
              calls,
              itemCount: 100,
              config: config,
              itemScrollController: controller,
              itemPositionsListener: positions,
              initialScrollIndex: 50,
            ),
          ),
        );

        var completed = false;
        unawaited(
          controller
              .scrollTo(index: -5, duration: _scrollDuration)
              .then((_) => completed = true),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        calls.expectInRange();
        expect(completed, isTrue);
        expectItem0AtLeadingEdge(positions);
      }, variant: _bothPlatforms);

      testWidgets('initialScrollIndex: -1 is treated as 0 ($config)',
          (tester) async {
        setView(tester);
        final calls = _Calls();
        final positions = ItemPositionsListener.create();
        await tester.pumpWidget(
          host(
            buildList(
              calls,
              itemCount: 100,
              config: config,
              itemPositionsListener: positions,
              initialScrollIndex: -1,
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        calls.expectInRange();
        expectItem0AtLeadingEdge(positions);
      });
    }
  });
}
