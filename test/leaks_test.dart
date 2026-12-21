// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// The list must dispose every controller and notifier it creates, so that app
// tests which enable Flutter's leak tracking pass with a list on screen. Leak
// tracking reports objects that were never disposed once all tests of this
// file have run (in tearDownAll); objects that were disposed but not yet
// garbage collected are ignored.

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:scrollex/scrollex.dart';
import 'package:scrollex/src/item_positions_notifier.dart';
import 'package:scrollex/src/positioned_list.dart';

const _screenSize = Size(400, 400);
const _itemExtent = 40.0;
const _itemCount = 500;
const _scrollDuration = Duration(seconds: 1);

const _bothPhysics = TargetPlatformVariant({
  TargetPlatform.iOS,
  TargetPlatform.android,
});

Widget _item(BuildContext context, int index) =>
    SizedBox(height: _itemExtent, child: Text('Item $index'));

Widget _host(Widget child) => Directionality(
      textDirection: TextDirection.ltr,
      child: PageStorage(bucket: PageStorageBucket(), child: child),
    );

void _setView(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = _screenSize;
  addTearDown(tester.view.reset);
}

int _leadingIndex(ItemPositionsListener listener) =>
    listener.itemPositions.value
        .reduce((a, b) => a.itemLeadingEdge < b.itemLeadingEdge ? a : b)
        .index;

// ItemPositionsListener has no public dispose, so a test that creates one
// releases its notifier through the implementation.
void _disposeListener(ItemPositionsListener listener) =>
    (listener as ItemPositionsNotifier).itemPositions.dispose();

