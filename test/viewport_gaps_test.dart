// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// Branches of the list's layout that the upstream suite leaves unexercised:
// padding around the centre item when that item is the last one, and the
// semantics clip of a horizontal viewport.

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollex/scrollex.dart';
import 'package:scrollex/src/viewport.dart';

const _screenSize = Size(400, 400);
const _itemExtent = 40.0;
const _itemCount = 500;
const _padding = 10.0;

const _bothPhysics = TargetPlatformVariant({
  TargetPlatform.iOS,
  TargetPlatform.android,
});

void main() {
  Future<void> pumpList(
    WidgetTester tester, {
    required Axis axis,
    bool reverse = false,
    int initialScrollIndex = 0,
    EdgeInsets? padding,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = _screenSize;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: PageStorage(
          bucket: PageStorageBucket(),
          child: ScrollablePositionedList.builder(
            itemCount: _itemCount,
            initialScrollIndex: initialScrollIndex,
            scrollDirection: axis,
            reverse: reverse,
            padding: padding,
            itemBuilder: (context, index) => SizedBox(
              height: axis == Axis.vertical ? _itemExtent : null,
              width: axis == Axis.horizontal ? _itemExtent : null,
              child: Text('Item $index'),
            ),
          ),
        ),
      ),
    );
  }

  group('padding around the last item when it is the centre item', () {
    for (final axis in Axis.values) {
      for (final reverse in [false, true]) {
        final name = '${axis.name}${reverse ? ', reverse' : ''}';
        testWidgets(
          'keeps the trailing padding after the last item ($name)',
          (tester) async {
            await pumpList(
              tester,
              axis: axis,
              reverse: reverse,
              initialScrollIndex: _itemCount - 1,
              padding: const EdgeInsets.all(_padding),
            );
            await tester.pumpAndSettle();

            final last = tester.getRect(find.text('Item ${_itemCount - 1}'));
            final previous =
                tester.getRect(find.text('Item ${_itemCount - 2}'));
            expect(tester.takeException(), isNull);
            switch ((axis, reverse)) {
              case (Axis.vertical, false):
                expect(last.bottom, _screenSize.height - _padding);
                expect(previous.bottom, last.top);
              case (Axis.vertical, true):
                expect(last.top, _padding);
                expect(previous.top, last.bottom);
              case (Axis.horizontal, false):
                expect(last.right, _screenSize.width - _padding);
                expect(previous.right, last.left);
              case (Axis.horizontal, true):
                expect(last.left, _padding);
                expect(previous.left, last.right);
            }
          },
          variant: _bothPhysics,
        );
      }
    }
  });

  group('semantics of a horizontal list', () {
    testWidgets('include the items laid out in the cache extent',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpList(tester, axis: Axis.horizontal);
      await tester.pump();

      final labels = <String>[];
      bool collect(SemanticsNode node) {
        if (node.label.isNotEmpty) labels.add(node.label);
        node.visitChildren(collect);
        return true;
      }

      collect(tester.getSemantics(find.byType(UnboundedViewport)));

      // Items 0 to 9 fill the 400 px viewport; the cache extent of two
      // viewports lays out more items to the right.
      expect(find.text('Item 15', skipOffstage: false), findsOneWidget);
      expect(labels, containsAll(<String>['Item 0', 'Item 9', 'Item 15']));
      handle.dispose();
    });
  });

  group('UnboundedViewport diagnostics', () {
    testWidgets('describe the cache extent in pixels', (tester) async {
      await pumpList(tester, axis: Axis.vertical);

      final viewport = tester.widget<UnboundedViewport>(
        find.byType(UnboundedViewport),
      );
      final renderViewport = tester.renderObject<UnboundedRenderViewport>(
        find.byType(UnboundedViewport),
      );

      expect(renderViewport.cacheExtentPixels, 2 * _screenSize.height);
      expect(viewport.toStringDeep(), contains('cacheExtentPixels: 800.0'));
      expect(
        renderViewport.toStringDeep(),
        contains('cacheExtentPixels: 800.0'),
      );
    });
  });
}
