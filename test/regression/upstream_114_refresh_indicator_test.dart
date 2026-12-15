// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// google/flutter.widgets#114: scrollTo(0) under a RefreshIndicator started a
// refresh. Not reproducible on current Flutter, where RefreshIndicator starts
// only on a user drag; the control test proves the indicator is wired up.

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

  group('ScrollablePositionedList under a RefreshIndicator', () {
    // From item 100 the scroll takes the cross-fade path; from item 3 it
    // scrolls directly.
    for (final (path, from) in [('far', 100), ('near', 3)]) {
      testWidgets('scrollTo(0) from item $from ($path path) does not refresh',
          (tester) async {
        setView(tester);
        var refreshes = 0;
        final controller = ItemScrollController();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RefreshIndicator(
                onRefresh: () async => refreshes++,
                child: ScrollablePositionedList.builder(
                  itemCount: 500,
                  itemBuilder: _item,
                  itemScrollController: controller,
                ),
              ),
            ),
          ),
        );
        controller.jumpTo(index: from);
        await tester.pumpAndSettle();

        unawaited(
          controller.scrollTo(
            index: 0,
            duration: const Duration(milliseconds: 200),
          ),
        );
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(refreshes, 0);
        expect(find.byType(RefreshProgressIndicator), findsNothing);
        expect(tester.getTopLeft(find.text('Item 0')).dy, 0);
      }, variant: _bothPlatforms);
    }

    testWidgets('control: a user over-drag at the top refreshes',
        (tester) async {
      setView(tester);
      var refreshes = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RefreshIndicator(
              onRefresh: () async => refreshes++,
              child: ScrollablePositionedList.builder(
                itemCount: 500,
                itemBuilder: _item,
              ),
            ),
          ),
        ),
      );

      await tester.fling(find.text('Item 1'), const Offset(0, 300), 1000);
      await tester.pumpAndSettle();

      expect(refreshes, 1);
    }, variant: _bothPlatforms);
  });
}
