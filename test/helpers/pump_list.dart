// Copyright 2026 DriveCode Team. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollex/scrollex.dart';

const screenSize = Size(400, 400);
const itemExtent = 40.0;
const defaultItemCount = 500;
const scrollDuration = Duration(seconds: 1);

const bothPhysics = TargetPlatformVariant({
  TargetPlatform.iOS,
  TargetPlatform.android,
});

void setView(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = screenSize;
  addTearDown(tester.view.reset);
}

Widget host(Widget child) => Directionality(
      textDirection: TextDirection.ltr,
      child: PageStorage(bucket: PageStorageBucket(), child: child),
    );

/// One point of the layout matrix: axis × reverse × shrinkWrap × builder.
class ListLayout {
  const ListLayout({
    this.scrollDirection = Axis.vertical,
    this.reverse = false,
    this.shrinkWrap = false,
    this.separated = false,
  });

  static const standard = ListLayout();

  static final all = [
    for (final scrollDirection in Axis.values)
      for (final reverse in [false, true])
        for (final shrinkWrap in [false, true])
          for (final separated in [false, true])
            ListLayout(
              scrollDirection: scrollDirection,
              reverse: reverse,
              shrinkWrap: shrinkWrap,
              separated: separated,
            ),
  ];

  final Axis scrollDirection;
  final bool reverse;
  final bool shrinkWrap;
  final bool separated;

  Widget build({
    Key? key,
    ItemScrollController? itemScrollController,
    ItemPositionsListener? itemPositionsListener,
    ScrollOffsetController? scrollOffsetController,
    ScrollOffsetListener? scrollOffsetListener,
    int itemCount = defaultItemCount,
    int initialScrollIndex = 0,
    String label = 'Item',
  }) {
    Widget item(BuildContext context, int index) =>
        scrollDirection == Axis.vertical
            ? SizedBox(height: itemExtent, child: Text('$label $index'))
            : SizedBox(width: itemExtent, child: Text('$label $index'));
    if (separated) {
      return ScrollablePositionedList.separated(
        key: key,
        itemCount: itemCount,
        itemBuilder: item,
        separatorBuilder: (context, index) =>
            const SizedBox.square(dimension: 10),
        itemScrollController: itemScrollController,
        itemPositionsListener: itemPositionsListener,
        scrollOffsetController: scrollOffsetController,
        scrollOffsetListener: scrollOffsetListener,
        initialScrollIndex: initialScrollIndex,
        scrollDirection: scrollDirection,
        reverse: reverse,
        shrinkWrap: shrinkWrap,
      );
    }
    return ScrollablePositionedList.builder(
      key: key,
      itemCount: itemCount,
      itemBuilder: item,
      itemScrollController: itemScrollController,
      itemPositionsListener: itemPositionsListener,
      scrollOffsetController: scrollOffsetController,
      scrollOffsetListener: scrollOffsetListener,
      initialScrollIndex: initialScrollIndex,
      scrollDirection: scrollDirection,
      reverse: reverse,
      shrinkWrap: shrinkWrap,
    );
  }

  @override
  String toString() => [
        scrollDirection.name,
        if (reverse) 'reverse',
        if (shrinkWrap) 'shrinkWrap',
        separated ? 'separated' : 'builder',
      ].join(', ');
}

Widget list({
  Key? key,
  ItemScrollController? itemScrollController,
  ItemPositionsListener? itemPositionsListener,
  ScrollOffsetController? scrollOffsetController,
  ScrollOffsetListener? scrollOffsetListener,
  int itemCount = defaultItemCount,
  int initialScrollIndex = 0,
  String label = 'Item',
}) =>
    ListLayout.standard.build(
      key: key,
      itemScrollController: itemScrollController,
      itemPositionsListener: itemPositionsListener,
      scrollOffsetController: scrollOffsetController,
      scrollOffsetListener: scrollOffsetListener,
      itemCount: itemCount,
      initialScrollIndex: initialScrollIndex,
      label: label,
    );

Future<void> pumpList(WidgetTester tester, Widget list) async {
  setView(tester);
  await tester.pumpWidget(host(list));
}

/// Records how a future ended without awaiting it, so that a future that
/// never completes fails an expectation instead of hanging the test.
class Outcome {
  Outcome(Future<void> future) {
    future.then<void>(
      (_) => completed = true,
      onError: (Object error) {
        this.error = error;
      },
    );
  }

  bool completed = false;
  Object? error;

  bool get isDone => completed || error != null;
}

/// Pumps frames of [frame] for [total], so that every finite animation ends;
/// unlike pumpAndSettle it also returns when something keeps scheduling
/// frames.
Future<void> pumpFor(
  WidgetTester tester, {
  Duration total = const Duration(seconds: 5),
  Duration frame = const Duration(milliseconds: 50),
}) async {
  for (var elapsed = Duration.zero; elapsed < total; elapsed += frame) {
    await tester.pump(frame);
  }
}

int leadingIndex(ItemPositionsListener listener) => listener.itemPositions.value
    .reduce((a, b) => a.itemLeadingEdge < b.itemLeadingEdge ? a : b)
    .index;

Iterable<int> visibleIndexes(ItemPositionsListener listener) =>
    listener.itemPositions.value.map((position) => position.index);

/// How many lists are built: two while a far scrollTo cross-fades.
int builtLists(WidgetTester tester) => find
    .descendant(
      of: find.byType(ScrollablePositionedList),
      matching: find.byType(FadeTransition),
    )
    .evaluate()
    .length;