void main() {
  LeakTesting.enable();
  // flutter_test 3.27 never disposes its own restoration manager and root
  // bucket; later Flutter versions do.
  LeakTesting.settings = LeakTesting.settings.withTrackedAll().withIgnored(
    allNotGCed: true,
    classes: ['TestRestorationManager', 'RestorationBucket'],
  );

  group('ScrollablePositionedList disposes what it creates', () {
    testWidgets('a list without listeners or controllers', (tester) async {
      _setView(tester);
      await tester.pumpWidget(
        _host(
          ScrollablePositionedList.builder(
            itemCount: _itemCount,
            itemBuilder: _item,
          ),
        ),
      );
      await tester.pump();

      await tester.pumpWidget(_host(const SizedBox()));

      expect(tester.takeException(), isNull);
    });

    testWidgets('a list that ran a far scrollTo, which mounts a second list',
        (tester) async {
      _setView(tester);
      final controller = ItemScrollController();
      await tester.pumpWidget(
        _host(
          ScrollablePositionedList.builder(
            itemCount: _itemCount,
            itemBuilder: _item,
            itemScrollController: controller,
          ),
        ),
      );
      final done = controller.scrollTo(index: 100, duration: _scrollDuration);
      await tester.pumpAndSettle();
      await done;
      expect(find.text('Item 100'), findsOneWidget);

      await tester.pumpWidget(_host(const SizedBox()));

      expect(tester.takeException(), isNull);
    });

    testWidgets('a list with a user ItemPositionsListener', (tester) async {
      _setView(tester);
      final listener = ItemPositionsListener.create();
      addTearDown(() => _disposeListener(listener));
      void onChange() {}
      listener.itemPositions.addListener(onChange);
      await tester.pumpWidget(
        _host(
          ScrollablePositionedList.builder(
            itemCount: _itemCount,
            itemBuilder: _item,
            itemPositionsListener: listener,
          ),
        ),
      );
      await tester.pump();
      expect(listener.itemPositions.value, isNotEmpty);

      await tester.pumpWidget(_host(const SizedBox()));
      listener.itemPositions.removeListener(onChange);

      expect(tester.takeException(), isNull);
    });

    testWidgets('a list with a ScrollOffsetController and ScrollOffsetListener',
        (tester) async {
      _setView(tester);
      final offsetController = ScrollOffsetController();
      final offsetListener = ScrollOffsetListener.create();
      final deltas = <double>[];
      final subscription = offsetListener.changes.listen(deltas.add);
      addTearDown(() => unawaited(subscription.cancel()));
      await tester.pumpWidget(
        _host(
          ScrollablePositionedList.builder(
            itemCount: _itemCount,
            itemBuilder: _item,
            scrollOffsetController: offsetController,
            scrollOffsetListener: offsetListener,
          ),
        ),
      );
      final done = offsetController.animateScroll(
        offset: 100,
        duration: _scrollDuration,
      );
      await tester.pumpAndSettle();
      await done;
      expect(deltas.fold<double>(0, (sum, delta) => sum + delta), 100);

      await tester.pumpWidget(_host(const SizedBox()));

      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'a list removed while a far scrollTo cross-fades',
      (tester) async {
        _setView(tester);
        final controller = ItemScrollController();
        await tester.pumpWidget(
          _host(
            ScrollablePositionedList.builder(
              itemCount: _itemCount,
              itemBuilder: _item,
              itemScrollController: controller,
            ),
          ),
        );
        var completed = false;
        unawaited(
          controller
              .scrollTo(index: 300, duration: _scrollDuration)
              .then((_) => completed = true),
        );
        await tester.pump();
        await tester.pump(_scrollDuration ~/ 2);
        expect(find.byType(PositionedList), findsNWidgets(2));

        await tester.pumpWidget(_host(const SizedBox()));
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(completed, isTrue);
        expect(controller.isAttached, isFalse);
      },
      variant: _bothPhysics,
    );

    testWidgets(
      'a list removed in the frame after a drag, before its positions are '
      'reported',
      (tester) async {
        _setView(tester);
        final listener = ItemPositionsListener.create();
        addTearDown(() => _disposeListener(listener));
        await tester.pumpWidget(
          _host(
            ScrollablePositionedList.builder(
              itemCount: _itemCount,
              itemBuilder: _item,
              itemPositionsListener: listener,
            ),
          ),
        );
        await tester.pump();

        // The drag moves the scroll offset, which schedules a post-frame
        // position report; the list is gone by the time that report runs.
        await tester.drag(
          find.byType(ScrollablePositionedList),
          const Offset(0, -100),
        );
        await tester.pumpWidget(_host(const SizedBox()));
        await tester.pump();

        expect(tester.takeException(), isNull);
      },
      variant: _bothPhysics,
    );

    testWidgets(
      'a list moved to a new parent with a GlobalKey keeps working and is '
      'disposed once',
      (tester) async {
        _setView(tester);
        final listKey = GlobalKey();
        final controller = ItemScrollController();
        final listener = ItemPositionsListener.create();
        addTearDown(() => _disposeListener(listener));
        final list = ScrollablePositionedList.builder(
          key: listKey,
          itemCount: _itemCount,
          itemBuilder: _item,
          itemScrollController: controller,
          itemPositionsListener: listener,
        );

        await tester.pumpWidget(
          _host(Column(children: [Expanded(child: list)])),
        );
        controller.jumpTo(index: 20);
        await tester.pump();
        expect(_leadingIndex(listener), 20);

        // Deactivates the list's state and activates it under a new parent
        // in the same frame.
        await tester.pumpWidget(
          _host(Padding(padding: EdgeInsets.zero, child: list)),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(controller.isAttached, isTrue);
        expect(_leadingIndex(listener), 20);

        controller.jumpTo(index: 50);
        await tester.pump();
        expect(_leadingIndex(listener), 50);

        await tester.drag(
          find.byType(ScrollablePositionedList),
          const Offset(0, -100),
        );
        await tester.pumpAndSettle();
        expect(_leadingIndex(listener), 52);

        final done = controller.scrollTo(index: 300, duration: _scrollDuration);
        await tester.pumpAndSettle();
        await done;
        expect(_leadingIndex(listener), 300);

        await tester.pumpWidget(_host(const SizedBox()));

        expect(tester.takeException(), isNull);
        expect(controller.isAttached, isFalse);
      },
      variant: _bothPhysics,
    );
  });

  group('PositionedList', () {
    testWidgets('disposes the ScrollController it creates when given none',
        (tester) async {
      _setView(tester);
      await tester.pumpWidget(
        _host(PositionedList(itemCount: _itemCount, itemBuilder: _item)),
      );
      await tester.pump();

      await tester.pumpWidget(_host(const SizedBox()));

      expect(tester.takeException(), isNull);
    });

    testWidgets('does not dispose a ScrollController passed to it',
        (tester) async {
      _setView(tester);
      final controller = ScrollController();
      addTearDown(controller.dispose);
      final notifier = ItemPositionsNotifier();
      addTearDown(notifier.itemPositions.dispose);
      Widget positionedList() => PositionedList(
            itemCount: _itemCount,
            itemBuilder: _item,
            controller: controller,
            itemPositionsNotifier: notifier,
          );

      await tester.pumpWidget(_host(positionedList()));
      await tester.pump();
      await tester.pumpWidget(_host(const SizedBox()));
      expect(tester.takeException(), isNull);
      expect(controller.hasClients, isFalse);

      // A disposed ScrollController asserts on addListener.
      void onScroll() {}
      controller.addListener(onScroll);
      controller.removeListener(onScroll);

      await tester.pumpWidget(_host(positionedList()));
      await tester.pump();
      controller.jumpTo(10 * _itemExtent);
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(controller.offset, 10 * _itemExtent);
      expect(
        notifier.itemPositions.value.map((position) => position.index),
        containsAll(<int>[10, 19]),
      );

      await tester.pumpWidget(_host(const SizedBox()));
      expect(tester.takeException(), isNull);
    });
  });
}
