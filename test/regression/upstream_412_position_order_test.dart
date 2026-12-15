// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// google/flutter.widgets#412 (also #551, #429, #541): itemPositions came in
// the order the items were mounted, so `first` and `last` were not the
// lowest and highest visible index. The reported value is an unmodifiable
// List sorted by index, on both axes and with `reverse`, and separators are
// never reported.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollex/scrollex.dart';

const _screenSize = Size(400, 400);
const _itemExtent = 40.0;
const _separatorExtent = 10.0;

List<int> _indexes(ItemPositionsListener listener) =>
    listener.itemPositions.value.map((position) => position.index).toList();

final Matcher _isAscending = predicate<List<int>>((indexes) {
  for (var i = 1; i < indexes.length; i++) {
    if (indexes[i] <= indexes[i - 1]) return false;
  }
  return true;
}, 'ascending');

void main() {
  void setView(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = _screenSize;
    addTearDown(tester.view.reset);
  }

  Widget buildList({
    required int itemCount,
    required ItemPositionsListener positions,
    ItemScrollController? controller,
    int initialScrollIndex = 0,
    Axis scrollDirection = Axis.vertical,
    bool reverse = false,
    bool separated = false,
  }) {
    final vertical = scrollDirection == Axis.vertical;
    Widget item(BuildContext context, int index) => SizedBox(
          height: vertical ? _itemExtent : null,
          width: vertical ? null : _itemExtent,
          child: Text('Item $index'),
        );
    Widget separator(BuildContext context, int index) => SizedBox(
          height: vertical ? _separatorExtent : null,
          width: vertical ? null : _separatorExtent,
        );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: PageStorage(
        bucket: PageStorageBucket(),
        child: separated
            ? ScrollablePositionedList.separated(
                itemCount: itemCount,
                itemBuilder: item,
                separatorBuilder: separator,
                itemScrollController: controller,
                itemPositionsListener: positions,
                initialScrollIndex: initialScrollIndex,
                scrollDirection: scrollDirection,
                reverse: reverse,
              )
            : ScrollablePositionedList.builder(
                itemCount: itemCount,
                itemBuilder: item,
                itemScrollController: controller,
                itemPositionsListener: positions,
                initialScrollIndex: initialScrollIndex,
                scrollDirection: scrollDirection,
                reverse: reverse,
              ),
      ),
    );
  }

  /// A drag that scrolls back towards item 0 by [pixels].
  Offset dragBack(Axis scrollDirection, bool reverse, double pixels) {
    final distance = reverse ? -pixels : pixels;
    return scrollDirection == Axis.vertical
        ? Offset(0, distance)
        : Offset(distance, 0);
  }

  group('ItemPositionsListener.itemPositions', () {
    testWidgets('#412: jumpTo(10), drag back 80 px: items 8..17 in order',
        (tester) async {
      setView(tester);
      final controller = ItemScrollController();
      final positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        buildList(itemCount: 20, controller: controller, positions: positions),
      );
      controller.jumpTo(index: 10);
      await tester.pump();

      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, 80),
      );
      await tester.pumpAndSettle();

      expect(_indexes(positions), _isAscending);
      expect(positions.itemPositions.value.first.index, 8);
      expect(positions.itemPositions.value.last.index, 17);
    });

    testWidgets('#551: initialScrollIndex 50, drag back to the top: first is 0',
        (tester) async {
      setView(tester);
      final positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        buildList(
          itemCount: 100,
          positions: positions,
          initialScrollIndex: 50,
        ),
      );

      for (var i = 0; i < 6; i++) {
        await tester.drag(
          find.byType(ScrollablePositionedList),
          const Offset(0, 400),
        );
        await tester.pumpAndSettle();
      }

      expect(_indexes(positions), contains(0));
      expect(_indexes(positions), _isAscending);
      expect(positions.itemPositions.value.first.index, 0);
    });

    testWidgets('control: without a jump, a drag forward stays in order',
        (tester) async {
      setView(tester);
      final positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        buildList(itemCount: 100, positions: positions),
      );

      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();

      expect(_indexes(positions), _isAscending);
    });

    for (final scrollDirection in Axis.values) {
      for (final reverse in [false, true]) {
        for (final separated in [false, true]) {
          final name = [
            scrollDirection.name,
            if (reverse) 'reverse',
            if (separated) 'separated',
          ].join(', ');

          testWidgets('is sorted by index after a jump and a drag back ($name)',
              (tester) async {
            setView(tester);
            final controller = ItemScrollController();
            final positions = ItemPositionsListener.create();
            await tester.pumpWidget(
              buildList(
                itemCount: 100,
                controller: controller,
                positions: positions,
                scrollDirection: scrollDirection,
                reverse: reverse,
                separated: separated,
              ),
            );
            controller.jumpTo(index: 30);
            await tester.pump();

            await tester.drag(
              find.byType(ScrollablePositionedList),
              dragBack(scrollDirection, reverse, 100),
            );
            await tester.pumpAndSettle();

            final indexes = _indexes(positions);
            expect(indexes, _isAscending);
            // The items before 30 were mounted after it; they must still
            // come first.
            expect(indexes.first, lessThan(30));
            expect(indexes, contains(30));
          });
        }
      }
    }

    testWidgets('is an unmodifiable List', (tester) async {
      setView(tester);
      final positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        buildList(itemCount: 100, positions: positions),
      );
      await tester.pump();

      final value = positions.itemPositions.value;
      expect(value, isA<List<ItemPosition>>());
      expect(
        () => (value as List<ItemPosition>).add(
          const ItemPosition(index: 0, itemLeadingEdge: 0, itemTrailingEdge: 0),
        ),
        throwsUnsupportedError,
      );
    });

    testWidgets('never reports separators', (tester) async {
      setView(tester);
      final controller = ItemScrollController();
      final positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        buildList(
          itemCount: 100,
          controller: controller,
          positions: positions,
          separated: true,
        ),
      );
      controller.jumpTo(index: 30);
      await tester.pump();
      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, 100),
      );
      await tester.pumpAndSettle();

      final reported = positions.itemPositions.value;
      final indexes = reported.map((position) => position.index).toList();
      expect(indexes.toSet(), hasLength(indexes.length));
      // 50 px per item and separator: at most 9 items touch a 400 px view.
      expect(indexes.length, inInclusiveRange(8, 9));
      for (final position in reported) {
        expect(
          position.itemTrailingEdge - position.itemLeadingEdge,
          moreOrLessEquals(_itemExtent / _screenSize.height),
          reason: '$position is not an item',
        );
      }
    });
  });
}
