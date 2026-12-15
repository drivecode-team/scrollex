// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// The scrollable_positioned_list 0.3.8 surface, used only through
// `package:scrollex/scrollable_positioned_list.dart`: the import an app gets
// by swapping the package name. The twin file `scrollex_library_test.dart`
// holds the same cases for the other library; keep the two in sync.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollex/scrollable_positioned_list.dart';

const _screenSize = Size(400, 400);
const _itemExtent = 40.0;
const _scrollDuration = Duration(seconds: 1);

void main() {
  void setView(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = _screenSize;
    addTearDown(tester.view.reset);
  }

  Widget host(Widget child) => Directionality(
        textDirection: TextDirection.ltr,
        child: PageStorage(bucket: PageStorageBucket(), child: child),
      );

  Widget item(BuildContext context, int index) =>
      SizedBox(height: _itemExtent, child: Text('Item $index'));

  ItemPosition leadingPosition(ItemPositionsListener listener) =>
      listener.itemPositions.value.reduce(
        (a, b) => a.itemLeadingEdge < b.itemLeadingEdge ? a : b,
      );

  group('ScrollablePositionedList', () {
    testWidgets('.builder accepts every 0.3.8 parameter', (tester) async {
      setView(tester);
      final itemScrollController = ItemScrollController();
      final itemPositionsListener = ItemPositionsListener.create();
      final scrollOffsetController = ScrollOffsetController();
      final scrollOffsetListener = ScrollOffsetListener.create();
      const list = Key('list');
      final widget = ScrollablePositionedList.builder(
        key: list,
        itemCount: 100,
        itemBuilder: item,
        itemScrollController: itemScrollController,
        shrinkWrap: false,
        itemPositionsListener: itemPositionsListener,
        scrollOffsetController: scrollOffsetController,
        scrollOffsetListener: scrollOffsetListener,
        initialScrollIndex: 5,
        initialAlignment: 0,
        scrollDirection: Axis.vertical,
        reverse: false,
        physics: const ClampingScrollPhysics(),
        semanticChildCount: 100,
        padding: EdgeInsets.zero,
        addSemanticIndexes: true,
        addAutomaticKeepAlives: true,
        addRepaintBoundaries: true,
        minCacheExtent: 100,
      );

      expect(widget.itemCount, 100);
      expect(widget.itemBuilder, same(item));
      expect(widget.separatorBuilder, isNull);
      expect(widget.itemScrollController, same(itemScrollController));
      expect(widget.itemPositionsNotifier, same(itemPositionsListener));
      expect(widget.scrollOffsetController, same(scrollOffsetController));
      expect(widget.scrollOffsetNotifier, same(scrollOffsetListener));
      expect(widget.initialScrollIndex, 5);
      expect(widget.initialAlignment, 0);
      expect(widget.scrollDirection, Axis.vertical);
      expect(widget.reverse, isFalse);
      expect(widget.shrinkWrap, isFalse);
      expect(widget.physics, isA<ClampingScrollPhysics>());
      expect(widget.semanticChildCount, 100);
      expect(widget.padding, EdgeInsets.zero);
      expect(widget.addSemanticIndexes, isTrue);
      expect(widget.addAutomaticKeepAlives, isTrue);
      expect(widget.addRepaintBoundaries, isTrue);
      expect(widget.minCacheExtent, 100);

      await tester.pumpWidget(host(widget));
      await tester.pump();

      expect(find.text('Item 5'), findsOneWidget);
      expect(leadingPosition(itemPositionsListener).index, 5);
    });

    testWidgets('.builder needs only itemCount and itemBuilder',
        (tester) async {
      setView(tester);
      await tester.pumpWidget(
        host(ScrollablePositionedList.builder(itemCount: 3, itemBuilder: item)),
      );

      expect(find.text('Item 0'), findsOneWidget);
      expect(find.text('Item 2'), findsOneWidget);
    });

    testWidgets('.separated builds separators between items', (tester) async {
      setView(tester);
      final widget = ScrollablePositionedList.separated(
        itemCount: 3,
        itemBuilder: item,
        separatorBuilder: (context, index) =>
            SizedBox(height: 10, child: Text('Separator $index')),
      );
      expect(widget.separatorBuilder, isNotNull);

      await tester.pumpWidget(host(widget));

      expect(find.text('Item 0'), findsOneWidget);
      expect(find.text('Separator 0'), findsOneWidget);
      expect(find.text('Separator 1'), findsOneWidget);
      expect(find.text('Separator 2'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Item 1')).dy,
        _itemExtent + 10,
      );
    });
  });

  group('ItemScrollController', () {
    testWidgets('isAttached follows the list', (tester) async {
      setView(tester);
      final controller = ItemScrollController();
      expect(controller.isAttached, isFalse);

      await tester.pumpWidget(
        host(
          ScrollablePositionedList.builder(
            itemCount: 100,
            itemBuilder: item,
            itemScrollController: controller,
          ),
        ),
      );
      expect(controller.isAttached, isTrue);

      await tester.pumpWidget(host(const SizedBox()));
      expect(controller.isAttached, isFalse);
    });

    testWidgets('jumpTo puts the item at the alignment', (tester) async {
      setView(tester);
      final controller = ItemScrollController();
      final positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        host(
          ScrollablePositionedList.builder(
            itemCount: 100,
            itemBuilder: item,
            itemScrollController: controller,
            itemPositionsListener: positions,
          ),
        ),
      );

      controller.jumpTo(index: 20);
      await tester.pump();
      expect(leadingPosition(positions).index, 20);
      expect(leadingPosition(positions).itemLeadingEdge, 0);

      controller.jumpTo(index: 40, alignment: 0.5);
      await tester.pump();
      final position =
          positions.itemPositions.value.firstWhere((p) => p.index == 40);
      expect(position.itemLeadingEdge, 0.5);
    });

    testWidgets('scrollTo completes its future at the target', (tester) async {
      setView(tester);
      final controller = ItemScrollController();
      final positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        host(
          ScrollablePositionedList.builder(
            itemCount: 100,
            itemBuilder: item,
            itemScrollController: controller,
            itemPositionsListener: positions,
          ),
        ),
      );

      var completed = false;
      final Future<void> future = controller.scrollTo(
        index: 60,
        alignment: 0.25,
        duration: _scrollDuration,
        curve: Curves.easeInOut,
        opacityAnimationWeights: const [20, 20, 60],
      );
      unawaited(future.then((_) => completed = true));
      await tester.pumpAndSettle();

      expect(completed, isTrue);
      final position =
          positions.itemPositions.value.firstWhere((p) => p.index == 60);
      expect(position.itemLeadingEdge, 0.25);
    });
  });

  group('ScrollOffsetController', () {
    testWidgets('animateScroll moves the list by the offset', (tester) async {
      setView(tester);
      final controller = ScrollOffsetController();
      final positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        host(
          ScrollablePositionedList.builder(
            itemCount: 100,
            itemBuilder: item,
            scrollOffsetController: controller,
            itemPositionsListener: positions,
          ),
        ),
      );

      var completed = false;
      final Future<void> future = controller.animateScroll(
        offset: 2 * _itemExtent,
        duration: _scrollDuration,
        curve: Curves.linear,
      );
      unawaited(future.then((_) => completed = true));
      await tester.pumpAndSettle();

      expect(completed, isTrue);
      expect(leadingPosition(positions).index, 2);
      expect(leadingPosition(positions).itemLeadingEdge, 0);
    });
  });

  group('ItemPositionsListener', () {
    testWidgets('create() reports the visible items', (tester) async {
      setView(tester);
      final listener = ItemPositionsListener.create();
      final ValueListenable<Iterable<ItemPosition>> itemPositions =
          listener.itemPositions;
      var notifications = 0;
      itemPositions.addListener(() => notifications++);

      await tester.pumpWidget(
        host(
          ScrollablePositionedList.builder(
            itemCount: 100,
            itemBuilder: item,
            itemPositionsListener: listener,
          ),
        ),
      );
      await tester.pump();

      expect(notifications, greaterThan(0));
      expect(
        itemPositions.value.map((p) => p.index).toSet(),
        {for (var i = 0; i < 10; i++) i},
      );
    });
  });

  group('ScrollOffsetListener', () {
    testWidgets('create() records programmatic scrolls by default',
        (tester) async {
      setView(tester);
      final controller = ScrollOffsetController();
      final listener = ScrollOffsetListener.create();
      final Stream<double> changes = listener.changes;
      final deltas = <double>[];
      final subscription = changes.listen(deltas.add);
      addTearDown(() => unawaited(subscription.cancel()));

      await tester.pumpWidget(
        host(
          ScrollablePositionedList.builder(
            itemCount: 100,
            itemBuilder: item,
            scrollOffsetController: controller,
            scrollOffsetListener: listener,
          ),
        ),
      );
      unawaited(
        controller.animateScroll(offset: 80, duration: _scrollDuration),
      );
      await tester.pumpAndSettle();

      expect(deltas.fold<double>(0, (a, b) => a + b), moreOrLessEquals(80));
    });

    testWidgets('create(recordProgrammaticScrolls: false) records drags',
        (tester) async {
      setView(tester);
      final listener =
          ScrollOffsetListener.create(recordProgrammaticScrolls: false);
      final deltas = <double>[];
      final subscription = listener.changes.listen(deltas.add);
      addTearDown(() => unawaited(subscription.cancel()));

      await tester.pumpWidget(
        host(
          ScrollablePositionedList.builder(
            itemCount: 100,
            itemBuilder: item,
            scrollOffsetListener: listener,
          ),
        ),
      );
      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, -100),
      );
      await tester.pumpAndSettle();

      expect(
        deltas.fold<double>(0, (a, b) => a + b),
        moreOrLessEquals(100, epsilon: 1),
      );
    });
  });

  group('ItemPosition', () {
    test('has a const constructor and public fields', () {
      const position =
          ItemPosition(index: 3, itemLeadingEdge: 0.1, itemTrailingEdge: 0.2);

      expect(position.index, 3);
      expect(position.itemLeadingEdge, 0.1);
      expect(position.itemTrailingEdge, 0.2);
      expect(position.toString(), contains('index: 3'));
    });

    test('== and hashCode compare all three fields', () {
      const a =
          ItemPosition(index: 3, itemLeadingEdge: 0.1, itemTrailingEdge: 0.2);
      // A non-const instance, so equality is not identity.
      final b = ItemPosition(
        index: int.parse('3'),
        itemLeadingEdge: 0.1,
        itemTrailingEdge: 0.2,
      );

      expect(identical(a, b), isFalse);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(
        a,
        isNot(
          const ItemPosition(
            index: 4,
            itemLeadingEdge: 0.1,
            itemTrailingEdge: 0.2,
          ),
        ),
      );
      expect(
        a,
        isNot(
          const ItemPosition(
            index: 3,
            itemLeadingEdge: 0.15,
            itemTrailingEdge: 0.2,
          ),
        ),
      );
      expect(
        a,
        isNot(
          const ItemPosition(
            index: 3,
            itemLeadingEdge: 0.1,
            itemTrailingEdge: 0.25,
          ),
        ),
      );
      const Object notAPosition = 3;
      expect(a == notAPosition, isFalse);
    });
  });
}
