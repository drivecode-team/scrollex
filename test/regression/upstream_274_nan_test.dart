// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// google/flutter.widgets#274 (also #493): "Unsupported operation: Infinity or
// NaN toInt" when a list with a main-axis extent of 0 was asked to scroll.
// Positions were divided by a viewport dimension of 0, and a scrollTo
// animated to the resulting NaN; rounding such a value throws that error. In
// widget tests, framework asserts fire first. A list with no extent reports
// no positions, never a
// non-finite edge, and a scrollTo on it still lands once the list has room.
// The public listener drops NaN edges on its own, so the internal
// PositionedList is checked too: its positions feed the scrollTo paths.
//
// #206 (a zero-scale Transform in an item) and #247 (keep-alive items) did
// not reproduce; their tests guard the fixes that already exist.

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollex/scrollex.dart';
import 'package:scrollex/src/item_positions_notifier.dart';
import 'package:scrollex/src/positioned_list.dart';

const _screenSize = Size(400, 400);
const _itemExtent = 40.0;
const _scrollDuration = Duration(seconds: 1);

Widget _item(BuildContext context, int index, {Axis axis = Axis.vertical}) =>
    axis == Axis.vertical
        ? SizedBox(height: _itemExtent, child: Text('Item $index'))
        : SizedBox(width: _itemExtent, child: Text('Item $index'));

bool _allFinite(Iterable<ItemPosition> positions) => positions.every(
      (position) =>
          position.itemLeadingEdge.isFinite &&
          position.itemTrailingEdge.isFinite,
    );

class _KeepAliveItem extends StatefulWidget {
  const _KeepAliveItem(this.index);

  final int index;

  @override
  State<_KeepAliveItem> createState() => _KeepAliveItemState();
}

class _KeepAliveItemState extends State<_KeepAliveItem>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return SizedBox(height: _itemExtent, child: Text('Item ${widget.index}'));
  }
}

