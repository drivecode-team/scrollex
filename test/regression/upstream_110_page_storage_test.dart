// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// google/flutter.widgets#110 and #514: the list required a PageStorage
// ancestor and read whatever value another widget had stored under the same
// PageStorageKey as its own position.

import 'dart:async';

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

  group('ScrollablePositionedList under a Navigator', () {
    // A PageStorage sits above the Navigator, as an app-level bucket would;
    // each route still brings its own bucket, like MaterialApp in 0.3.8.
    Widget app(GlobalKey<NavigatorState> navigator, WidgetBuilder home) =>
        Directionality(
          textDirection: TextDirection.ltr,
          child: PageStorage(
            bucket: PageStorageBucket(),
            child: Navigator(
              key: navigator,
              onGenerateRoute: (settings) => PageRouteBuilder<void>(
                settings: settings,
                pageBuilder: (context, _, __) => home(context),
              ),
            ),
          ),
        );

    Route<void> page(Widget child) =>
        PageRouteBuilder<void>(pageBuilder: (context, _, __) => child);

    Widget list({
      Key? key,
      ItemScrollController? controller,
      required ItemPositionsListener positions,
    }) =>
        ScrollablePositionedList.builder(
          key: key,
          itemCount: 100,
          itemBuilder: item,
          itemScrollController: controller,
          itemPositionsListener: positions,
        );

    testWidgets('keeps its position while another route is pushed and popped',
        (tester) async {
      setView(tester);
      final navigator = GlobalKey<NavigatorState>();
      final controller = ItemScrollController();
      final positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        app(
          navigator,
          (_) => list(controller: controller, positions: positions),
        ),
      );
      controller.jumpTo(index: 40);
      await tester.pump();

      unawaited(navigator.currentState!.push(page(const SizedBox())));
      await tester.pumpAndSettle();
      navigator.currentState!.pop();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(leadingPosition(positions).index, 40);
    });

    testWidgets(
        'restores its position from the route when it is rebuilt inside the '
        'route', (tester) async {
      setView(tester);
      final navigator = GlobalKey<NavigatorState>();
      final showList = ValueNotifier(true);
      addTearDown(showList.dispose);
      final controller = ItemScrollController();
      var positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        app(
          navigator,
          (_) => ValueListenableBuilder<bool>(
            valueListenable: showList,
            builder: (context, show, _) => show
                ? list(
                    key: const PageStorageKey<String>('feed'),
                    controller: controller,
                    positions: positions,
                  )
                : const SizedBox(),
          ),
        ),
      );
      controller.jumpTo(index: 25);
      await tester.pump();

      showList.value = false;
      await tester.pump();
      expect(controller.isAttached, isFalse);
      positions = ItemPositionsListener.create();
      showList.value = true;
      await tester.pump();
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(leadingPosition(positions).index, 25);
    });

    testWidgets('starts at initialScrollIndex in a newly pushed route',
        (tester) async {
      setView(tester);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(app(navigator, (_) => const SizedBox()));

      final controller = ItemScrollController();
      final first = ItemPositionsListener.create();
      unawaited(
        navigator.currentState!.push(
          page(
            list(
              key: const PageStorageKey<String>('feed'),
              controller: controller,
              positions: first,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      controller.jumpTo(index: 30);
      await tester.pump();
      expect(leadingPosition(first).index, 30);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();

      final second = ItemPositionsListener.create();
      unawaited(
        navigator.currentState!.push(
          page(
            list(
              key: const PageStorageKey<String>('feed'),
              positions: second,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(leadingPosition(second).index, 0);
    });
  });

  group('nested ScrollablePositionedLists with PageStorageKeys', () {
    testWidgets('the outer list and each inner list restore their own index',
        (tester) async {
      setView(tester);
      final bucket = PageStorageBucket();
      final showOuter = ValueNotifier(true);
      addTearDown(showOuter.dispose);
      final outerController = ItemScrollController();
      var innerControllers = <int, ItemScrollController>{};
      var outerPositions = ItemPositionsListener.create();
      var innerPositions = <int, ItemPositionsListener>{};

      Widget inner(int row) => SizedBox(
            height: 100,
            child: ScrollablePositionedList.builder(
              key: PageStorageKey<String>('inner-$row'),
              itemCount: 50,
              scrollDirection: Axis.horizontal,
              itemScrollController:
                  innerControllers.putIfAbsent(row, ItemScrollController.new),
              itemPositionsListener: innerPositions.putIfAbsent(
                row,
                ItemPositionsListener.create,
              ),
              itemBuilder: (context, index) =>
                  SizedBox(width: _itemExtent, child: Text('$row/$index')),
            ),
          );

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: PageStorage(
            bucket: bucket,
            child: ValueListenableBuilder<bool>(
              valueListenable: showOuter,
              builder: (context, show, _) => show
                  ? ScrollablePositionedList.builder(
                      key: const PageStorageKey<String>('outer'),
                      itemCount: 30,
                      itemScrollController: outerController,
                      itemPositionsListener: outerPositions,
                      itemBuilder: (context, row) => inner(row),
                    )
                  : const SizedBox(),
            ),
          ),
        ),
      );
      innerControllers[0]!.jumpTo(index: 7);
      innerControllers[1]!.jumpTo(index: 12);
      await tester.pump();
      expect(leadingPosition(innerPositions[0]!).index, 7);
      expect(leadingPosition(innerPositions[1]!).index, 12);

      // An outer jump moves rows between the outer list's slivers, so each
      // row's list is created again while the old one is still mounted.
      // Fresh controllers per row avoid the shared-controller attach
      // assertion (see the skipped test below).
      void freshRows() {
        innerControllers = {};
        innerPositions = {};
      }

      // Far enough that rows 0 and 1 leave the cache and are disposed.
      freshRows();
      outerController.jumpTo(index: 15);
      await tester.pump();
      expect(
        find.byKey(const PageStorageKey<String>('inner-0'),
            skipOffstage: false),
        findsNothing,
      );
      freshRows();
      outerController.jumpTo(index: 0);
      await tester.pump();
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(leadingPosition(innerPositions[0]!).index, 7);
      expect(leadingPosition(innerPositions[1]!).index, 12);
      expect(leadingPosition(innerPositions[2]!).index, 0);

      // Rebuild the whole tree: the outer list restores its own index too.
      freshRows();
      outerController.jumpTo(index: 1);
      await tester.pump();
      showOuter.value = false;
      await tester.pump();
      freshRows();
      outerPositions = ItemPositionsListener.create();
      showOuter.value = true;
      await tester.pump();
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(leadingPosition(outerPositions).index, 1);
      expect(leadingPosition(innerPositions[1]!).index, 12);
      expect(leadingPosition(innerPositions[2]!).index, 0);
    });

    // Skipped: a known issue outside 1.0.0, row B4 (google/flutter.widgets#288,
    // planned after 1.0.1). The new list attaches the controller while the
    // old one is still mounted: '_scrollableListState == null' assertion.
    testWidgets(
      'a controller kept per row survives an outer jumpTo that moves the '
      'rows between slots',
      (tester) async {
        setView(tester);
        final outerController = ItemScrollController();
        final innerControllers = <int, ItemScrollController>{};
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: ScrollablePositionedList.builder(
              itemCount: 30,
              itemScrollController: outerController,
              itemBuilder: (context, row) => SizedBox(
                height: 100,
                child: ScrollablePositionedList.builder(
                  key: PageStorageKey<String>('inner-$row'),
                  itemCount: 50,
                  scrollDirection: Axis.horizontal,
                  itemScrollController: innerControllers.putIfAbsent(
                    row,
                    ItemScrollController.new,
                  ),
                  itemBuilder: (context, index) =>
                      SizedBox(width: _itemExtent, child: Text('$row/$index')),
                ),
              ),
            ),
          ),
        );

        // Rows 1 and below move up one slot in the outer list's trailing
        // sliver, and row 0 moves to its leading sliver.
        outerController.jumpTo(index: 1);
        await tester.pump();

        expect(tester.takeException(), isNull);
        innerControllers[2]!.jumpTo(index: 5);
        await tester.pump();
        expect(find.text('2/5'), findsOneWidget);
      },
      skip: true,
    );
  });
}
