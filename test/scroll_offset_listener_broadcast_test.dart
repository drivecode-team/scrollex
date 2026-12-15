// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollex/scrollex.dart';

const _screenSize = Size(400, 400);
const _itemExtent = 40.0;
const _scrollDuration = Duration(seconds: 1);

void main() {
  void setView(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = _screenSize;
    addTearDown(tester.view.reset);
  }

  // Awaiting a cancel inside testWidgets can hang, so the subscription is
  // cancelled in a tear-down without awaiting it.
  void cancelLater(StreamSubscription<double> subscription) {
    addTearDown(() => unawaited(subscription.cancel()));
  }

  Widget buildList(
    ScrollOffsetListener listener, {
    Axis scrollDirection = Axis.vertical,
    ItemPositionsListener? itemPositionsListener,
    ItemScrollController? itemScrollController,
  }) =>
      Directionality(
        textDirection: TextDirection.ltr,
        child: PageStorage(
          bucket: PageStorageBucket(),
          child: ScrollablePositionedList.builder(
            itemCount: 100,
            scrollOffsetListener: listener,
            itemPositionsListener: itemPositionsListener,
            itemScrollController: itemScrollController,
            scrollDirection: scrollDirection,
            itemBuilder: (context, index) => SizedBox(
              height: scrollDirection == Axis.vertical ? _itemExtent : null,
              width: scrollDirection == Axis.horizontal ? _itemExtent : null,
              child: Text('Item $index'),
            ),
          ),
        ),
      );

  Offset dragBy(Axis scrollDirection, double pixels) =>
      scrollDirection == Axis.vertical
          ? Offset(0, -pixels)
          : Offset(-pixels, 0);

  double sum(List<double> deltas) => deltas.fold<double>(0, (a, b) => a + b);

  group('ScrollOffsetListener.changes', () {
    test('is a broadcast stream that accepts several listeners', () {
      final listener = ScrollOffsetListener.create();
      final first = listener.changes.listen((_) {});
      addTearDown(first.cancel);

      expect(listener.changes.isBroadcast, isTrue);
      StreamSubscription<double>? second;
      expect(() => second = listener.changes.listen((_) {}), returnsNormally);
      addTearDown(() => second?.cancel());
    });

    for (final scrollDirection in Axis.values) {
      testWidgets(
          'every listener receives the deltas of a drag '
          '(${scrollDirection.name})', (tester) async {
        setView(tester);
        final listener = ScrollOffsetListener.create();
        final positions = ItemPositionsListener.create();
        final first = <double>[];
        final second = <double>[];
        cancelLater(listener.changes.listen(first.add));
        cancelLater(listener.changes.listen(second.add));
        await tester.pumpWidget(
          buildList(
            listener,
            scrollDirection: scrollDirection,
            itemPositionsListener: positions,
          ),
        );

        await tester.drag(
          find.byType(ScrollablePositionedList),
          dragBy(scrollDirection, 100),
        );
        await tester.pumpAndSettle();

        // The distance the list really moved. A 100 px test drag moves a
        // plain ListView by about 81 px on iOS as well (the platform's drag
        // start handling), so only Android is pinned to 100.
        final visible = positions.itemPositions.value.first;
        final moved = visible.index * _itemExtent -
            visible.itemLeadingEdge * _screenSize.height;
        if (defaultTargetPlatform == TargetPlatform.android) {
          expect(moved, moreOrLessEquals(100, epsilon: 1));
        } else {
          expect(moved, greaterThan(50));
        }
        // Positions are rounded to whole pixels, so allow 1 px.
        expect(sum(first), moreOrLessEquals(moved, epsilon: 1));
        expect(sum(second), moreOrLessEquals(moved, epsilon: 1));
      },
          variant: const TargetPlatformVariant(
            {TargetPlatform.iOS, TargetPlatform.android},
          ));
    }

    testWidgets('deltas emitted with no listener are not buffered',
        (tester) async {
      setView(tester);
      final listener = ScrollOffsetListener.create();
      await tester.pumpWidget(buildList(listener));
      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, -100),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());

      final received = <double>[];
      cancelLater(listener.changes.listen(received.add));
      await tester.pump();

      expect(received, isEmpty,
          reason: 'replayed ${sum(received)} px of old deltas');
    });

    testWidgets('disposing the list does not close the stream', (tester) async {
      setView(tester);
      final listener = ScrollOffsetListener.create();
      var done = false;
      cancelLater(listener.changes.listen((_) {}, onDone: () => done = true));
      await tester.pumpWidget(buildList(listener));

      await tester.pumpWidget(const SizedBox());
      await tester.pump();

      expect(done, isFalse);
    });

    testWidgets('a listener that subscribes after a cancel gets the deltas',
        (tester) async {
      setView(tester);
      final listener = ScrollOffsetListener.create();
      await tester.pumpWidget(buildList(listener));
      final first = listener.changes.listen((_) {});
      // Not awaited: see cancelLater.
      unawaited(first.cancel());

      final deltas = <double>[];
      cancelLater(listener.changes.listen(deltas.add));
      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, -100),
      );
      await tester.pumpAndSettle();

      expect(sum(deltas), moreOrLessEquals(100, epsilon: 1));
    });

    testWidgets(
        'a listener added during a far scrollTo gets the deltas from then on '
        'and leaves the earlier listener unchanged', (tester) async {
      setView(tester);

      // Runs a far scrollTo with one listener from the start and, when
      // [addSecond] is true, a second one added in the middle of the
      // cross-fade. Returns both delta lists and where the second joined.
      Future<(List<double>, List<double>, int)> run({
        required bool addSecond,
      }) async {
        final listener = ScrollOffsetListener.create();
        final controller = ItemScrollController();
        final first = <double>[];
        final second = <double>[];
        cancelLater(listener.changes.listen(first.add));
        await tester.pumpWidget(
          buildList(listener, itemScrollController: controller),
        );

        unawaited(controller.scrollTo(index: 60, duration: _scrollDuration));
        await tester.pump();
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        final joinedAt = first.length;
        if (addSecond) {
          cancelLater(listener.changes.listen(second.add));
        }
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
        return (first, second, joinedAt);
      }

      final (control, _, _) = await run(addSecond: false);
      final (first, second, joinedAt) = await run(addSecond: true);

      // Deltas flowed both before and after the second listener joined.
      expect(joinedAt, greaterThan(0));
      expect(second, isNotEmpty);
      expect(second, first.sublist(joinedAt));
      expect(first, control);
      // The primary list scrolls two viewports during the cross-fade.
      expect(sum(first), moreOrLessEquals(2 * _screenSize.height, epsilon: 1));
    });
  });
}