void main() {
  Future<void> pumpHosted(WidgetTester tester, Widget child) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = _screenSize;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: PageStorage(bucket: PageStorageBucket(), child: child),
      ),
    );
  }

  /// Collects every error reported to [FlutterError.onError] while [body]
  /// runs, so that a later error does not hide an earlier one.
  Future<List<Object>> collectErrors(Future<void> Function() body) async {
    final errors = <Object>[];
    final previous = FlutterError.onError;
    FlutterError.onError = (details) => errors.add(details.exception);
    try {
      await body();
    } finally {
      FlutterError.onError = previous;
    }
    return errors;
  }

  group('#274 a list with a main-axis extent of 0', () {
    for (final axis in Axis.values) {
      for (final reverse in [false, true]) {
        final name = '${axis.name}${reverse ? ', reverse' : ''}';

        Widget zeroExtentList({
          ItemScrollController? controller,
          required ItemPositionsListener positions,
        }) =>
            Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                height: axis == Axis.vertical ? 0 : 100,
                width: axis == Axis.vertical ? 100 : 0,
                child: ScrollablePositionedList.builder(
                  itemCount: 100,
                  itemBuilder: (context, index) =>
                      _item(context, index, axis: axis),
                  itemScrollController: controller,
                  itemPositionsListener: positions,
                  scrollDirection: axis,
                  reverse: reverse,
                ),
              ),
            );

        testWidgets('reports no positions ($name)', (tester) async {
          final positions = ItemPositionsListener.create();
          await pumpHosted(tester, zeroExtentList(positions: positions));
          await tester.pump();

          expect(tester.takeException(), isNull);
          expect(positions.itemPositions.value, isEmpty);
        });

        testWidgets(
            'the internal PositionedList publishes no positions '
            '($name)', (tester) async {
          final notifier = ItemPositionsNotifier();
          addTearDown(notifier.itemPositions.dispose);
          final published = <ItemPosition>[];
          notifier.itemPositions.addListener(
            () => published.addAll(notifier.itemPositions.value),
          );
          await pumpHosted(
            tester,
            Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                height: axis == Axis.vertical ? 0 : 100,
                width: axis == Axis.vertical ? 100 : 0,
                child: PositionedList(
                  itemCount: 100,
                  itemBuilder: (context, index) =>
                      _item(context, index, axis: axis),
                  itemPositionsNotifier: notifier,
                  scrollDirection: axis,
                  reverse: reverse,
                ),
              ),
            ),
          );
          await tester.pump();

          expect(tester.takeException(), isNull);
          expect(_allFinite(published), isTrue, reason: '$published');
          expect(notifier.itemPositions.value, isEmpty);
        });

        testWidgets('scrollTo(1) does not throw ($name)', (tester) async {
          final controller = ItemScrollController();
          final positions = ItemPositionsListener.create();
          await pumpHosted(
            tester,
            zeroExtentList(controller: controller, positions: positions),
          );
          expect(tester.takeException(), isNull, reason: 'initial build');

          Object? asyncError;
          unawaited(
            controller
                .scrollTo(
                  index: 1,
                  duration: const Duration(milliseconds: 300),
                )
                .catchError((Object error) => asyncError = error),
          );
          await tester.pump();
          final error = tester.takeException();
          await tester.pump(const Duration(milliseconds: 400));
          final later = tester.takeException();

          expect(
            error ?? later ?? asyncError,
            isNull,
            reason: '${error ?? later ?? asyncError}',
          );
          expect(
            _allFinite(positions.itemPositions.value),
            isTrue,
            reason: '${positions.itemPositions.value}',
          );
        });

        testWidgets('scrollTo(1) never animates to a non-finite offset ($name)',
            (tester) async {
          final controller = ItemScrollController();
          final positions = ItemPositionsListener.create();
          await pumpHosted(
            tester,
            zeroExtentList(controller: controller, positions: positions),
          );

          final errors = await collectErrors(() async {
            unawaited(
              controller
                  .scrollTo(
                    index: 1,
                    duration: const Duration(milliseconds: 300),
                  )
                  .catchError((Object error) {}),
            );
            for (var i = 0; i < 30; i++) {
              await tester.pump(const Duration(milliseconds: 16));
            }
          });

          // Debug asserts fire before any rounding of a non-finite offset;
          // neither may be reported.
          expect(
            errors.whereType<UnsupportedError>(),
            isEmpty,
            reason: 'Infinity or NaN toInt',
          );
          expect(errors, isEmpty, reason: errors.join('\n'));
        });
      }
    }

    testWidgets('grows from 0 while a far scrollTo runs without errors',
        (tester) async {
      final controller = ItemScrollController();
      final positions = ItemPositionsListener.create();
      final height = ValueNotifier<double>(0);
      addTearDown(height.dispose);
      await pumpHosted(
        tester,
        ValueListenableBuilder<double>(
          valueListenable: height,
          builder: (context, value, _) => Align(
            alignment: Alignment.topCenter,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 500),
              height: value,
              child: ScrollablePositionedList.builder(
                itemCount: 100,
                itemBuilder: _item,
                itemScrollController: controller,
                itemPositionsListener: positions,
              ),
            ),
          ),
        ),
      );

      height.value = 400;
      await tester.pump();
      unawaited(controller.scrollTo(index: 50, duration: _scrollDuration));
      final errors = <Object>[];
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final error = tester.takeException();
        if (error != null) errors.add(error);
      }
      await tester.pumpAndSettle();

      expect(errors, isEmpty, reason: errors.join('\n'));
      expect(_allFinite(positions.itemPositions.value), isTrue);
    });

    testWidgets('a scrollTo(1) issued while collapsed to 0 lands on 1',
        (tester) async {
      final controller = ItemScrollController();
      final positions = ItemPositionsListener.create();
      final height = ValueNotifier<double>(400);
      addTearDown(height.dispose);
      await pumpHosted(
        tester,
        ValueListenableBuilder<double>(
          valueListenable: height,
          builder: (context, value, _) => Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              height: value,
              child: ScrollablePositionedList.builder(
                itemCount: 100,
                itemBuilder: _item,
                itemScrollController: controller,
                itemPositionsListener: positions,
              ),
            ),
          ),
        ),
      );
      height.value = 0;
      await tester.pump();
      await tester.pump();

      final errors = <Object>[];
      Object? asyncError;
      unawaited(
        controller
            .scrollTo(index: 1, duration: const Duration(milliseconds: 300))
            .catchError((Object error) => asyncError = error),
      );
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final error = tester.takeException();
        if (error != null) errors.add(error);
      }
      height.value = 400;
      await tester.pumpAndSettle();
      final error = tester.takeException();
      if (error != null) errors.add(error);
      if (asyncError != null) errors.add(asyncError!);

      expect(errors, isEmpty, reason: errors.join('\n'));
      expect(
        positions.itemPositions.value
            .firstWhere((position) => position.index == 1)
            .itemLeadingEdge,
        0,
      );
    });
  });

  group('#206 a zero-scale Transform inside an item', () {
    for (final axis in Axis.values) {
      for (final reverse in [false, true]) {
        testWidgets(
            'keeps positions finite after a drag '
            '(${axis.name}${reverse ? ', reverse' : ''})', (tester) async {
          final positions = ItemPositionsListener.create();
          await pumpHosted(
            tester,
            ScrollablePositionedList.builder(
              itemCount: 100,
              itemBuilder: (context, index) => index == 2
                  ? Transform.scale(
                      scale: 0,
                      child: _item(context, index, axis: axis),
                    )
                  : _item(context, index, axis: axis),
              itemPositionsListener: positions,
              scrollDirection: axis,
              reverse: reverse,
            ),
          );

          await tester.drag(
            find.byType(ScrollablePositionedList),
            axis == Axis.vertical
                ? Offset(0, reverse ? 100 : -100)
                : Offset(reverse ? 100 : -100, 0),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(_allFinite(positions.itemPositions.value), isTrue);
        });
      }
    }
  });

  group('#247 keep-alive items', () {
    Future<ItemPositionsListener> dragThirtyScreens(
      WidgetTester tester, {
      ItemScrollController? controller,
    }) async {
      final positions = ItemPositionsListener.create();
      await pumpHosted(
        tester,
        ScrollablePositionedList.builder(
          itemCount: 1000,
          itemBuilder: (context, index) => _KeepAliveItem(index),
          itemScrollController: controller,
          itemPositionsListener: positions,
        ),
      );
      for (var i = 0; i < 30; i++) {
        await tester.drag(
          find.byType(ScrollablePositionedList),
          const Offset(0, -400),
        );
        await tester.pumpAndSettle();
      }
      return positions;
    }

    testWidgets(
        'scrollTo(0, alignment: 0.3) after 30 screens keeps item 0 at the '
        'leading edge', (tester) async {
      final controller = ItemScrollController();
      final positions = await dragThirtyScreens(tester, controller: controller);
      final before = positions.itemPositions.value.map((p) => p.index);

      unawaited(
        controller.scrollTo(
          index: 0,
          duration: const Duration(milliseconds: 300),
          alignment: 0.3,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final item0 = positions.itemPositions.value
          .where((position) => position.index == 0)
          .toList();
      expect(item0, isNotEmpty, reason: 'visible before: $before');
      // Item 0 cannot sit below the leading edge (0.3.8 contract).
      expect(item0.single.itemLeadingEdge, 0);
    });

    testWidgets('kept-alive items off screen are not reported', (tester) async {
      final positions = await dragThirtyScreens(tester);

      final indexes = positions.itemPositions.value
          .map((position) => position.index)
          .toList()
        ..sort();
      expect(indexes.first, greaterThan(250), reason: '$indexes');
      expect(indexes.length, lessThanOrEqualTo(11), reason: '$indexes');
    });
  });

  group('a PositionedList removed in the frame that scheduled a report', () {
    // A scroll schedules a position report for the end of the frame; when the
    // same frame removes the list, the report runs after the list is gone and
    // its controller is detached. Reporting nothing and keeping the last
    // report are both fine; reading the detached controller's position or
    // writing to a disposed notifier is not.
    testWidgets(
      'neither throws nor publishes non-finite edges',
      (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        final notifier = ItemPositionsNotifier();
        addTearDown(notifier.itemPositions.dispose);
        final published = <ItemPosition>[];
        await pumpHosted(
          tester,
          PositionedList(
            itemCount: 100,
            itemBuilder: _item,
            controller: controller,
            itemPositionsNotifier: notifier,
          ),
        );
        await tester.pump();
        final beforeRemoval = notifier.itemPositions.value.toList();
        expect(beforeRemoval, isNotEmpty);
        notifier.itemPositions.addListener(
          () => published.addAll(notifier.itemPositions.value),
        );

        controller.jumpTo(10 * _itemExtent);
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: PageStorage(
              bucket: PageStorageBucket(),
              child: const SizedBox(),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(controller.hasClients, isFalse);
        expect(_allFinite(published), isTrue, reason: '$published');
        expect(
          notifier.itemPositions.value.toList(),
          anyOf(isEmpty, equals(beforeRemoval)),
        );
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.iOS,
        TargetPlatform.android,
      }),
    );
  });
}
