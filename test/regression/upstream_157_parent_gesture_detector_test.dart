// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// google/flutter.widgets#157 (also #87 and #322): a GestureDetector around
// the list lost taps and long presses, and drags started late. Fixed in
// scrollable_positioned_list 0.3.7, where the list listens to raw pointer
// downs instead of competing in the gesture arena. These tests keep it fixed
// by comparing the list with a ListView in the same tree.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollex/scrollex.dart';

const _bothPlatforms =
    TargetPlatformVariant({TargetPlatform.iOS, TargetPlatform.android});

Widget _item(BuildContext context, int index) =>
    SizedBox(height: 40, child: Text('Item $index'));

void main() {
  void setView(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 400);
    addTearDown(tester.view.reset);
  }

  group('A parent GestureDetector', () {
    Future<List<int>> tapAndLongPress(WidgetTester tester, Widget list) async {
      var taps = 0;
      var longPresses = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => taps++,
            onLongPress: () => longPresses++,
            child: list,
          ),
        ),
      );
      await tester.tap(find.text('Item 3'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Item 3'));
      await tester.pumpAndSettle();
      return [taps, longPresses];
    }

    testWidgets('gets onTap and onLongPress once, like ListView',
        (tester) async {
      setView(tester);
      final oracle = await tapAndLongPress(
        tester,
        ListView.builder(itemCount: 100, itemBuilder: _item),
      );
      final actual = await tapAndLongPress(
        tester,
        ScrollablePositionedList.builder(itemCount: 100, itemBuilder: _item),
      );

      expect(oracle, [1, 1]);
      expect(actual, oracle);
    }, variant: _bothPlatforms);

    testWidgets(
        'gets a tap during a running scroll like ListView, and the tap '
        'cancels a far scrollTo', (tester) async {
      setView(tester);
      var listViewTaps = 0;
      final listViewController = ScrollController();
      addTearDown(listViewController.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => listViewTaps++,
            child: ListView.builder(
              controller: listViewController,
              itemCount: 500,
              itemBuilder: _item,
            ),
          ),
        ),
      );
      unawaited(
        listViewController.animateTo(
          4000,
          duration: const Duration(seconds: 1),
          curve: Curves.linear,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tapAt(const Offset(200, 200));
      await tester.pumpAndSettle();

      var listTaps = 0;
      final controller = ItemScrollController();
      final positions = ItemPositionsListener.create();
      await tester.pumpWidget(
        MaterialApp(
          home: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => listTaps++,
            child: ScrollablePositionedList.builder(
              itemCount: 500,
              itemBuilder: _item,
              itemScrollController: controller,
              itemPositionsListener: positions,
            ),
          ),
        ),
      );
      var completed = false;
      unawaited(
        controller
            .scrollTo(index: 300, duration: const Duration(seconds: 1))
            .then((_) => completed = true),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tapAt(const Offset(200, 200));
      await tester.pumpAndSettle();

      expect(listTaps, listViewTaps);
      expect(completed, isTrue);
      expect(
        positions.itemPositions.value.any((position) => position.index == 300),
        isFalse,
        reason: 'the tap cancels the cross-fade before it reaches item 300',
      );
    });

    // #322: a drag moved the list only after a larger slop than ListView's.
    testWidgets('lets a drag in 1 px steps start where ListView starts',
        (tester) async {
      setView(tester);
      Future<int?> firstMovedStep(Widget list) async {
        await tester.pumpWidget(MaterialApp(home: list));
        final start = tester.getTopLeft(find.text('Item 0')).dy;
        final gesture = await tester.startGesture(const Offset(200, 200));
        int? moved;
        for (var step = 1; step <= 30; step++) {
          await gesture.moveBy(const Offset(0, -1));
          await tester.pump();
          if (moved == null &&
              tester.getTopLeft(find.text('Item 0')).dy != start) {
            moved = step;
          }
        }
        await gesture.up();
        await tester.pumpAndSettle();
        return moved;
      }

      final oracle = await firstMovedStep(
        ListView.builder(itemCount: 100, itemBuilder: _item),
      );
      final actual = await firstMovedStep(
        ScrollablePositionedList.builder(itemCount: 100, itemBuilder: _item),
      );

      expect(oracle, isNotNull);
      expect(actual, oracle);
    }, variant: _bothPlatforms);
  });
}
