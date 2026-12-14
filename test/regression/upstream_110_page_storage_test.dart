// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// google/flutter.widgets#110 and #514: the list required a PageStorage
// ancestor and read whatever value another widget had stored under the same
// PageStorageKey as its own position.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollex/scrollex.dart';

const _screenSize = Size(400, 400);
const _itemExtent = 40.0;

void main() {
  void setView(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = _screenSize;
    addTearDown(tester.view.reset);
  }

  Widget item(BuildContext context, int index) =>
      SizedBox(height: _itemExtent, child: Text('Item $index'));

  ItemPosition leadingPosition(ItemPositionsListener listener) =>
      listener.itemPositions.value.reduce(
        (a, b) => a.itemLeadingEdge < b.itemLeadingEdge ? a : b,
      );

  group('ScrollablePositionedList without a PageStorage ancestor', () {
    testWidgets('builds, jumps and reports positions after a drag',
        (tester) async {
      setView(tester);
      final controller = ItemScrollController();
      final positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: ScrollablePositionedList.builder(
            itemCount: 100,
            itemBuilder: item,
            itemScrollController: controller,
            itemPositionsListener: positions,
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Item 0'), findsOneWidget);

      controller.jumpTo(index: 20);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(leadingPosition(positions).index, 20);

      // A drag publishes positions, which is when the list writes its
      // position to PageStorage.
      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, -100),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(leadingPosition(positions).index, 22);
      expect(
        leadingPosition(positions).itemLeadingEdge,
        moreOrLessEquals(-0.05, epsilon: 1e-3),
      );
    });

    testWidgets('works in an OverlayEntry with no route', (tester) async {
      setView(tester);
      final positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Overlay(
            initialEntries: [
              OverlayEntry(
                builder: (context) => ScrollablePositionedList.builder(
                  itemCount: 100,
                  itemBuilder: item,
                  itemPositionsListener: positions,
                ),
              ),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);

      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, -100),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(leadingPosition(positions).index, 2);
    });
  });

  group('ScrollablePositionedList with a PageStorageKey', () {
    testWidgets(
        'ignores a value of another type stored under the same key and uses '
        'initialScrollIndex', (tester) async {
      setView(tester);
      final bucket = PageStorageBucket();
      const key = PageStorageKey<String>('feed');
      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: PageStorage(
            bucket: bucket,
            child: ListView.builder(
              key: key,
              controller: scrollController,
              itemCount: 100,
              itemBuilder: item,
            ),
          ),
        ),
      );
      scrollController.jumpTo(300);
      await tester.pump();
      // The ListView keeps its offset, a double, under the key.
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: PageStorage(bucket: bucket, child: const SizedBox()),
        ),
      );

      final positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: PageStorage(
            bucket: bucket,
            child: ScrollablePositionedList.builder(
              key: key,
              itemCount: 100,
              itemBuilder: item,
              initialScrollIndex: 4,
              itemPositionsListener: positions,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(leadingPosition(positions).index, 4);
      expect(leadingPosition(positions).itemLeadingEdge, 0);
    });

    testWidgets('two sibling lists restore their own positions',
        (tester) async {
      setView(tester);
      final bucket = PageStorageBucket();

      Widget build(List<Widget> lists) => Directionality(
            textDirection: TextDirection.ltr,
            child: PageStorage(
              bucket: bucket,
              child: Column(
                children: [
                  for (final list in lists) Expanded(child: list),
                ],
              ),
            ),
          );

      Widget list(
        String name, {
        ItemScrollController? controller,
        required ItemPositionsListener positions,
      }) =>
          ScrollablePositionedList.builder(
            key: PageStorageKey<String>(name),
            itemCount: 100,
            itemBuilder: item,
            itemScrollController: controller,
            itemPositionsListener: positions,
          );

      final firstController = ItemScrollController();
      final secondController = ItemScrollController();
      final firstPositions = ItemPositionsListener.create();
      final secondPositions = ItemPositionsListener.create();
      await tester.pumpWidget(
        build([
          list(
            'first',
            controller: firstController,
            positions: firstPositions,
          ),
          list(
            'second',
            controller: secondController,
            positions: secondPositions,
          ),
        ]),
      );
      firstController.jumpTo(index: 30);
      secondController.jumpTo(index: 60);
      await tester.pump();
      expect(leadingPosition(firstPositions).index, 30);
      expect(leadingPosition(secondPositions).index, 60);

      await tester.pumpWidget(build(const [SizedBox(), SizedBox()]));

      final restoredFirst = ItemPositionsListener.create();
      final restoredSecond = ItemPositionsListener.create();
      await tester.pumpWidget(
        build([
          list('first', positions: restoredFirst),
          list('second', positions: restoredSecond),
        ]),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(leadingPosition(restoredFirst).index, 30);
      expect(leadingPosition(restoredSecond).index, 60);
    });
  });
}
